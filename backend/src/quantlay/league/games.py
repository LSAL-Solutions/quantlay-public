"""A game and its timeline (docs/backend/domain-model.md §3 Game, GameState; §5.1).

Workers tell a game what happened (kick_off, record_score, finish, postpone, reschedule, cancel); none sets its status.
The database's guard keeps the same machine, so a writer that skipped this class would still be refused.
"""

from __future__ import annotations

from dataclasses import dataclass, replace
from datetime import datetime
from enum import StrEnum

from ..ids import GameId


class GameStatus(StrEnum):
    SCHEDULED = "scheduled"
    IN_PROGRESS = "in_progress"
    FINAL = "final"
    POSTPONED = "postponed"
    CANCELLED = "cancelled"


class GameRefusal(ValueError):
    """What a game won't do: a transition its machine doesn't allow."""


@dataclass(frozen=True, slots=True)
class Score:
    away: int
    home: int
    away_periods: tuple[int, ...] = ()
    home_periods: tuple[int, ...] = ()

    def __post_init__(self) -> None:
        if min(self.away, self.home, *self.away_periods, *self.home_periods, 0) < 0:
            raise ValueError("a score is never negative")
        if len(self.away_periods) != len(self.home_periods):
            raise ValueError("both teams have a score for every period")

    @property
    def reconciled(self) -> bool:
        return sum(self.away_periods) == self.away and sum(self.home_periods) == self.home

    @property
    def overtime(self) -> bool:
        return len(self.home_periods) > 4


class Game:
    """One game: its teams (from its id), venue, kickoff, status and score."""

    def __init__(
        self,
        id: GameId,
        venue: str,
        kickoff_at: datetime,
        status: GameStatus = GameStatus.SCHEDULED,
        score: Score | None = None,
        kicked_off_at: datetime | None = None,
        finaled_at: datetime | None = None,
        postponed_at: datetime | None = None,
        cancelled_at: datetime | None = None,
    ) -> None:
        self.id = id
        self._venue = venue
        self._kickoff_at = kickoff_at
        self._status = status
        self._score = score
        self._kicked_off_at = kicked_off_at
        self._finaled_at = finaled_at
        self._postponed_at = postponed_at
        self._cancelled_at = cancelled_at

    @classmethod
    def schedule(cls, id: GameId, venue: str, kickoff_at: datetime) -> Game:
        return cls(id, venue, kickoff_at)

    # ---- what it holds ----

    @property
    def venue(self) -> str:
        return self._venue

    @property
    def kickoff_at(self) -> datetime:
        return self._kickoff_at

    @property
    def status(self) -> GameStatus:
        return self._status

    @property
    def score(self) -> Score | None:
        return self._score

    @property
    def kicked_off_at(self) -> datetime | None:
        return self._kicked_off_at

    @property
    def finaled_at(self) -> datetime | None:
        return self._finaled_at

    @property
    def postponed_at(self) -> datetime | None:
        return self._postponed_at

    @property
    def cancelled_at(self) -> datetime | None:
        return self._cancelled_at

    @property
    def settled(self) -> bool:
        """It no longer changes."""
        return self._status in (GameStatus.FINAL, GameStatus.CANCELLED)

    @property
    def live(self) -> bool:
        return self._status is GameStatus.IN_PROGRESS

    # ---- what can happen to it ----

    def _require(self, *statuses: GameStatus, to: GameStatus) -> None:
        if self._status not in statuses:
            raise GameRefusal(f"game {self.id} cannot go from {self._status} to {to}")

    def move(self, venue: str, kickoff_at: datetime) -> None:
        """The schedule changed its venue or time (before kickoff)."""
        self._require(GameStatus.SCHEDULED, GameStatus.POSTPONED, to=self._status)
        self._venue, self._kickoff_at = venue, kickoff_at

    def kick_off(self, at: datetime, score: Score | None = None) -> None:
        self._require(GameStatus.SCHEDULED, to=GameStatus.IN_PROGRESS)
        self._status, self._kicked_off_at = GameStatus.IN_PROGRESS, at
        self._score = score or Score(0, 0)

    def record_score(self, score: Score) -> None:
        self._require(GameStatus.IN_PROGRESS, to=GameStatus.IN_PROGRESS)
        self._score = score

    def finish(self, score: Score, at: datetime) -> None:
        self._require(GameStatus.IN_PROGRESS, to=GameStatus.FINAL)
        self._status, self._score, self._finaled_at = GameStatus.FINAL, score, at

    def postpone(self, at: datetime) -> None:
        self._require(GameStatus.SCHEDULED, to=GameStatus.POSTPONED)
        self._status, self._postponed_at = GameStatus.POSTPONED, at

    def reschedule(self, kickoff_at: datetime) -> None:
        self._require(GameStatus.POSTPONED, to=GameStatus.SCHEDULED)
        if kickoff_at == self._kickoff_at:
            raise GameRefusal(f"game {self.id} is rescheduled with a new kickoff")
        self._status, self._kickoff_at = GameStatus.SCHEDULED, kickoff_at

    def cancel(self, at: datetime) -> None:
        self._require(GameStatus.SCHEDULED, GameStatus.POSTPONED, to=GameStatus.CANCELLED)
        self._status, self._cancelled_at = GameStatus.CANCELLED, at


class GamePhase(StrEnum):
    IN_PLAY = "in_play"
    END_OF_PERIOD = "end_of_period"
    HALFTIME = "halftime"
    FINAL = "final"


@dataclass(frozen=True, slots=True)
class Clock:
    period: int
    seconds_remaining: int

    def __post_init__(self) -> None:
        if self.period < 1 or not 0 <= self.seconds_remaining <= 900:
            raise ValueError(f"not a game clock: period {self.period}, {self.seconds_remaining}s")

    @property
    def display(self) -> str:
        """Q3 6:14, or OT 2:00."""
        label = f"Q{self.period}" if self.period <= 4 else ("OT" if self.period == 5 else f"OT{self.period - 4}")
        return f"{label} {self.seconds_remaining // 60}:{self.seconds_remaining % 60:02d}"


@dataclass(frozen=True, slots=True)
class FieldPosition:
    possession: str  # away | home
    down: int | None
    to_go: int | None
    yardline_100: int | None

    def __post_init__(self) -> None:
        if self.possession not in ("away", "home"):
            raise ValueError("possession is away or home")
        if (self.down is None) != (self.to_go is None) or (self.down is not None and not 1 <= self.down <= 4):
            raise ValueError("a down comes with its distance, 1 to 4")


@dataclass(frozen=True, slots=True)
class Drive:
    """The drive the next snap belongs to: its number, the snaps already run in it, and the yards they gained."""

    number: int
    plays: int
    yards: int | None


@dataclass(frozen=True, slots=True)
class GameState:
    """One observed moment of a game, written once; its revision only rises."""

    game: GameId
    revision: int
    observed_at: datetime
    phase: GamePhase
    clock: Clock
    score: Score
    field: FieldPosition | None = None
    last_play: str | None = None
    event: str = "play"  # what moved: play, timeout, two_minute, possession, score, quarter, …
    pending: str | None = None  # kickoff | safety_kick: the next snap is a free kick
    timeouts: tuple[int, int] | None = None  # (away, home) left
    second_half_receiver: str | None = None  # away | home
    drive: Drive | None = None
    state_sha256: str | None = None  # the exact state document the engine was given

    def __post_init__(self) -> None:
        if self.revision < 0:
            raise ValueError("a state revision is never negative")

    def after(self, other: GameState | None) -> bool:
        return other is None or self.revision > other.revision

    def with_revision(self, revision: int) -> GameState:
        return replace(self, revision=revision)
