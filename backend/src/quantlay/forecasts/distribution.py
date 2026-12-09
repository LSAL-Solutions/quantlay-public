"""A forecast's distribution of one target for one subject and horizon, and what it says at a line (docs/backend/
domain-model.md §1 Distribution, §4).

This is the one implementation of the quantile CDF. It is the engine's readout (quantmodel tensorlens_ml
site_forecast.py: quantile_cdf, marginal_probability, _range), moved here unchanged in meaning:
  - linear interpolation strictly between distinct known knots;
  - beyond the outermost knots the tail is unknown, so the chance is a bound, never an invented point;
  - integer stats are read at half-integer boundaries (credited sacks at half-sack ones);
  - counts and unsigned points are floored at zero; margins and yards are not;
  - a horizon that is over reads its observed value.

An engine that simulates (the hypervolume engine's paths) also hands over its count: the share of simulated games at
each value. A distribution with a count reads every chance from it exactly, as the old site counted paths (owner
2026-10-14); its quantiles still give the ranges. A distribution without one reads the quantiles as before.
"""

from __future__ import annotations

import itertools
import math
from bisect import bisect_left, bisect_right
from dataclasses import dataclass

from ..league.targets import Target, TargetTask

LEVELS = (0.05, 0.10, 0.25, 0.50, 0.75, 0.90, 0.95)
CDF = "linear_quantile_cdf_with_lattice_midpoints_v1"
BINARY = "native_binary_probability"
SUPPORT = "declared_nonnegative_support"
LATTICE = "declared_stat_lattice"
OBSERVED = "observed_closed_value"
BOOLEAN = "declared_boolean_settlement"
COUNTED = "engine_value_counts_v1"
COUNT_TOLERANCE = 1e-6
DOT_LEVELS = tuple((k + 0.5) / 20 for k in range(20))  # the old reading's dots: np.quantile(paths, (k + 0.5) / 20)


@dataclass(frozen=True, slots=True)
class Chance:
    """A chance as a point, or only bounds where the quantiles don't resolve it, or unavailable with the reason."""

    point: float | None
    lower: float | None
    upper: float | None
    status: str
    method: str | None = None

    def __post_init__(self) -> None:
        if (self.lower is None) != (self.upper is None):
            raise ValueError("bounds come in pairs")
        if self.lower is not None and not 0 <= self.lower <= self.upper <= 1:
            raise ValueError(f"bounds out of order: {self.lower}, {self.upper}")
        if self.point is not None and not (self.lower == self.point == self.upper):
            raise ValueError("a point is its own bounds")
        if (self.status == "available") != (self.point is not None):
            raise ValueError("available means a point")
        if (self.status == "bounded") != (self.point is None and self.lower is not None):
            raise ValueError("bounded means bounds without a point")

    @classmethod
    def at(cls, value: float, method: str) -> Chance:
        value = min(1.0, max(0.0, value))
        return cls(value, value, value, "available", method)

    @classmethod
    def between(cls, lower: float, upper: float, method: str) -> Chance:
        return cls(None, lower, upper, "bounded", method)

    @classmethod
    def unavailable(cls, status: str = "unavailable") -> Chance:
        return cls(None, None, None, status if status not in ("available", "bounded") else "unavailable")

    @property
    def per100(self) -> float | None:
        return None if self.point is None else 100 * self.point

    def complement(self) -> Chance:
        if self.lower is None:
            return self
        return (
            Chance.between(1 - self.upper, 1 - self.lower, self.method)
            if self.point is None
            else Chance.at(1 - self.point, self.method)
        )

    def minus(self, other: Chance) -> Chance:
        """P(lower ≤ X ≤ upper) from two CDF readouts: this one (the upper boundary) less the other."""
        if self.lower is None or other.lower is None:
            return Chance.unavailable()
        if self.point is not None and other.point is not None:
            return Chance.at(self.point - other.point, COUNTED if self.method == other.method == COUNTED else CDF)
        return Chance.between(max(0.0, self.lower - other.upper), min(1.0, max(0.0, self.upper - other.lower)), CDF)


@dataclass(frozen=True, slots=True)
class LikelyRange:
    """A distribution's middle, likely (25th–75th) and range (10th–90th)."""

    middle: float
    likely_low: float
    likely_high: float
    low: float
    high: float

    def __post_init__(self) -> None:
        if not self.low <= self.likely_low <= self.middle <= self.likely_high <= self.high:
            raise ValueError("a range's values are in order")


@dataclass(frozen=True, slots=True)
class Distribution:
    """What the engine said about one target: seven quantiles, or a probability, or why neither. A live forecast
    also carries the horizon's value so far, and whether the horizon is over."""

    target: Target
    status: str
    training_support: int
    quantiles: tuple[float, ...] | None = None
    probability: float | None = None
    observed_value: float | None = None
    scope_closed: bool = False
    counts: tuple[tuple[float, float], ...] | None = None

    def __post_init__(self) -> None:
        if self.status != "available":
            if self.quantiles is not None or self.probability is not None:
                raise ValueError(f"{self.target.name}: an unavailable distribution has no numbers")
        elif self.target.task is TargetTask.CLASSIFICATION:
            if self.probability is None or not 0 <= self.probability <= 1 or self.quantiles is not None:
                raise ValueError(f"{self.target.name}: a classification target has one probability")
        else:
            q = self.quantiles
            if (
                q is None
                or len(q) != len(LEVELS)
                or self.probability is not None
                or not all(map(math.isfinite, q))
                or any(a > b for a, b in zip(q, q[1:], strict=False))
            ):
                raise ValueError(f"{self.target.name}: a regression target has seven increasing quantiles")
        if self.scope_closed and self.observed_value is None:
            raise ValueError(f"{self.target.name}: a closed horizon has its observed value")
        if self.counts is not None:
            self._check_counts()

    def _check_counts(self) -> None:
        """A count is the share of simulated games at each value: increasing finite values, shares in [0, 1] that
        sum to one, on an available regression target."""
        name = self.target.name
        if self.status != "available" or self.target.task is not TargetTask.REGRESSION:
            raise ValueError(f"{name}: only an available regression distribution has a count")
        values = [v for v, _ in self.counts]
        shares = [p for _, p in self.counts]
        if not values or not all(map(math.isfinite, values)) or any(a >= b for a, b in itertools.pairwise(values)):
            raise ValueError(f"{name}: a count's values are finite and increasing")
        if any(not 0 <= p <= 1 for p in shares) or abs(math.fsum(shares) - 1) > COUNT_TOLERANCE:
            raise ValueError(f"{name}: a count's shares are in [0, 1] and sum to one")

    @classmethod
    def from_engine(cls, target: Target, row: dict) -> Distribution:
        """An engine row (its available flag, status, recipe and support), as its readout treats it: numbers only
        when the row is usable, else the reason it isn't (site_forecast._support)."""
        status = _support(row)
        observed = row.get("observed_value") if row.get("observed_available") else None
        closed = row.get("scope_closed") is True and row.get("observed_available") is True
        if status != "available":
            return cls(
                target, status, int(row.get("training_support") or 0), observed_value=observed, scope_closed=closed
            )
        if target.task is TargetTask.CLASSIFICATION:
            return cls(
                target,
                status,
                int(row["training_support"]),
                probability=float(row["probability"]),
                observed_value=observed,
                scope_closed=closed,
            )
        levels = tuple(q["level"] for q in row["quantiles"])
        if levels != LEVELS:
            raise ValueError(f"{target.name}: the engine's quantile levels changed")
        counts = row.get("counts")
        return cls(
            target,
            status,
            int(row["training_support"]),
            quantiles=tuple(float(q["value"]) for q in row["quantiles"]),
            observed_value=observed,
            scope_closed=closed,
            counts=None if counts is None else tuple((float(c["value"]), float(c["share"])) for c in counts),
        )

    @property
    def available(self) -> bool:
        return self.status == "available"

    # ---- reading it ----

    def _values(self) -> tuple[float, ...]:
        floor = self.target.floor
        assert self.quantiles is not None
        return tuple(max(floor, v) for v in self.quantiles) if floor is not None else self.quantiles

    def cdf(self, boundary: float) -> Chance:
        """P(X ≤ boundary), with the unknown tails as bounds."""
        if not math.isfinite(boundary):
            raise ValueError("a finite boundary")
        if not self.available:
            return Chance.unavailable(self.status)
        if self.target.task is not TargetTask.REGRESSION:
            raise ValueError("a quantile CDF needs a regression target")
        if self.scope_closed:
            return Chance.at(float(self.observed_value <= boundary), OBSERVED)
        if self.counts is not None:
            return Chance.at(math.fsum(p for v, p in self.counts if v <= boundary), COUNTED)
        floor = self.target.floor
        if floor is not None and boundary < floor:
            return Chance.at(0.0, SUPPORT)
        values = self._values()
        left, right = bisect_left(values, boundary), bisect_right(values, boundary)
        if left < right:
            lo, hi = LEVELS[left], LEVELS[right - 1]
            if left == 0:
                lo = 0.0
            if right == len(values):
                hi = 1.0
            return Chance.at(lo, CDF) if lo == hi else Chance.between(lo, hi, CDF)
        if left == 0:
            return Chance.between(0.0, LEVELS[0], CDF)
        if left == len(values):
            return Chance.between(LEVELS[-1], 1.0, CDF)
        fraction = (boundary - values[left - 1]) / (values[left] - values[left - 1])
        return Chance.at(LEVELS[left - 1] + fraction * (LEVELS[left] - LEVELS[left - 1]), CDF)

    def chance(self, comparator: str, line: float) -> Chance:
        """P(the comparator holds at the line): over, under, at_least, at_most, equals, wins (a margin above 0)."""
        if comparator == "wins":
            line = 0.0
        if not math.isfinite(line):
            raise ValueError("a finite line")
        if not self.available:
            return Chance.unavailable(self.status)
        if self.scope_closed:
            return Chance.at(float(_holds(comparator, self.observed_value, line)), OBSERVED)
        if self.target.task is TargetTask.CLASSIFICATION:
            p = self.probability
            return Chance.at(p * _holds(comparator, 1, line) + (1 - p) * _holds(comparator, 0, line), BINARY)
        lattice = self.target.lattice
        below = self.cdf((math.ceil(line / lattice) - 0.5) * lattice)
        upto = self.cdf((math.floor(line / lattice) + 0.5) * lattice)
        match comparator:
            case "under":
                return below
            case "at_least":
                return below.complement()
            case "at_most":
                return upto
            case "over" | "wins":
                return upto.complement()
            case "equals":
                if line / lattice != round(line / lattice):
                    return Chance.at(0.0, LATTICE)
                return upto.minus(below)
        raise ValueError(f"unknown comparator {comparator!r}")

    def dots(self) -> tuple[float, ...] | None:
        """Twenty dots of the simulated games, as the old reading drew them (reading.dots: np.quantile of the paths at
        (k + 0.5) / 20, linear, to a tenth), from the engine's count when it counts whole games of its
        training_support; none otherwise."""
        if not self.available or self.counts is None or self.training_support < 2:
            return None
        n = self.training_support
        games = [round(p * n) for _, p in self.counts]
        whole = all(abs(p * n - k) <= COUNT_TOLERANCE for (_, p), k in zip(self.counts, games, strict=True))
        if not whole or sum(games) != n:
            return None
        values = [v for v, _ in self.counts]
        ends = list(itertools.accumulate(games))  # the sorted games: index j holds values[bisect_right(ends, j)]

        def game(j: int) -> float:
            return values[bisect_right(ends, j)]

        out = []
        for level in DOT_LEVELS:
            h = (n - 1) * level
            below = math.floor(h)
            low, high = game(below), game(min(below + 1, n - 1))
            out.append(round((low + (h - below) * (high - low)) * 10) / 10)  # numpy's round: half to even, a tenth
        return tuple(out)

    def likely_range(self) -> LikelyRange | None:
        """Middle (50th), likely (25th–75th) and range (10th–90th), floored; None when there is no regression."""
        if not self.available or self.target.task is not TargetTask.REGRESSION:
            return None
        v = dict(zip(LEVELS, self._values(), strict=True))
        return LikelyRange(v[0.50], v[0.25], v[0.75], v[0.10], v[0.90])


def _holds(comparator: str, value: float, line: float) -> bool:
    return {
        "over": value > line,
        "wins": value > 0,
        "under": value < line,
        "at_least": value >= line,
        "at_most": value <= line,
        "equals": value == line,
    }[comparator]


def _support(row: dict) -> str:
    """Whether an engine row is usable, else why not (site_forecast._support)."""
    if not row.get("available"):
        return str(row.get("status") or "unavailable")
    if row.get("scope_closed") is True and row.get("observed_available") is True:
        return "available"
    if (row.get("training_support") or 0) <= 0:
        return "unavailable_no_training_support"
    if row.get("task") == "classification" and row.get("target_recipe_status") != "ready":
        return "unavailable_" + str(row.get("target_recipe_status", "target_recipe"))
    return "available"
