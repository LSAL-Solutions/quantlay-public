"""Open-Meteo (an adapter): the weather at a venue on game day, as the app reads it (lib/features/venue/open_meteo.dart:
°F, mph, the hours around kickoff, the day's low, high, light and code)."""

from __future__ import annotations

from datetime import UTC, datetime, timedelta
from typing import Protocol

from ..ids import GameId
from ..league.context import WeatherHour, WeatherReading
from ..league.reference import Venue
from .http import Fetcher

FORECAST = "https://api.open-meteo.com/v1/forecast"
HOURLY = (
    "temperature_2m,weather_code,wind_speed_10m,wind_gusts_10m,wind_direction_10m,is_day,precipitation,"
    "cloud_cover,relative_humidity_2m"
)
DAILY = "temperature_2m_max,temperature_2m_min,weather_code,sunrise,sunset"
WINDOW = (timedelta(hours=-2), timedelta(hours=6))  # the hours the page draws: warm-up to well past the final


class WeatherSource(Protocol):
    async def reading(self, game: GameId, venue: Venue, kickoff_at: datetime) -> WeatherReading: ...


class OpenMeteo:
    def __init__(self, fetcher: Fetcher | None = None) -> None:
        self._fetch = fetcher or Fetcher("open-meteo")

    async def close(self) -> None:
        await self._fetch.close()

    async def reading(self, game: GameId, venue: Venue, kickoff_at: datetime) -> WeatherReading:
        day = kickoff_at.astimezone(UTC).date()
        payload = await self._fetch.json(
            FORECAST,
            {
                "latitude": venue.latitude,
                "longitude": venue.longitude,
                "hourly": HOURLY,
                "daily": DAILY,
                "temperature_unit": "fahrenheit",
                "wind_speed_unit": "mph",
                "timezone": "auto",
                "timeformat": "unixtime",
                "start_date": (day - timedelta(days=1)).isoformat(),
                "end_date": (day + timedelta(days=1)).isoformat(),
            },
        )
        return reading_of(game, payload, kickoff_at, datetime.now(UTC))


def reading_of(game: GameId, payload: dict, kickoff_at: datetime, issued_at: datetime) -> WeatherReading:
    hourly, daily = payload["hourly"], payload["daily"]
    start, end = kickoff_at + WINDOW[0], kickoff_at + WINDOW[1]
    hours = []
    for i, stamp in enumerate(hourly["time"]):
        at = datetime.fromtimestamp(stamp, UTC)
        if not start <= at <= end:
            continue
        row = {key: values[i] for key, values in hourly.items() if isinstance(values, list)}
        value = row.get
        if value("temperature_2m") is None or value("weather_code") is None or value("wind_speed_10m") is None:
            continue
        hours.append(
            WeatherHour(
                at,
                float(value("temperature_2m")),
                int(value("weather_code")),
                float(value("wind_speed_10m")),
                _float(value("wind_gusts_10m")),
                _int(value("wind_direction_10m")),
                bool(value("is_day")),
                float(value("precipitation") or 0.0),
                _int(value("cloud_cover")),
                _int(value("relative_humidity_2m")),
            )
        )
    local_day = [
        i
        for i, stamp in enumerate(daily["time"])
        if datetime.fromtimestamp(stamp, UTC) <= kickoff_at < datetime.fromtimestamp(stamp, UTC) + timedelta(days=1)
    ]
    d = local_day[0] if local_day else len(daily["time"]) // 2
    sunrise, sunset = daily.get("sunrise", [None] * (d + 1))[d], daily.get("sunset", [None] * (d + 1))[d]
    return WeatherReading(
        game,
        issued_at,
        float(daily["temperature_2m_min"][d]),
        float(daily["temperature_2m_max"][d]),
        int(daily["weather_code"][d]),
        datetime.fromtimestamp(sunrise, UTC) if sunrise else None,
        datetime.fromtimestamp(sunset, UTC) if sunset else None,
        tuple(hours),
    )


def _float(v) -> float | None:
    return None if v is None else float(v)


def _int(v) -> int | None:
    return None if v is None else int(round(v))
