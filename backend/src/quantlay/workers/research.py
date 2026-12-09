"""The research dispatcher: hands each queued report request to the agent server (POST /events, kind game.ready),
where a subscription starts the research team on the quantlay-game-report workflow. A request is marked sent only
once the agent server accepted it (202); its id makes a repeat the same event.

It wakes on the outbox's notice (a request was queued) and, for a retry, at the moment the outbox names; never on a
clock of its own.
"""

from __future__ import annotations

import asyncio
import logging

import httpx

from ..data.database import Database
from .base import Clock, Events

LOG = logging.getLogger("quantlay.workers.research")


class ResearchDispatcher:
    name = "research"

    def __init__(
        self,
        db: Database,
        agent_url: str,
        research_key: str,
        where: dict[str, str],
        http: httpx.AsyncClient | None = None,
        clock: Clock | None = None,
    ) -> None:
        self._db, self._url, self._key, self._where = db, agent_url.rstrip("/"), research_key, where
        self._http = http or httpx.AsyncClient(timeout=15.0)
        self._clock = clock or Clock()

    async def run(self, stop: asyncio.Event) -> None:
        requests = Events(self._db, "research_requests", what="report requests", clock=self._clock)
        await requests.follow(stop, self.drain, due=self._next_wake)

    async def _next_wake(self):
        async with self._db.transaction() as session:
            return (await (await session.conn.execute("SELECT reports.next_research_wake()")).fetchone())[0]

    async def drain(self) -> int:
        sent = 0
        while True:
            async with self._db.transaction() as session:
                claimed = (await (await session.conn.execute("SELECT reports.next_research_request()")).fetchone())[0]
            if claimed is None:
                return sent
            ok, error = await self.send(claimed["event"], claimed.get("expires"))
            async with self._db.transaction() as session:
                if ok:
                    await session.conn.execute("SELECT reports.research_request_sent(%s)", [claimed["id"]])
                    sent += 1
                else:
                    LOG.warning("ready event %s not taken: %s", claimed["id"], error)
                    await session.conn.execute("SELECT reports.research_request_failed(%s, %s)", [claimed["id"], error])

    async def send(self, event: dict, expires: str | None = None) -> tuple[bool, str | None]:
        """POST the event; `expires` (reports.research_expires: kickoff for pregame, the game's end for a live
        checkpoint) tells the agent server when a run still queued for it stops being worth starting."""
        body = {"kind": "game.ready", "id": event["id"], "data": {**event, **self._where}}
        if expires:
            body["expires"] = expires
        try:
            response = await self._http.post(
                f"{self._url}/events", headers={"Authorization": f"Bearer {self._key}"}, json=body
            )
        except httpx.HTTPError as error:
            return False, type(error).__name__
        if response.status_code != 202:
            return False, f"HTTP {response.status_code} {response.text[:200]}"
        return True, None
