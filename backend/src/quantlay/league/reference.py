"""The league's reference entities (docs/backend/domain-model.md §1, §2): teams, venues, players, weeks and who is on
a team in a week. They change rarely and carry no state machine, so they are plain value objects; the reference
worker writes them as nflverse publishes them."""

from __future__ import annotations

import re
from dataclasses import dataclass
from datetime import datetime

from ..ids import PlayerId, TeamCode

_SLUG = re.compile(r"[a-z0-9]+(-[a-z0-9]+)*")


def slug(name: str) -> str:
    """A venue's id from its name: Mercedes-Benz Stadium → mercedes-benz-stadium."""
    text = re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")
    if not _SLUG.fullmatch(text):
        raise ValueError(f"no slug in {name!r}")
    return text


@dataclass(frozen=True, slots=True)
class Team:
    code: TeamCode
    name: str
    nickname: str
    conference: str
    division: str

    def __post_init__(self) -> None:
        if self.conference not in ("AFC", "NFC") or self.division not in ("North", "South", "East", "West"):
            raise ValueError(f"{self.code}: not an NFL conference and division")


@dataclass(frozen=True, slots=True)
class Venue:
    id: str
    name: str
    city: str
    roof: str
    surface: str | None
    latitude: float
    longitude: float
    timezone: str

    def __post_init__(self) -> None:
        if not _SLUG.fullmatch(self.id):
            raise ValueError(f"not a venue id: {self.id!r}")
        if self.roof not in ("outdoors", "dome", "open", "closed"):
            raise ValueError(f"{self.id}: unknown roof {self.roof!r}")

    @property
    def under_cover(self) -> bool:
        """Weather doesn't reach the field."""
        return self.roof in ("dome", "closed")


@dataclass(frozen=True, slots=True)
class Player:
    id: PlayerId
    name: str
    position: str | None


@dataclass(frozen=True, slots=True)
class Week:
    season: int
    week: int
    starts_at: datetime
    ends_at: datetime

    def __post_init__(self) -> None:
        if not self.starts_at < self.ends_at:
            raise ValueError(f"week {self.season}/{self.week} ends before it starts")

    @property
    def season_type(self) -> str:
        return "POST" if self.week > 18 else "REG"

    def holds(self, moment: datetime) -> bool:
        return self.starts_at <= moment < self.ends_at


@dataclass(frozen=True, slots=True)
class RosterEntry:
    """A player on a team for a week, as nflverse's weekly rosters have it."""

    season: int
    week: int
    team: TeamCode
    player: PlayerId
    status: str
    position: str | None
