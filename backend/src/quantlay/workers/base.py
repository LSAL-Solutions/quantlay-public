"""What every worker shares: how it wakes (no timers: the database's notices, or the next moment the schedule names),
how it follows something live (each pass starts when the last ends, paced by the source), and how it stops."""

from __future__ import annotations

import asyncio
import contextlib
import logging
from collections.abc import AsyncIterator, Awaitable, Callable
from datetime import UTC, datetime
from typing import Protocol

import psycopg

from ..data.database import Database, Notice

LOG = logging.getLogger("quantlay.workers")
FIRST_PAUSE, LONGEST_PAUSE = 1.0, 60.0


class Worker(Protocol):
    name: str

    async def run(self, stop: asyncio.Event) -> None: ...


class Clock:
    """Now, and waiting: injected, so tests run without real time."""

    def now(self) -> datetime:
        return datetime.now(UTC)

    async def wait(self, seconds: float, stop: asyncio.Event) -> bool:
        """Wait up to `seconds`; True when stopped meanwhile."""
        try:
            await asyncio.wait_for(stop.wait(), timeout=max(0.0, seconds))
            return True
        except TimeoutError:
            return False


def connection_lost(error: BaseException) -> bool:
    """The database went away (a restart, a failover, the network): only reconnecting helps."""
    return isinstance(error, psycopg.OperationalError | psycopg.InterfaceError | OSError)


class Events:
    """How a worker follows the database's events (pg_notify; backend/README.md: workers).

    It listens first, then catches up on whatever it may have missed while it wasn't listening (at start and after
    every reconnect, so a deploy, a crash or a dropped connection loses no event), then handles each notice as it
    commits, and catches up again at the moment `due` names (a retry the database scheduled). A failed handler is
    logged and the worker catches up after a pause, so the event isn't lost and the next one is still handled; a lost
    connection reconnects after a pause that grows to a minute."""

    def __init__(self, db: Database, *channels: str, what: str, clock: Clock | None = None) -> None:
        self._db, self._channels, self._what = db, channels, what
        self._clock = clock or Clock()

    async def follow(
        self,
        stop: asyncio.Event,
        catch_up: Callable[[], Awaitable[object]],
        handle: Callable[[Notice], Awaitable[object]] | None = None,
        due: Callable[[], Awaitable[datetime | None]] | None = None,
    ) -> None:
        pause = FIRST_PAUSE
        while not stop.is_set():
            try:
                async with self._db.listening(*self._channels) as incoming:
                    await catch_up()
                    pause = FIRST_PAUSE
                    async for notice in self._arrivals(incoming, stop, due):
                        try:
                            await (catch_up() if notice is None or handle is None else handle(notice))
                            pause = FIRST_PAUSE
                        except Exception as error:
                            if connection_lost(error):
                                raise
                            failed = notice or "catching up"
                            LOG.exception("%s: %s failed; catching up in %.0fs", self._what, failed, pause)
                            if await self._clock.wait(pause, stop):
                                return
                            pause = min(pause * 2, LONGEST_PAUSE)
                            await catch_up()
                return
            except Exception as error:
                if connection_lost(error):
                    lost = type(error).__name__
                    LOG.warning("%s: connection lost (%s); listening again in %.0fs", self._what, lost, pause)
                else:
                    LOG.exception("%s: catching up failed; listening again in %.0fs", self._what, pause)
                if await self._clock.wait(pause, stop):
                    return
                pause = min(pause * 2, LONGEST_PAUSE)

    async def _arrivals(
        self,
        incoming: AsyncIterator[Notice],
        stop: asyncio.Event,
        due: Callable[[], Awaitable[datetime | None]] | None,
    ) -> AsyncIterator[Notice | None]:
        """Each notice as it arrives; None when the moment `due` names comes first. Ends when stopped."""
        stopping = asyncio.ensure_future(stop.wait())
        arriving: asyncio.Future | None = None
        try:
            while True:
                at = await due() if due else None
                timeout = None if at is None else max(0.0, (at - self._clock.now()).total_seconds())
                if arriving is None:
                    arriving = asyncio.ensure_future(anext(incoming))
                done, _ = await asyncio.wait({arriving, stopping}, timeout=timeout, return_when=asyncio.FIRST_COMPLETED)
                if stopping in done:
                    return
                if arriving in done:
                    try:
                        notice = arriving.result()
                    except StopAsyncIteration:
                        raise ConnectionError("the database stopped sending notices") from None
                    arriving = None
                    yield notice
                else:
                    yield None
        finally:
            for future in (stopping, arriving):
                if future is not None:
                    future.cancel()
                    with contextlib.suppress(asyncio.CancelledError, Exception):
                        await future


async def until_stopped(
    stop: asyncio.Event, step: Callable[[], Awaitable[float | None]], clock: Clock, what: str
) -> None:
    """Run `step` again as soon as it ends, after the pause it asks for; a failed step is logged and tried again
    after its pause, never fatal."""
    pause: float | None = 0
    while not stop.is_set():
        try:
            pause = await step()
        except Exception:
            LOG.exception("%s failed; trying again", what)
            pause = 30
        if pause is None or await clock.wait(pause, stop):
            return
