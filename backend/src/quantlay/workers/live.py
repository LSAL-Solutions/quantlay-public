"""The live worker (domain model §8): follows each game from shortly before kickoff to its final, from ESPN.

Each pass reads a game's plays and summary, builds its state as the engine reads it (quantlay.live.espn_state), and,
when anything a reader sees changed: tells the game what happened (kick off, score, final), writes the state, and
then hands the exact state to the engine (its lane). A state's revision is the plays seen, bumped by one when ESPN
changes the game without a new play, so a revision never names two different states. A state the lane didn't take
is handed over again, the same bytes, in order, before any newer one, and after the final too, until it is taken.

It runs while there is a game to follow; otherwise it waits for the schedule's next kickoff (less its lead), the
moment the schedule names, not a clock it keeps.
"""

from __future__ import annotations

import asyncio
import hashlib
import json
import logging
from dataclasses import dataclass, field
from datetime import timedelta

from ..data.database import Database
from ..ids import GameId
from ..league.aliases import AliasBook, Unresolved
from ..league.games import Game, GameStatus, Score
from ..live.engine_lane import NoLane, StateLane
from ..live.espn_state import BoxLedger, BoxScore, EspnPoll, LiveStateBuilder, LiveStateDocument, SourceRefusal
from ..sources.espn import EspnSource
from ..sources.http import SourceUnavailable
from .base import Clock, until_stopped

LOG = logging.getLogger("quantlay.workers.live")
LEAD = timedelta(minutes=30)  # start following a game this long before its kickoff
GIVE_UP = timedelta(hours=8)  # a game ESPN never finals is left after this long past its kickoff
PACE = 8.0  # seconds between passes while following (ESPN's cache is about this)
IDLE_CAP = 6 * 3600.0  # nothing to follow: look again at the latest after this long
IGNORED_IN_CHANGE = ("observedAt", "receipt", "event", "revision")
POSTPONED, CANCELED = "STATUS_POSTPONED", "STATUS_CANCELED"


@dataclass
class Followed:
    """What the worker remembers of a game it follows."""

    event_id: str
    ledger: BoxLedger = field(default_factory=BoxLedger)
    last: dict | None = None  # the last state written
    seen_types: dict[str, str] = field(default_factory=dict)
    unhanded: list[LiveStateDocument] = field(default_factory=list)  # written, not yet taken by the engine's lane


class LiveWorker:
    name = "live"

    def __init__(
        self,
        db: Database,
        espn: EspnSource,
        lane: StateLane | None = None,
        clock: Clock | None = None,
        *,
        pace: float = PACE,
    ) -> None:
        self._db, self._espn = db, espn
        self._lane = lane or NoLane()
        self._clock = clock or Clock()
        self._pace = pace
        self._builder = LiveStateBuilder()
        self._followed: dict[GameId, Followed] = {}
        self._aliases: AliasBook | None = None

    async def run(self, stop: asyncio.Event) -> None:
        await until_stopped(stop, self.step, self._clock, "following games")

    async def step(self) -> float:
        """One pass over every game to follow; returns the pause before the next."""
        now = self._clock.now()
        async with self._db.transaction() as session:
            self._aliases = await session.league.alias_book()
            following = await session.games.live()
            following += await session.games.between(now - GIVE_UP, now + LEAD, GameStatus.SCHEDULED)
            upcoming = await session.games.between(now + LEAD, now + timedelta(days=8), GameStatus.SCHEDULED)
        if not following and not any(f.unhanded for f in self._followed.values()):
            self._followed.clear()
            if not upcoming:
                return IDLE_CAP
            return min(IDLE_CAP, (upcoming[0].kickoff_at - LEAD - now).total_seconds())
        results = await asyncio.gather(*(self.follow(game) for game in following), return_exceptions=True)
        for game, result in zip(following, results, strict=True):
            if isinstance(result, Exception):
                LOG.warning("%s: %s", game.id, result)
        for gid in set(self._followed) - {g.id for g in following}:
            if not await self._hand_over(gid, self._followed[gid]):  # a final state not yet taken stays followed
                del self._followed[gid]
        return self._pace

    async def follow(self, game: Game) -> LiveStateDocument | None:
        """One pass for one game: the state it wrote and handed over, or None when nothing a reader sees changed."""
        followed = self._followed.get(game.id)
        if followed is None:
            try:
                event = self._aliases.external_of("espn", game.id)
            except Unresolved:
                LOG.warning("%s has no ESPN event id", game.id)
                return None
            followed = self._followed[game.id] = Followed(event)
            async with self._db.transaction() as session:
                last = await session.games.last_state(game.id)
            followed.last = {"revision": last.revision} if last else None
        if await self._hand_over(game.id, followed):
            return None  # the lane still hasn't taken an earlier state: nothing newer goes ahead of it
        try:
            plays = await self._espn.core_plays(followed.event_id)
            summary = await self._espn.summary(followed.event_id)
        except SourceUnavailable as error:
            LOG.info("%s: ESPN unavailable (%s)", game.id, error)
            return None
        poll = EspnPoll(game.id, followed.event_id, plays, summary)
        if not poll.plays and await self._before_kickoff(game, poll):
            return None
        box, _ = BoxScore.of(summary, self._aliases)
        followed.ledger.add(poll, box)
        anchor = poll.plays[-1] if poll.plays else None
        box_before = (
            followed.ledger.before(str(anchor["id"]), str((anchor.get("type") or {}).get("id")))[0]
            if anchor and not poll.final
            else box
        )
        receipt = hashlib.sha256(json.dumps(plays, sort_keys=True, separators=(",", ":")).encode()).hexdigest()
        try:
            document = self._builder.build(
                poll, self._clock.now().isoformat().replace("+00:00", "Z"), receipt, box_before
            )
        except SourceRefusal as refusal:
            LOG.warning("%s: %s", game.id, refusal)
            return None
        if document is None:
            return None
        revised = self._revise(followed, poll, document)
        if revised is None:
            followed.seen_types.update({str(p["id"]): "" for p in poll.plays})
            return None
        await self._write(game, revised)
        followed.seen_types.update({str(p["id"]): "" for p in poll.plays})  # seen once its state is written
        followed.last = revised.state
        followed.unhanded.append(revised)
        await self._hand_over(game.id, followed)
        return revised

    async def _hand_over(self, game: GameId, followed: Followed) -> bool:
        """Hand the lane every written state it hasn't taken, oldest first; True while some remain."""
        while followed.unhanded:
            try:
                await self._lane.observe(followed.unhanded[0])
            except Exception as error:
                LOG.warning(
                    "%s: the engine's lane didn't take revision %s (%s); handing it over again next pass",
                    game,
                    followed.unhanded[0].revision,
                    error,
                )
                return True
            followed.unhanded.pop(0)
        return False

    def _revise(self, followed: Followed, poll: EspnPoll, document: LiveStateDocument) -> LiveStateDocument | None:
        """Name what moved, skip a state nothing changed in, and keep revisions rising."""
        state, last = dict(document.state), followed.last
        fresh = [p for p in poll.plays if str(p["id"]) not in followed.seen_types]
        if not followed.seen_types:  # first look at this game: only its newest row moved anything
            fresh = poll.plays[-1:]
        new_types = {str((p.get("type") or {}).get("id")) for p in fresh}
        if last is not None and "phase" in last:
            same = {k: v for k, v in state.items() if k not in IGNORED_IN_CHANGE} == {
                k: v for k, v in last.items() if k not in IGNORED_IN_CHANGE
            }
            if same:
                return None
        state["event"] = self._builder.what_moved(last if last and "phase" in last else None, state, new_types)
        if last is not None and state["revision"] <= last["revision"]:
            state["revision"] = last["revision"] + 1
        return LiveStateDocument(state)

    async def _write(self, game: Game, document: LiveStateDocument) -> None:
        """The game told what happened, and its new state, together."""
        observed = self._clock.now()
        state = document.game_state(game.id, observed)
        async with self._db.transaction() as session:
            fresh = await session.games.get(game.id)
            if fresh.status is GameStatus.SCHEDULED:
                fresh.kick_off(observed, Score(0, 0))
            if fresh.status is GameStatus.IN_PROGRESS:
                if document.state["phase"] == "final":
                    fresh.finish(state.score, observed)
                else:
                    fresh.record_score(state.score)
            await session.games.save(fresh)
            last = await session.games.last_state(game.id)
            if state.after(last):
                await session.games.add_state(state)

    async def _before_kickoff(self, game: Game, poll: EspnPoll) -> bool:
        """No play yet: a postponement or cancellation is recorded; otherwise nothing to do before the kick."""
        if poll.status in (POSTPONED, CANCELED):
            async with self._db.transaction() as session:
                fresh = await session.games.get(game.id)
                if fresh.status is GameStatus.SCHEDULED:
                    (fresh.postpone if poll.status == POSTPONED else fresh.cancel)(self._clock.now())
                    await session.games.save(fresh)
        return not poll.final
