"""Weather and news in Postgres (backend/db 0006)."""

from __future__ import annotations

from psycopg import AsyncConnection

from ..ids import GameId, TeamCode
from ..league.context import NewsItem, WeatherHour, WeatherReading


class PostgresContext:
    def __init__(self, conn: AsyncConnection) -> None:
        self._conn = conn

    async def latest_weather(self, game: GameId) -> WeatherReading | None:
        row = await (
            await self._conn.execute(
                "SELECT reading_id, issued_at, source, low_f, high_f, day_code, sunrise_at, sunset_at "
                "FROM league.weather_readings WHERE game_id = %s ORDER BY issued_at DESC LIMIT 1",
                [str(game)],
            )
        ).fetchone()
        if row is None:
            return None
        rid, issued, source, low, high, code, sunrise, sunset = row
        hours = tuple(
            WeatherHour(*h)
            for h in await (
                await self._conn.execute(
                    "SELECT hour_at, temperature_f, weather_code, wind_mph, gust_mph, wind_direction_deg, is_day, "
                    "precipitation_mm, cloud_cover_pct, humidity_pct FROM league.weather_hours WHERE reading_id = %s "
                    "ORDER BY hour_at",
                    [rid],
                )
            ).fetchall()
        )
        return WeatherReading(game, issued, low, high, code, sunrise, sunset, hours, rid, source)

    async def add_weather(self, reading: WeatherReading) -> None:
        r = reading
        await self._conn.execute(
            "INSERT INTO league.weather_readings (reading_id, game_id, issued_at, source, low_f, high_f, day_code, "
            "sunrise_at, sunset_at) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s)",
            [r.id, str(r.game), r.issued_at, r.source, r.low_f, r.high_f, r.day_code, r.sunrise_at, r.sunset_at],
        )
        async with self._conn.cursor() as cur:
            await cur.executemany(
                "INSERT INTO league.weather_hours (reading_id, hour_at, temperature_f, weather_code, wind_mph, "
                "gust_mph, "
                "wind_direction_deg, is_day, precipitation_mm, cloud_cover_pct, humidity_pct) "
                "VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)",
                [
                    (
                        r.id,
                        h.at,
                        h.temperature_f,
                        h.weather_code,
                        h.wind_mph,
                        h.gust_mph,
                        h.wind_direction_deg,
                        h.is_day,
                        h.precipitation_mm,
                        h.cloud_cover_pct,
                        h.humidity_pct,
                    )
                    for h in r.hours
                ],
            )

    async def news(self, ids: list[str]) -> dict[str, NewsItem]:
        rows = await (
            await self._conn.execute(
                "SELECT n.news_id, n.title, n.summary, n.publisher, n.url, n.published_at, n.revision, n.kind, "
                "n.association, n.game_id, coalesce(array_agg(t.team_id) FILTER (WHERE t.team_id IS NOT NULL), '{}'), "
                "n.development_id, n.event_at, n.retracted, n.corrected FROM league.news_items n "
                "LEFT JOIN league.news_item_teams t USING (news_id) WHERE n.news_id = ANY(%s) GROUP BY n.news_id",
                [ids],
            )
        ).fetchall()
        return {
            r[0]: NewsItem(
                r[0],
                r[1],
                r[2],
                r[3],
                r[4],
                r[5],
                r[6],
                r[7],
                r[8],
                GameId(r[9]) if r[9] else None,
                frozenset(TeamCode(t) for t in r[10]),
                r[11],
                r[12],
                r[13],
                r[14],
            )
            for r in rows
        }

    async def save_news(self, item: NewsItem, *, new: bool) -> None:
        values = [
            item.title,
            item.summary,
            item.publisher,
            item.url,
            item.published_at,
            item.revision,
            item.kind,
            item.association,
            str(item.game) if item.game else None,
            item.development_id,
            item.event_at,
            item.retracted,
            item.corrected,
        ]
        if new:
            await self._conn.execute(
                "INSERT INTO league.news_items (title, summary, publisher, url, published_at, revision, kind, "
                "association, game_id, development_id, event_at, retracted, corrected, news_id) "
                "VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)",
                [*values, item.id],
            )
        else:
            await self._conn.execute(
                "UPDATE league.news_items SET title = %s, summary = %s, publisher = %s, url = %s, published_at = %s, "
                "revision = %s, kind = %s, association = %s, game_id = %s, development_id = %s, event_at = %s, "
                "retracted = %s, corrected = %s WHERE news_id = %s",
                [*values, item.id],
            )
            await self._conn.execute("DELETE FROM league.news_item_teams WHERE news_id = %s", [item.id])
        async with self._conn.cursor() as cur:
            await cur.executemany(
                "INSERT INTO league.news_item_teams (news_id, team_id) VALUES (%s, %s)",
                [(item.id, str(t)) for t in sorted(item.teams)],
            )
