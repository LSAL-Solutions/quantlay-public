"""The odds poller: the one reader of The Odds API, for lab and prod (sources/odds_feed.py; owner 2026-10-14: one key,
one poll for both).

Every tick it reads what the old odds refresh read when it read it (markets/odds_schedule.py): an event in full when it
has no read yet and at 24 hours and 75 minutes before kickoff, the slate's game lines hourly (every quarter hour near
kickoff), and an event without player props asked every six hours whether the books posted them. A full read lists the
event's markets first and asks only for the listed ones the backend reads, as the old puller did (the provider refuses
a call naming a market it does not list, HTTP 422). Full reads stop at the full floor, the game lines and listings at
the lines floor; the events list costs nothing and brings the credits left. Each read goes to the feed as the provider
answered it; one event the provider refuses is logged and the tick goes on.
"""

from __future__ import annotations

import asyncio
import logging
from datetime import datetime, timedelta

from ..markets.odds_schedule import OddsPlan, OddsPlanner, OddsSchedule, ReadClock
from ..sources.odds import OddsSource, player_props, readable
from ..sources.odds_feed import FULL, LINES, OddsFeedSink, OddsRead
from .base import Clock, until_stopped

LOG = logging.getLogger("quantlay.workers.odds_poller")
AHEAD = timedelta(days=7)  # events this close get their books read
GAME_LINES_COST = 3  # the slate's moneyline, spread and total, one call


def kickoff(event: dict) -> datetime:
    return datetime.fromisoformat(event["commence_time"].replace("Z", "+00:00"))


class OddsPoller:
    name = "odds-poller"

    def __init__(
        self,
        odds: OddsSource,
        feed: OddsFeedSink,
        clock: Clock | None = None,
        *,
        credit_floor: int = 0,
        lines_floor: int | None = None,
        schedule: OddsSchedule | None = None,
    ) -> None:
        self._odds, self._feed = odds, feed
        self._clock = clock or Clock()
        self._full_floor = credit_floor
        self._lines_floor = credit_floor if lines_floor is None else lines_floor
        self._planner = OddsPlanner(schedule or OddsSchedule())

    async def run(self, stop: asyncio.Event) -> None:
        await until_stopped(stop, self.step, self._clock, "reading the books")

    async def fresh_since(self, since: datetime) -> bool:
        """Whether every event still to be read was read in full at or after [since]: what a pipeline run checks before
        it reads again, so the second env's run after the same new data costs no credits."""
        now = self._clock.now()
        events = {e["id"]: e for e in await self._odds.events() if now < kickoff(e) <= now + AHEAD}
        ahead = self._planner.open_events(now, {e: kickoff(v) for e, v in events.items()})
        clocks = await self._feed.clocks(ahead)
        return all(e in clocks and clocks[e].full_at is not None and clocks[e].full_at >= since for e in ahead)

    async def due(self) -> OddsPlan:
        """What the schedule would read now (nothing is read): the checkpoints, the game lines, the probes."""
        now = self._clock.now()
        events = {e["id"]: e for e in await self._odds.events() if now < kickoff(e) <= now + AHEAD}
        clocks = await self._feed.clocks(list(events))
        return self._planner.plan(now, {e: kickoff(v) for e, v in events.items()}, clocks)

    async def step(self, *, full: bool = False) -> float:
        """One tick: the reads the schedule says are due, each inside its floor. With [full], every event ahead is
        read in full (and the slate's game lines), whatever its clock says: what a pipeline run does after new league
        data, instead of waiting for a checkpoint."""
        now = self._clock.now()
        tick = self._planner.schedule.tick.total_seconds()
        events = {e["id"]: e for e in await self._odds.events() if now < kickoff(e) <= now + AHEAD}
        clocks = await self._feed.clocks(list(events))
        kickoffs = {e: kickoff(v) for e, v in events.items()}
        plan = self._planner.plan(now, kickoffs, clocks)
        if full:
            ahead = tuple(self._planner.open_events(now, kickoffs))
            plan = OddsPlan(full=ahead, lines=ahead)
        if plan.empty:
            return tick
        clock = {e: clocks.get(e) or ReadClock(e) for e in events}
        listings: dict[str, set[str]] = {}
        full = list(plan.full)
        for e in plan.probe:
            if not self._affords(1, self._lines_floor, f"{e}'s listing"):
                break
            if await self._each(e, self._probe(clock[e], listings, now)) and player_props(listings[e]):
                full.append(e)  # the books posted its player props
        listed = {e: len(readable(k)) for e, k in listings.items()}
        cost = self._planner.cost(full, clocks, listed)
        if full and self._affords(cost, self._full_floor, f"{len(full)} full reads"):
            for e in full:
                await self._each(e, self._full(events[e], clock[e], listings.get(e), now))
        else:
            full = []
        lines = [e for e in plan.lines if e not in full]
        if lines and self._affords(GAME_LINES_COST, self._lines_floor, "the game lines"):
            slate = {v["id"]: v for v in await self._odds.game_lines()}
            for e in lines:
                if e in slate:
                    await self._each(e, self._lines(slate[e], clock[e], now))
        LOG.info(
            "odds: %s full, %s game lines, %s listings (credits left %s)",
            len(full),
            len(lines),
            len(listings),
            self._odds.credits_left,
        )
        return tick

    def _affords(self, cost: int, floor: int, what: str) -> bool:
        left = self._odds.credits_left
        if left is not None and left - cost < floor:
            LOG.warning(
                "odds: %s (about %s credits) would take %s under the floor %s; not reading", what, cost, left, floor
            )
            return False
        return True

    async def _each(self, event: str, read) -> bool:
        """One event's read; one the provider or the feed refuses is logged and the tick goes on."""
        try:
            await read
            return True
        except Exception:
            LOG.exception("odds: %s not read this tick", event)
            return False

    async def _probe(self, clock: ReadClock, listings: dict, now: datetime) -> None:
        listings[clock.event] = await self._odds.event_markets(clock.event)
        clock.probed_at = now
        await self._feed.save(clock)

    async def _full(self, event: dict, clock: ReadClock, listing: set[str] | None, now: datetime) -> None:
        """Every market the books list for the event that the backend reads."""
        listing = listing if listing is not None else await self._odds.event_markets(event["id"])
        keys = readable(listing)
        books = await self._odds.event_odds(event["id"], keys) if keys else []
        await self._feed.publish(OddsRead(FULL, event, now, books))
        clock.full_at = clock.lines_at = now
        clock.probed_at = now  # its listing is the one a probe would read (the old refresh asked again ten minutes on)
        clock.listed, clock.player_props = len(keys), player_props(listing)
        await self._feed.save(clock)

    async def _lines(self, event: dict, clock: ReadClock, now: datetime) -> None:
        await self._feed.publish(OddsRead(LINES, event, now, event.get("bookmakers") or []))
        clock.lines_at = now
        await self._feed.save(clock)
