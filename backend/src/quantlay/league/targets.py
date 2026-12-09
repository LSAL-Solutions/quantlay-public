"""What a forecast, market or outcome is about (docs/backend/domain-model.md §1): a subject, a target and a horizon.

The target registry is the engine's (quantmodel market_targets.py TARGET_SPECS). The database holds it (migration
0001) and is its one copy here: a TargetRegistry is loaded from it, never written out again in code.
"""

from __future__ import annotations

from collections.abc import Iterable
from dataclasses import dataclass
from enum import StrEnum

from ..ids import PlayerId, TeamCode


class Horizon(StrEnum):
    FULL_GAME = "full_game"
    FIRST_HALF = "first_half"
    SECOND_HALF = "second_half"
    Q1 = "q1"
    Q2 = "q2"
    Q3 = "q3"
    Q4 = "q4"

    @classmethod
    def from_engine(cls, name: str) -> Horizon:
        """The engine's and the books' names: fullGame, firstHalf, secondHalf, q1…q4."""
        return _ENGINE_HORIZONS[name]

    @property
    def engine_name(self) -> str:
        return _ENGINE_NAMES[self]


_ENGINE_HORIZONS = {
    "fullGame": Horizon.FULL_GAME,
    "firstHalf": Horizon.FIRST_HALF,
    "secondHalf": Horizon.SECOND_HALF,
    "q1": Horizon.Q1,
    "q2": Horizon.Q2,
    "q3": Horizon.Q3,
    "q4": Horizon.Q4,
}
_ENGINE_NAMES = {horizon: name for name, horizon in _ENGINE_HORIZONS.items()}


class SubjectKind(StrEnum):
    PLAYER = "player"
    TEAM = "team"
    GAME = "game"


class TargetTask(StrEnum):
    REGRESSION = "regression"
    CLASSIFICATION = "classification"


class TargetUnits(StrEnum):
    YARDS = "yards"
    COUNT = "count"
    POINTS = "points"
    INDICATOR = "indicator"


@dataclass(frozen=True, slots=True)
class Subject:
    """A player, a team, or the game itself. Exactly one id for a player or team; none for the game."""

    kind: SubjectKind
    player: PlayerId | None = None
    team: TeamCode | None = None

    def __post_init__(self) -> None:
        expected = {
            SubjectKind.PLAYER: (True, False),
            SubjectKind.TEAM: (False, True),
            SubjectKind.GAME: (False, False),
        }
        if (self.player is not None, self.team is not None) != expected[self.kind]:
            raise ValueError(f"a {self.kind} subject has the wrong ids")

    @classmethod
    def of_player(cls, player: PlayerId) -> Subject:
        return cls(SubjectKind.PLAYER, player=player)

    @classmethod
    def of_team(cls, team: TeamCode) -> Subject:
        return cls(SubjectKind.TEAM, team=team)

    @classmethod
    def game(cls) -> Subject:
        return cls(SubjectKind.GAME)

    @property
    def key(self) -> str:
        """The database's subject_key: the player's id, the team's code, or game."""
        return str(self.player or self.team or "game")


@dataclass(frozen=True, slots=True)
class Target:
    """A measured quantity: passing_yards, anytime_touchdown. Its task says what a distribution of it holds."""

    name: str
    task: TargetTask
    units: TargetUnits

    @property
    def floor(self) -> float | None:
        """Counts and unsigned points can't be below zero; margins and yards can."""
        if self.units in (TargetUnits.COUNT, TargetUnits.POINTS) and self.name not in ("team_margin", "home_margin"):
            return 0.0
        return None

    @property
    def lattice(self) -> float:
        """The step its values take: credited sacks come in halves, every other count in wholes."""
        return 0.5 if self.name == "sacks" else 1.0


class UnknownTarget(LookupError):
    pass


class TargetRegistry:
    """Every target, and which subjects and horizons each is legal for."""

    def __init__(self, targets: Iterable[Target], scopes: Iterable[tuple[str, SubjectKind, Horizon]]) -> None:
        self._targets = {t.name: t for t in targets}
        self._scopes = frozenset(scopes)
        unknown = {name for name, _, _ in self._scopes} - set(self._targets)
        if unknown:
            raise ValueError(f"scopes name unknown targets: {sorted(unknown)}")

    def __len__(self) -> int:
        return len(self._targets)

    def target(self, name: str) -> Target:
        try:
            return self._targets[name]
        except KeyError:
            raise UnknownTarget(name) from None

    def allows(self, name: str, subject: SubjectKind, horizon: Horizon) -> bool:
        return (name, subject, horizon) in self._scopes
