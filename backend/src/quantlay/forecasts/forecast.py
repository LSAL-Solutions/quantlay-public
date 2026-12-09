"""A forecast (docs/backend/domain-model.md §3 Forecast, §4, §11.2): the engine's marginal output for one game, its
nodes, and what the pages read from it.

A forecast is built once from the engine's exact native document and never changes. It names its release (bundle,
model revision); its nodes map the release's node ids to players and teams (no graph is copied). What the pages need
from its distributions is derived here, once: a summary per horizon, and a readout per quoted line.
"""

from __future__ import annotations

import hashlib
import json
from dataclasses import dataclass, field
from datetime import UTC, datetime
from enum import StrEnum
from uuid import UUID

from ..ids import GameId, PlayerId, TeamCode, new_id
from ..league.targets import Horizon, Subject, SubjectKind, TargetRegistry
from ..markets.market import Comparator, Line, Market, SettlementRule
from .distribution import BOOLEAN, Chance, Distribution, LikelyRange

# Book distances the engine's touchdown-yards convention doesn't match yet (site_forecast.bind_book_readouts).
UNVERIFIED_DISTANCE = ("touchdown_yards", "longest_touchdown")
NOT_EMITTED = "unavailable_target_not_emitted"
COACHES = ("coach", "coach_identity")


class ForecastKind(StrEnum):
    PREGAME = "pregame"
    LIVE = "live"


class ForecastRefusal(ValueError):
    """An engine document this backend won't take as a forecast."""


@dataclass(frozen=True, slots=True)
class ForecastEntity:
    """One node of the release's graph, as this forecast published it."""

    node_id: str
    node_type: str
    family: str | None = None
    role: str | None = None
    player: PlayerId | None = None
    team: TeamCode | None = None
    name: str | None = None

    @property
    def subject(self) -> Subject | None:
        """Who its rows are about: a player, a team, the game; None for a coach or a unit."""
        if self.node_type == "game":
            return Subject.game()
        if self.node_type == "team_unit" and self.team is not None:
            return Subject.of_team(self.team)
        if self.player is not None and self.node_type not in COACHES:
            return Subject.of_player(self.player)
        return None


@dataclass(frozen=True, slots=True)
class EngineIdentity:
    """Which engine, release and exact bytes a forecast came from. engine is the forecasting engine that made it
    (forecasting.engines: tensorlens, hypervolume), as the inbox recorded it from the login that handed it over."""

    prediction_digest: str
    bundle_id: str
    model_revision: str
    engine_revision: str
    native_sha256: str
    completion_receipt_sha256: str
    engine: str
    provenance: dict = field(default_factory=dict, compare=False)


@dataclass(frozen=True, slots=True)
class ForecastSummary:
    """Who wins, the tie, overtime, who scores first, and the score and total ranges, for one horizon."""

    horizon: Horizon
    home_win: Chance
    away_win: Chance
    tie: Chance
    overtime: Chance
    home_first_score: Chance
    away_first_score: Chance
    home_points: LikelyRange | None
    away_points: LikelyRange | None
    total_points: LikelyRange | None
    home_touchdowns: LikelyRange | None
    away_touchdowns: LikelyRange | None
    total_dots: tuple[float, ...] | None = None  # twenty dots of the total, from the engine's count
    margin_dots: tuple[float, ...] | None = None  # and of the away side's margin (away minus home), as the old reading


@dataclass(frozen=True, slots=True)
class LineReadout:
    """A market's chance at one line: yes (its question holds), no, and push."""

    market: UUID
    line: Line
    yes: Chance
    no: Chance
    push: Chance


@dataclass(frozen=True, slots=True)
class Placed:
    """A distribution in its place: about whom, at which horizon, from which node."""

    subject: Subject
    horizon: Horizon
    node_id: str
    distribution: Distribution


def _population_ok(population: object) -> bool:
    """A receipt's population names its run by a sha256; anything else is no population."""
    sha = population.get("sha256") if isinstance(population, dict) else None
    return isinstance(sha, str) and len(sha) == 64 and all(c in "0123456789abcdef" for c in sha)


class Forecast:
    def __init__(
        self,
        id: UUID,
        game: GameId,
        kind: ForecastKind,
        identity: EngineIdentity,
        computed_at: datetime,
        entities: tuple[ForecastEntity, ...],
        distributions: tuple[Placed, ...],
        state_revision: int | None = None,
        forecast_time: datetime | None = None,
        source_availability: str = "unknown",
        calibrated: bool = False,
        production_qualified: bool = False,
    ) -> None:
        if (kind is ForecastKind.LIVE) != (state_revision is not None):
            raise ForecastRefusal("a live forecast names its game state; a pregame one doesn't")
        self.id = id
        self.game = game
        self.kind = kind
        self.identity = identity
        self.computed_at = computed_at
        self.state_revision = state_revision
        self.forecast_time = forecast_time
        self.source_availability = source_availability
        self.calibrated = calibrated
        self.production_qualified = production_qualified
        self._entities = entities
        self._placed = {(p.subject.key, p.distribution.target.name, p.horizon): p for p in distributions}
        if len(self._placed) != len(distributions):
            raise ForecastRefusal("one distribution per subject, target and horizon")
        nodes = {e.node_id for e in entities}
        if any(p.node_id not in nodes for p in distributions):
            raise ForecastRefusal("every distribution comes from one of the forecast's nodes")

    @classmethod
    def from_engine(
        cls,
        native: dict,
        *,
        registry: TargetRegistry,
        native_sha256: str,
        receipt_sha256: str,
        bundle_id: str,
        engine: str,
        forecast_time: datetime | None = None,
        source_availability: str = "unknown",
        population: dict | None = None,
    ) -> Forecast:
        """An engine's completed native document for one game, as a forecast. Every engine hands over the same
        contract (TensorLens, the hypervolume model); engine names which one made it. `population`: the receipt's
        `population`, the pregame population the engine wrote beside the forecast (its `sha256` names the TensorStore
        run the report's research reads); kept in the identity's provenance when it is one."""
        try:
            game = GameId(native["game_id"])
            rows = native["distribution"]["rows"]
            provenance = native["distribution"]["provenance"]
            metadata = provenance["original_node_metadata"]
        except (KeyError, TypeError, ValueError) as error:
            raise ForecastRefusal(f"not a completed per-game forecast: {error}") from None
        live = native.get("execution_mode") == "live" or int(native.get("state_seq") or 0) > 0
        entities = tuple(_entity(n) for n in metadata)
        by_node = {e.node_id: e for e in entities}
        if len(by_node) != len(entities):
            raise ForecastRefusal("a node id appears twice")
        teams = {e.team for e in entities if e.node_type == "team_unit"}
        if teams != {game.away, game.home} or sum(e.node_type == "game" for e in entities) != 1:
            raise ForecastRefusal("one game node and both of its teams are required")
        placed = []
        for row in rows:
            entity = by_node.get(row["node_id"])
            subject = entity.subject if entity else None
            if subject is None:
                continue
            horizon = Horizon.from_engine(row["horizon"])
            if not registry.allows(row["target"], subject.kind, horizon):
                raise ForecastRefusal(f"{row['target']} isn't a {subject.kind} target at {horizon}")
            placed.append(
                Placed(subject, horizon, entity.node_id, Distribution.from_engine(registry.target(row["target"]), row))
            )
        capabilities = native.get("capabilities") or {}
        identity = EngineIdentity(
            prediction_digest=native["prediction_id"],
            bundle_id=bundle_id,
            model_revision=native["model_revision"],
            engine_revision=native["engine_revision"],
            native_sha256=native_sha256,
            completion_receipt_sha256=receipt_sha256,
            engine=engine,
            provenance={
                k: native.get(k)
                for k in ("release_id", "feature_revision", "history_digest", "state_seq", "event_observed_at_ns")
                if native.get(k) is not None
            }
            | {
                k: provenance.get(k)
                for k in ("observed_state_contract_id", "closed_horizons", "configuration_forecast_time")
                if provenance.get(k) is not None
            }
            | ({"population": dict(population)} if _population_ok(population) else {}),
        )
        computed = datetime.fromtimestamp(int(native["computed_at_ns"]) / 1e9, UTC)
        return cls(
            new_id(),
            game,
            ForecastKind.LIVE if live else ForecastKind.PREGAME,
            identity,
            computed,
            entities,
            tuple(placed),
            state_revision=int(native["state_revision"]) if live else None,
            forecast_time=forecast_time,
            source_availability=source_availability,
            calibrated=capabilities.get("calibrated") is True,
            production_qualified=capabilities.get("production_qualified") is True,
        )

    # ---- what it holds ----

    @property
    def entities(self) -> tuple[ForecastEntity, ...]:
        return self._entities

    @property
    def distributions(self) -> tuple[Placed, ...]:
        return tuple(self._placed.values())

    @property
    def players(self) -> tuple[ForecastEntity, ...]:
        return tuple(e for e in self._entities if e.subject is not None and e.subject.kind is SubjectKind.PLAYER)

    def content_digest(self) -> str:
        """What the forecast says, without which run said it or when: every distribution (subject, target, horizon,
        status, quantiles, probability, counts, the value so far, whether its horizon is over), in a fixed order.
        Two runs that predict the game the same way share it, whatever their ids, times, nodes and the books' lines."""
        rows = sorted(
            [
                p.subject.key,
                d.target.name,
                str(p.horizon),
                d.status,
                d.quantiles,
                d.probability,
                d.counts,
                d.observed_value,
                d.scope_closed,
            ]
            for p in self._placed.values()
            for d in (p.distribution,)
        )
        return hashlib.sha256(json.dumps(rows, separators=(",", ":"), default=str).encode()).hexdigest()

    def distribution(self, subject: Subject, target: str, horizon: Horizon) -> Distribution | None:
        placed = self._placed.get((subject.key, target, horizon))
        return placed.distribution if placed else None

    # ---- what pages read from it ----

    def summary(self, horizon: Horizon) -> ForecastSummary:
        home, away = Subject.of_team(self.game.home), Subject.of_team(self.game.away)
        game = Subject.game()
        margin = self.distribution(home, "team_margin", horizon)

        def read(dist: Distribution | None, comparator: str, line: float) -> Chance:
            return dist.chance(comparator, line) if dist else Chance.unavailable(NOT_EMITTED)

        def spread(subject: Subject, target: str) -> LikelyRange | None:
            dist = self.distribution(subject, target, horizon)
            return dist.likely_range() if dist else None

        def dots(subject: Subject, target: str) -> tuple[float, ...] | None:
            dist = self.distribution(subject, target, horizon)
            return dist.dots() if dist else None

        return ForecastSummary(
            horizon=horizon,
            home_win=read(margin, "wins", 0),
            away_win=read(margin, "under", 0),
            tie=read(margin, "equals", 0),
            overtime=read(self.distribution(game, "overtime", horizon), "over", 0.5),
            home_first_score=read(self.distribution(home, "first_score", horizon), "over", 0.5),
            away_first_score=read(self.distribution(away, "first_score", horizon), "over", 0.5),
            home_points=spread(home, "team_points"),
            away_points=spread(away, "team_points"),
            total_points=spread(game, "total_points"),
            home_touchdowns=spread(home, "touchdowns"),
            away_touchdowns=spread(away, "touchdowns"),
            total_dots=dots(game, "total_points"),
            margin_dots=dots(away, "team_margin"),
        )

    def readout(self, market: Market, line: Line) -> LineReadout:
        """The chance this forecast gives a market at one line. A question its settlement can push on reads the push
        as its own chance; a boolean question answers no at the line."""
        d = market.definition
        if d.game != self.game:
            raise ForecastRefusal("a readout is of this forecast's own game")
        dist = self.distribution(d.subject, d.target, d.horizon)
        if dist is None or d.target in UNVERIFIED_DISTANCE:
            reason = NOT_EMITTED if dist is None else "unavailable_unverified_book_distance_convention"
            gone = Chance.unavailable(reason)
            return LineReadout(market.id, line, gone, gone, gone)
        at = 0.0 if d.comparator is Comparator.WINS else float(line)
        yes = dist.chance(d.comparator, at)
        if d.settlement in (SettlementRule.PUSH_AT_LINE, SettlementRule.TIE_PUSH):
            no = dist.chance(_STRICT_OPPOSITE[d.comparator], at)
            push = dist.chance("equals", at)
        else:
            no = yes.complement() if d.comparator is Comparator.EQUALS else dist.chance(_OPPOSITE[d.comparator], at)
            push = Chance.at(0.0, BOOLEAN) if dist.available else Chance.unavailable(dist.status)
        return LineReadout(market.id, line, yes, no, push)


_STRICT_OPPOSITE = {Comparator.OVER: "under", Comparator.UNDER: "over", Comparator.WINS: "under"}
_OPPOSITE = {
    Comparator.OVER: "at_most",
    Comparator.UNDER: "at_least",
    Comparator.AT_LEAST: "under",
    Comparator.AT_MOST: "over",
    Comparator.WINS: "at_most",
}


def _entity(node: dict) -> ForecastEntity:
    person, team = node.get("person"), node.get("team")
    player = None
    if person and node.get("node_type") not in COACHES:
        try:
            player = PlayerId(str(person))
        except ValueError:
            player = None
    return ForecastEntity(
        node_id=str(node["node_id"]),
        node_type=str(node["node_type"]),
        family=node.get("family"),
        role=node.get("role"),
        player=player,
        team=TeamCode(team) if team else None,
        name=node.get("name"),
    )


def sha256(raw: bytes) -> str:
    return hashlib.sha256(raw).hexdigest()


def canonical(value: dict) -> bytes:
    return json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode()
