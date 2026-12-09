"""What an engine says beside its distributions: the Teams tab's volumes, rates and watch list, and the game's
scripts, tipping points and edges (backend db 0007's slots insight_team_volumes, insight_team_rates,
insight_watch_items, insight_scripts, insight_tipping_points, insight_edges).

Before the backend, the old reading built them from the simulated games and the laws (quantmodel
src/__v1/hypervolume/reading.py edges_and_teams: plays, pass share, carries and targets from the paths, the quarterback,
the staff, the opponent's defence, each unit's rate against the league's, the watch list). An engine may hand them over
in its completed document's optional `insights` section (owner 2026-10-14: the migration reproduces what worked; any
engine may fill it, so swapping engines changes nothing here); the forecast worker writes them beside the forecast.
"""

from __future__ import annotations

import math
import re
from dataclasses import dataclass

from ..ids import GameId
from .matchup_rings import MatchupRefusal, MatchupRings


class InsightRefusal(ValueError):
    """An insights section the slots would refuse."""


@dataclass(frozen=True, slots=True)
class OpponentDefense:
    games: int
    rush_allowed: float
    rush_rank: int
    pass_allowed: float
    pass_rank: int


@dataclass(frozen=True, slots=True)
class TeamVolumes:
    team: str
    plays: float
    pass_per100: int
    carries: float
    targets: float
    qb_starter: str | None = None
    qb_td_rate: float | None = None
    head_coach: str | None = None
    offensive_coordinator: str | None = None
    defensive_coordinator: str | None = None
    opponent_defense: OpponentDefense | None = None


@dataclass(frozen=True, slots=True)
class TeamRate:
    team: str
    rate_key: str
    tonight: float
    league: float


@dataclass(frozen=True, slots=True)
class WatchItem:
    team: str
    item_key: str
    ordinal: int
    name: str
    unit: str
    threshold: float
    value: float
    past: bool


@dataclass(frozen=True, slots=True)
class GameScript:
    """How it might go: a halftime script, how often, who wins from it and the final score."""

    key: str
    ordinal: int
    name: str
    share: int
    home_win: int
    away_win: int
    home_final: float
    away_final: float


@dataclass(frozen=True, slots=True)
class TippingPoint:
    """A moment that swings the game: how often it happens, and who wins when it does."""

    key: str
    ordinal: int
    label: str
    share: int
    home_win: int
    away_win: int


@dataclass(frozen=True, slots=True)
class Edge:
    """Where the edge is, one layer: the side it leans to, how strongly, in a sentence, and how much it counts."""

    key: str
    ordinal: int
    name: str
    side: str
    strength: float
    text: str
    matters: str
    rho: float | None = None


@dataclass(frozen=True, slots=True)
class FeaturedProp:
    """A prop to watch (the old reading's featured): a headline player at his main stat, strongest lean first."""

    ordinal: int
    player_id: str
    target: str


@dataclass(frozen=True, slots=True)
class EngineInsights:
    volumes: tuple[TeamVolumes, ...] = ()
    rates: tuple[TeamRate, ...] = ()
    watch: tuple[WatchItem, ...] = ()
    scripts: tuple[GameScript, ...] = ()
    tipping: tuple[TippingPoint, ...] = ()
    edges: tuple[Edge, ...] = ()
    matchups: MatchupRings | None = None  # where the points come from (the old reading's matchupRings)
    featured: tuple[FeaturedProp, ...] = ()

    @property
    def empty(self) -> bool:
        return not (
            self.volumes
            or self.rates
            or self.watch
            or self.scripts
            or self.tipping
            or self.edges
            or self.matchups
            or self.featured
        )

    @classmethod
    def from_engine(cls, document: dict, game: GameId) -> EngineInsights:
        """The document's `insights` section for [game]'s two teams; none when it has none."""
        section = document.get("insights")
        if section is None:
            return cls()
        if not isinstance(section, dict):
            raise InsightRefusal("insights: an object")
        teams = {str(game.home), str(game.away)}
        reader = _Reader(teams)
        volumes = tuple(reader.volumes(v) for v in section.get("team_volumes") or [])
        rates = tuple(reader.rate(r) for r in section.get("team_rates") or [])
        watch = tuple(reader.watch(w, i) for i, w in enumerate(section.get("watch_items") or []))
        scripts = tuple(reader.script(r, i) for i, r in enumerate(section.get("scripts") or []))
        tipping = tuple(reader.tipping(r, i) for i, r in enumerate(section.get("tipping_points") or []))
        edges = tuple(reader.edge(r, i) for i, r in enumerate(section.get("edges") or []))
        featured = tuple(reader.featured(r, i) for i, r in enumerate(section.get("featured_props") or []))
        if len({(f.player_id, f.target) for f in featured}) != len(featured):
            raise InsightRefusal("insights: a prop to watch once")
        if len({v.team for v in volumes}) != len(volumes):
            raise InsightRefusal("insights: one team_volumes row a team")
        if len({(r.team, r.rate_key) for r in rates}) != len(rates):
            raise InsightRefusal("insights: one rate a team and key")
        if len({(w.team, w.item_key) for w in watch}) != len(watch):
            raise InsightRefusal("insights: one watch item a team and key")
        for name, rows in (("script", scripts), ("tipping point", tipping), ("edge", edges)):
            if len({r.key for r in rows}) != len(rows):
                raise InsightRefusal(f"insights: one {name} a key")
        try:
            block = section.get("matchup_rings")
            matchups = None if block is None else MatchupRings.from_block(block, teams)
        except MatchupRefusal as error:
            raise InsightRefusal(str(error)) from error
        return cls(volumes, rates, watch, scripts, tipping, edges, matchups, featured)


KEY = re.compile(r"^[a-z][a-z0-9_]*$")
GSIS = re.compile(r"^00-\d{7}$")
SIDES = re.compile(r"^[A-Z]{2,3}$")


class _Reader:
    """One section's rows, each checked as its slot checks it."""

    def __init__(self, teams: set[str]) -> None:
        self._teams = teams

    def _team(self, row: dict) -> str:
        team = row.get("team")
        if team not in self._teams:
            raise InsightRefusal(f"insights: {team!r} is not one of the game's teams")
        return team

    @staticmethod
    def _number(row: dict, key: str, *, minimum: float | None = None) -> float:
        value = row.get(key)
        if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(value):
            raise InsightRefusal(f"insights: {key} a finite number")
        if minimum is not None and value < minimum:
            raise InsightRefusal(f"insights: {key} at least {minimum}")
        return float(value)

    @staticmethod
    def _text(row: dict, key: str) -> str | None:
        value = row.get(key)
        if value is None:
            return None
        if not isinstance(value, str) or not value.strip():
            raise InsightRefusal(f"insights: {key} a name")
        return value

    def volumes(self, row: dict) -> TeamVolumes:
        share = self._number(row, "pass_per100")
        if share != int(share) or not 0 <= share <= 100:
            raise InsightRefusal("insights: pass_per100 a whole number in 100")
        starter = self._text(row, "qb_starter")
        rate = None if row.get("qb_td_rate") is None else self._number(row, "qb_td_rate")
        if (starter is None) != (rate is None):
            raise InsightRefusal("insights: a quarterback comes with his touchdown rate")
        defense = row.get("opponent_defense")
        return TeamVolumes(
            self._team(row),
            self._number(row, "plays", minimum=0),
            int(share),
            self._number(row, "carries", minimum=0),
            self._number(row, "targets", minimum=0),
            starter,
            rate,
            self._text(row, "head_coach"),
            self._text(row, "offensive_coordinator"),
            self._text(row, "defensive_coordinator"),
            None if defense is None else self._defense(defense),
        )

    def _defense(self, row: dict) -> OpponentDefense:
        ranks = [self._number(row, k) for k in ("rush_rank", "pass_rank")]
        if any(r != int(r) or not 1 <= r <= 32 for r in ranks):
            raise InsightRefusal("insights: a defence's ranks are 1 to 32")
        games = self._number(row, "games", minimum=0)
        return OpponentDefense(
            int(games),
            self._number(row, "rush_allowed"),
            int(ranks[0]),
            self._number(row, "pass_allowed"),
            int(ranks[1]),
        )

    def rate(self, row: dict) -> TeamRate:
        key = self._text(row, "rate_key")
        if key is None:
            raise InsightRefusal("insights: a rate names its key")
        return TeamRate(self._team(row), key, self._number(row, "tonight"), self._number(row, "league"))

    def watch(self, row: dict, ordinal: int) -> WatchItem:
        key, name, unit = (self._text(row, k) for k in ("item_key", "name", "unit"))
        if key is None or name is None or unit is None or not isinstance(row.get("past"), bool):
            raise InsightRefusal("insights: a watch item has its key, name, unit and whether it is past")
        return WatchItem(
            self._team(row),
            key,
            ordinal,
            name,
            unit,
            self._number(row, "threshold"),
            self._number(row, "value"),
            row["past"],
        )

    def _key(self, row: dict, name: str) -> str:
        key = row.get(name)
        if not isinstance(key, str) or not KEY.fullmatch(key):
            raise InsightRefusal(f"insights: {name} in lower snake case")
        return key

    def _per100(self, row: dict, key: str) -> int:
        value = self._number(row, key)
        if value != int(value) or not 0 <= value <= 100:
            raise InsightRefusal(f"insights: {key} a whole number in 100")
        return int(value)

    def _named(self, row: dict, key: str) -> str:
        value = self._text(row, key)
        if value is None:
            raise InsightRefusal(f"insights: {key} required")
        return value

    def script(self, row: dict, ordinal: int) -> GameScript:
        return GameScript(
            self._key(row, "key"),
            ordinal,
            self._named(row, "name"),
            self._per100(row, "share"),
            self._per100(row, "home_win"),
            self._per100(row, "away_win"),
            self._number(row, "home_final"),
            self._number(row, "away_final"),
        )

    def tipping(self, row: dict, ordinal: int) -> TippingPoint:
        return TippingPoint(
            self._key(row, "key"),
            ordinal,
            self._named(row, "label"),
            self._per100(row, "share"),
            self._per100(row, "home_win"),
            self._per100(row, "away_win"),
        )

    def edge(self, row: dict, ordinal: int) -> Edge:
        side = row.get("side")
        if not isinstance(side, str) or not (SIDES.fullmatch(side) or side in ("even", "none", "waiting")):
            raise InsightRefusal("insights: an edge's side is a team, even, none or waiting")
        strength = self._number(row, "strength")
        if not 0 <= strength <= 1:
            raise InsightRefusal("insights: an edge's strength is in [0, 1]")
        rho = None if row.get("rho") is None else self._number(row, "rho")
        return Edge(
            self._key(row, "key"),
            ordinal,
            self._named(row, "name"),
            side,
            strength,
            self._named(row, "text"),
            self._named(row, "matters"),
            rho,
        )

    def featured(self, row: dict, ordinal: int) -> FeaturedProp:
        player, target = row.get("player_id"), row.get("target")
        if not isinstance(player, str) or not GSIS.fullmatch(player):
            raise InsightRefusal("insights: a prop to watch names its player (a GSIS id)")
        if not isinstance(target, str) or not KEY.fullmatch(target):
            raise InsightRefusal("insights: a prop to watch names its target")
        return FeaturedProp(ordinal, player, target)
