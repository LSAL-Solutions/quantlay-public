"""Where the points come from: each offence against the other defence, ring by ring from the line out, and each ring's
measures (backend db 0007's insight_matchups, _directions, _rings, _measures; the app's MatchupRings).

Before the backend, the old reading carried this block as `matchupRings` (quantmodel
src/__v1/hypervolume/matchup_rings.py for_game; contract quantlay docs/handoffs/matchup-rings.md). An engine hands the
same block over in its insights section (`matchup_rings`); MatchupRings reads it and checks it as the slots check it, so
a block they would refuse is left out whole (owner 2026-10-14: restore what the old reading showed).
"""

from __future__ import annotations

import math
from dataclasses import dataclass
from datetime import datetime

RINGS = ("line", "run", "pocket", "coverage")
UNITS = ("pct", "yds", "sec", "number")
SLACK = 0.051  # the UI's slack: a ring's parts add up to it


class MatchupRefusal(ValueError):
    """A matchup block the slots would refuse."""


@dataclass(frozen=True, slots=True)
class MatchupMeasure:
    key: str
    ordinal: int
    label: str
    unit: str
    offence: float | None
    defence: float | None
    matchup: float | None
    league: float | None
    offence_wants_higher: bool | None


@dataclass(frozen=True, slots=True)
class MatchupRing:
    ring: str
    label: str
    offence_unit: str | None
    defence_unit: str | None
    offence_pts: float
    defence_pts: float
    carried_pts: float
    pts: float
    untracked: float
    measures: tuple[MatchupMeasure, ...]


@dataclass(frozen=True, slots=True)
class MatchupDirection:
    offence: str
    defence: str
    total_pts: float
    lines: tuple[str, ...]
    rings: tuple[MatchupRing, ...]


@dataclass(frozen=True, slots=True)
class MatchupRings:
    as_of: datetime | None
    through_season: int | None
    through_weeks: tuple[int, ...]
    provisional: bool
    note: str | None
    summary: tuple[str, ...]
    directions: tuple[MatchupDirection, ...]

    @classmethod
    def from_block(cls, block: object, teams: set[str]) -> MatchupRings:
        """The old reading's `matchupRings` block (version 1) for a game between [teams]."""
        if not isinstance(block, dict) or block.get("version", 1) != 1:
            raise MatchupRefusal("matchup_rings: a version 1 block")
        through = block.get("through") or {}
        weeks = through.get("weeks") or []
        if not isinstance(weeks, list) or not all(isinstance(w, int) for w in weeks):
            raise MatchupRefusal("matchup_rings: through.weeks are weeks")
        season = through.get("season")
        if season is not None and not isinstance(season, int):
            raise MatchupRefusal("matchup_rings: through.season a season")
        directions = tuple(_direction(d, teams) for d in block.get("directions") or [])
        if len({d.offence for d in directions}) != len(directions):
            raise MatchupRefusal("matchup_rings: one direction an offence")
        return cls(
            _when(block.get("asOf")),
            season,
            tuple(weeks),
            block.get("provisional") is True,
            _optional_text(block.get("note")),
            tuple(_texts(block.get("summary"))),
            directions,
        )


def _direction(d: object, teams: set[str]) -> MatchupDirection:
    if not isinstance(d, dict):
        raise MatchupRefusal("matchup_rings: a direction is an object")
    offence, defence = d.get("offence"), d.get("defence")
    if offence not in teams or defence not in teams or offence == defence:
        raise MatchupRefusal("matchup_rings: a direction is one team's offence against the other's defence")
    rings = tuple(_ring(r) for r in d.get("rings") or [])
    if len({r.ring for r in rings}) != len(rings):
        raise MatchupRefusal("matchup_rings: one of each ring")
    return MatchupDirection(
        offence, defence, _number(d.get("totalPts"), "totalPts"), tuple(_texts(d.get("lines"))), rings
    )


def _ring(r: object) -> MatchupRing:
    if not isinstance(r, dict) or r.get("ring") not in RINGS:
        raise MatchupRefusal(f"matchup_rings: a ring is one of {RINGS}")
    parts = [_number(r.get(k, 0 if k == "carriedPts" else None), k) for k in ("offencePts", "defencePts", "carriedPts")]
    pts = _number(r.get("pts"), "pts")
    if abs(sum(parts) - pts) > SLACK:
        raise MatchupRefusal(f"matchup_rings: {r['ring']}'s parts add up to its points")
    untracked = _number(r.get("untracked", 0), "untracked")
    if not 0 <= untracked <= 1:
        raise MatchupRefusal("matchup_rings: untracked in [0, 1]")
    label = _optional_text(r.get("label"))
    if label is None:
        raise MatchupRefusal("matchup_rings: a ring has its label")
    measures = tuple(_measure(m, i) for i, m in enumerate(r.get("measures") or []))
    if len({m.key for m in measures}) != len(measures):
        raise MatchupRefusal("matchup_rings: one measure a key")
    return MatchupRing(
        r["ring"],
        label,
        _optional_text(r.get("offenceUnit")),
        _optional_text(r.get("defenceUnit")),
        *parts,
        pts,
        untracked,
        measures,
    )


def _measure(m: object, ordinal: int) -> MatchupMeasure:
    if not isinstance(m, dict) or m.get("unit") not in UNITS:
        raise MatchupRefusal(f"matchup_rings: a measure's unit is one of {UNITS}")
    key, label = _optional_text(m.get("key")), _optional_text(m.get("label"))
    if key is None or label is None:
        raise MatchupRefusal("matchup_rings: a measure has its key and label")
    higher = m.get("offenceWantsHigher")
    if higher is not None and not isinstance(higher, bool):
        raise MatchupRefusal("matchup_rings: offenceWantsHigher true, false or none")
    values = [None if m.get(k) is None else _number(m.get(k), k) for k in ("offence", "defence", "matchup", "league")]
    return MatchupMeasure(key, ordinal, label, m["unit"], *values, higher)


def _number(value: object, name: str) -> float:
    if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(value):
        raise MatchupRefusal(f"matchup_rings: {name} a finite number")
    return float(value)


def _optional_text(value: object) -> str | None:
    if value is None:
        return None
    if not isinstance(value, str) or not value.strip():
        raise MatchupRefusal("matchup_rings: a text is words")
    return value


def _texts(value: object) -> list[str]:
    if value is None:
        return []
    if not isinstance(value, list) or not all(isinstance(t, str) for t in value):
        raise MatchupRefusal("matchup_rings: a list of sentences")
    return value


def _when(value: object) -> datetime | None:
    if value is None:
        return None
    try:
        return datetime.fromisoformat(str(value).replace("Z", "+00:00"))
    except ValueError as error:
        raise MatchupRefusal("matchup_rings: asOf an instant") from error
