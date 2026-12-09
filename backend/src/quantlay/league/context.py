"""Around a game (docs/backend/domain-model.md §1 WeatherReading, NewsItem): the weather at its venue, and the news.
Both are values a worker writes as the source gives them; a news item is revised in place, its revision only rising."""

from __future__ import annotations

from dataclasses import dataclass, field, replace
from datetime import datetime
from uuid import UUID

from ..ids import GameId, TeamCode, new_id

NEWS_KINDS = ("report", "availability", "conditions", "market", "forecast", "status")


@dataclass(frozen=True, slots=True)
class WeatherHour:
    at: datetime
    temperature_f: float
    weather_code: int
    wind_mph: float
    gust_mph: float | None
    wind_direction_deg: int | None
    is_day: bool
    precipitation_mm: float
    cloud_cover_pct: int | None
    humidity_pct: int | None


@dataclass(frozen=True, slots=True)
class WeatherReading:
    """One answer from the forecast service for a game's venue: the day, and the hours around kickoff."""

    game: GameId
    issued_at: datetime
    low_f: float
    high_f: float
    day_code: int
    sunrise_at: datetime | None
    sunset_at: datetime | None
    hours: tuple[WeatherHour, ...]
    id: UUID = field(default_factory=new_id)
    source: str = "open_meteo"

    def __post_init__(self) -> None:
        if self.low_f > self.high_f:
            raise ValueError("the day's low is above its high")
        if not self.hours:
            raise ValueError("a reading has its hours")

    def same_weather(self, other: WeatherReading | None) -> bool:
        """Nothing the page shows changed: no new reading is worth writing."""
        if other is None:
            return False
        return (self.low_f, self.high_f, self.day_code, self.hours) == (
            other.low_f,
            other.high_f,
            other.day_code,
            other.hours,
        )


@dataclass(frozen=True, slots=True)
class NewsItem:
    id: str  # espn-41234567
    title: str
    summary: str
    publisher: str
    url: str
    published_at: datetime
    revision: int = 1
    kind: str = "report"
    association: str = "unresolved"
    game: GameId | None = None
    teams: frozenset[TeamCode] = frozenset()
    development_id: str | None = None
    event_at: datetime | None = None
    retracted: bool = False
    corrected: bool = False

    def __post_init__(self) -> None:
        if self.kind not in NEWS_KINDS:
            raise ValueError(f"unknown news kind {self.kind!r}")
        if self.association not in ("exact", "league", "unresolved"):
            raise ValueError(f"unknown association {self.association!r}")
        if self.association == "exact" and self.game is None:
            raise ValueError("an item about exactly one game names it")
        if not self.url.startswith("https://"):
            raise ValueError("a news link is https")

    def revised(self, previous: NewsItem | None) -> NewsItem | None:
        """This item as the next revision of `previous`, or None when nothing a reader sees changed."""
        if previous is None:
            return self
        seen = ("title", "summary", "url", "kind", "association", "game", "teams", "retracted", "corrected")
        if all(getattr(self, name) == getattr(previous, name) for name in seen):
            return None
        return replace(self, revision=previous.revision + 1)
