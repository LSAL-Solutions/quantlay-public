"""Identities (docs/backend/domain-model.md §7): the natural keys the league already uses everywhere, as value objects,
and UUID v7 for what the system creates."""

from __future__ import annotations

import re
import secrets
import time
from dataclasses import dataclass
from uuid import UUID

_TEAM = re.compile(r"[A-Z]{2,3}")
_PLAYER = re.compile(r"00-\d{7}")
_GAME = re.compile(r"(\d{4})_(\d{2})_([A-Z]{2,3})_([A-Z]{2,3})")


def new_id() -> UUID:
    """A UUID v7: time-ordered, so rows a worker writes sort by when it wrote them."""
    raw = bytearray((time.time_ns() // 1_000_000).to_bytes(6, "big") + secrets.token_bytes(10))
    raw[6] = (raw[6] & 0x0F) | 0x70
    raw[8] = (raw[8] & 0x3F) | 0x80
    return UUID(bytes=bytes(raw))


@dataclass(frozen=True, slots=True, order=True)
class TeamCode:
    """An nflverse team code: LA is the Rams. Every other spelling is an alias (quantlay.league.aliases)."""

    value: str

    def __post_init__(self) -> None:
        if not _TEAM.fullmatch(self.value):
            raise ValueError(f"not a team code: {self.value!r}")

    def __str__(self) -> str:
        return self.value


@dataclass(frozen=True, slots=True, order=True)
class PlayerId:
    """A GSIS id, 00-0039917."""

    value: str

    def __post_init__(self) -> None:
        if not _PLAYER.fullmatch(self.value):
            raise ValueError(f"not a GSIS id: {self.value!r}")

    def __str__(self) -> str:
        return self.value


@dataclass(frozen=True, slots=True, order=True)
class GameId:
    """2026_05_BAL_ATL: the season, the week, the away team, the home team."""

    value: str

    def __post_init__(self) -> None:
        match = _GAME.fullmatch(self.value)
        if not match or match.group(3) == match.group(4):
            raise ValueError(f"not a game id: {self.value!r}")

    @classmethod
    def of(cls, season: int, week: int, away: TeamCode, home: TeamCode) -> GameId:
        return cls(f"{season}_{week:02d}_{away}_{home}")

    @property
    def season(self) -> int:
        return int(self.value[:4])

    @property
    def week(self) -> int:
        return int(self.value[5:7])

    @property
    def away(self) -> TeamCode:
        return TeamCode(self.value.split("_")[2])

    @property
    def home(self) -> TeamCode:
        return TeamCode(self.value.split("_")[3])

    @property
    def week_key(self) -> str:
        """The week as Realtime's topic names it: 2026_05."""
        return self.value[:7]

    def __str__(self) -> str:
        return self.value
