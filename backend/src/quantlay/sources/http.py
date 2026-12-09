"""Fetching from a source: one client, its errors named, transient failures asked again a few times."""

from __future__ import annotations

import asyncio
import json
from typing import Any

import httpx

USER_AGENT = "quantlay-backend (read-only; polls no faster than the source's cache)"
RETRY_DELAYS = (1.0, 3.0, 9.0)


class SourceUnavailable(RuntimeError):
    """A source didn't answer, or answered with an error, after its retries."""

    def __init__(self, source: str, detail: str, status: int | None = None) -> None:
        super().__init__(f"{source}: {detail}")
        self.source, self.status = source, status


class Fetcher:
    def __init__(
        self, source: str, client: httpx.AsyncClient | None = None, *, retry_delays: tuple[float, ...] = RETRY_DELAYS
    ) -> None:
        self.source = source
        self._client = client or httpx.AsyncClient(
            timeout=httpx.Timeout(30.0), follow_redirects=True, headers={"User-Agent": USER_AGENT}
        )
        self._retry_delays = retry_delays
        self.last_headers: httpx.Headers | None = None

    async def close(self) -> None:
        await self._client.aclose()

    async def bytes(self, url: str, params: dict[str, Any] | None = None) -> bytes:
        for attempt, delay in enumerate((*self._retry_delays, None)):
            try:
                response = await self._client.get(url, params=params)
            except httpx.TransportError as error:
                if delay is None:
                    raise SourceUnavailable(self.source, type(error).__name__) from None
                await asyncio.sleep(delay)
                continue
            self.last_headers = response.headers
            if response.status_code == 429 or response.status_code >= 500:
                if delay is None:
                    raise SourceUnavailable(self.source, f"HTTP {response.status_code}", response.status_code)
                await asyncio.sleep(delay * (attempt + 1))
                continue
            if response.status_code != 200:
                raise SourceUnavailable(self.source, f"HTTP {response.status_code}", response.status_code)
            return response.content
        raise SourceUnavailable(self.source, "no answer")

    async def json(self, url: str, params: dict[str, Any] | None = None) -> Any:
        return json.loads(await self.bytes(url, params))

    async def text(self, url: str, params: dict[str, Any] | None = None) -> str:
        return (await self.bytes(url, params)).decode("utf-8")
