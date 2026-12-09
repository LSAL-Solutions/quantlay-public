"""What happened (docs/backend/domain-model.md §3 Outcome, §5.4): one observed value per game × subject × target ×
horizon, provisional from ESPN's box score, official from nflverse's play-by-play. An official value changes only as
its next revision, with its source."""

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime
from enum import StrEnum

from ..ids import GameId
from .targets import Horizon, Subject, Target, TargetTask


class OutcomeStatus(StrEnum):
    PROVISIONAL = "provisional"
    OFFICIAL = "official"


class OutcomeRefusal(ValueError):
    pass


@dataclass(frozen=True, slots=True)
class OutcomeKey:
    game: GameId
    subject: Subject
    target: Target
    horizon: Horizon


class Outcome:
    def __init__(
        self,
        key: OutcomeKey,
        value: float,
        status: OutcomeStatus,
        source: str,
        observed_at: datetime,
        revision: int = 1,
    ) -> None:
        if key.target.task is TargetTask.CLASSIFICATION and value not in (0, 1):
            raise OutcomeRefusal(f"{key.target.name} is an indicator: 0 or 1, not {value}")
        self.key = key
        self._value = float(value)
        self._status = status
        self._source = source
        self._observed_at = observed_at
        self._revision = revision
        self._changed = False

    @classmethod
    def provisional(cls, key: OutcomeKey, value: float, source: str, at: datetime) -> Outcome:
        return cls(key, value, OutcomeStatus.PROVISIONAL, source, at)

    @property
    def value(self) -> float:
        return self._value

    @property
    def status(self) -> OutcomeStatus:
        return self._status

    @property
    def source(self) -> str:
        return self._source

    @property
    def observed_at(self) -> datetime:
        return self._observed_at

    @property
    def revision(self) -> int:
        return self._revision

    @property
    def changed(self) -> bool:
        """Whether anything here differs from what was loaded."""
        return self._changed

    def observe(self, value: float, source: str, at: datetime) -> None:
        """A newer provisional reading (the box score moved). An official value isn't moved by a provisional one."""
        if self._status is OutcomeStatus.OFFICIAL:
            return
        if float(value) != self._value:
            self._value, self._source, self._observed_at, self._changed = float(value), source, at, True

    def officialize(self, value: float, source: str, at: datetime) -> None:
        """The play-by-play's value: the first official one, or a correction as the next revision."""
        value = float(value)
        if self._status is OutcomeStatus.OFFICIAL:
            if value == self._value:
                return
            self._revision += 1
        self._value, self._status, self._source, self._observed_at, self._changed = (
            value,
            OutcomeStatus.OFFICIAL,
            source,
            at,
            True,
        )
