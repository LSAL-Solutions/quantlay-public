"""The context worker (domain model §8): the weather at each upcoming game's venue (Open-Meteo), and the news (ESPN).

Weather is read for the games of the next week until four hours after kickoff, and written only when something the
page shows changed (a dome's weather is read too: the page shows the city's sky). News is the league's newest items;
an item a source revised becomes its next revision. Both follow the sources' own freshness: each look starts when
the last ends, after the source's pace.
"""

from __future__ import annotations

import asyncio
import logging
from datetime import UTC, datetime, timedelta

from ..data.database import Database
from ..ids import TeamCode
from ..league.context import NewsItem
from ..league.games import GameStatus
from ..sources.espn import EspnSource
from ..sources.http import SourceUnavailable
from ..sources.open_meteo import WeatherSource
from .base import Clock, until_stopped

LOG = logging.getLogger("quantlay.workers.context")
WEATHER_AHEAD = timedelta(days=7)
WEATHER_AFTER = timedelta(hours=4)
WEATHER_PACE = 30 * 60.0
NEWS_PACE = 5 * 60.0


class ContextWorker:
    name = "context"

    def __init__(self, db: Database, weather: WeatherSource, espn: EspnSource, clock: Clock | None = None) -> None:
        self._db, self._weather, self._espn = db, weather, espn
        self._clock = clock or Clock()

    async def run(self, stop: asyncio.Event) -> None:
        await asyncio.gather(
            until_stopped(stop, self.weather, self._clock, "weather"),
            until_stopped(stop, self.news, self._clock, "news"),
        )

    async def weather(self) -> float:
        now = self._clock.now()
        async with self._db.transaction() as session:
            games = await session.games.between(
                now - WEATHER_AFTER, now + WEATHER_AHEAD, GameStatus.SCHEDULED, GameStatus.IN_PROGRESS
            )
            venues = await session.league.venues()
        written = 0
        for game in games:
            try:
                reading = await self._weather.reading(game.id, venues[game.venue], game.kickoff_at)
            except (SourceUnavailable, KeyError, ValueError) as error:
                LOG.info("%s weather: %s", game.id, error)
                continue
            async with self._db.transaction() as session:
                if not reading.same_weather(await session.context.latest_weather(game.id)):
                    await session.context.add_weather(reading)
                    written += 1
        LOG.info("weather: %s games, %s new readings", len(games), written)
        return WEATHER_PACE

    async def news(self) -> float:
        payload = await self._espn.news(50)
        items = [i for i in (news_item(a) for a in payload.get("articles") or []) if i is not None]
        if not items:
            return NEWS_PACE
        async with self._db.transaction() as session:
            known = await session.context.news([i.id for i in items])
            for item in items:
                revised = item.revised(known.get(item.id))
                if revised is not None:
                    await session.context.save_news(revised, new=item.id not in known)
        return NEWS_PACE


def news_item(article: dict) -> NewsItem | None:
    """One ESPN article as a league news item; one without an id, link or time is skipped."""
    try:
        links = article.get("links") or {}
        url = ((links.get("web") or {}).get("href") or "").strip()
        published = datetime.fromisoformat(str(article["published"]).replace("Z", "+00:00")).astimezone(UTC)
        teams = frozenset(TeamCode({"LAR": "LA", "WSH": "WAS"}.get(c, c)) for c in _team_codes(article))
        return NewsItem(
            id=f"espn-{article['id']}",
            title=article["headline"].strip(),
            summary=(article.get("description") or "").strip(),
            publisher="ESPN",
            url=url,
            published_at=published,
            association="league" if not teams else "unresolved",
            teams=teams,
        )
    except (KeyError, ValueError, TypeError, AttributeError):
        return None


def _team_codes(article: dict) -> list[str]:
    codes = []
    for category in article.get("categories") or []:
        team = category.get("team") or {}
        abbreviation = team.get("abbreviation")
        if category.get("type") == "team" and abbreviation:
            codes.append(abbreviation)
    return [c for c in codes if c.isalpha() and 2 <= len(c) <= 3]
