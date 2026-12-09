"""The forecast worker: the one publisher of forecasts (domain model §8).

It wakes on the database's notices, never on a clock:
  engine_completions   an engine handed over a completed forecast: make it a forecast (its nodes, distributions,
                       a summary per horizon, a readout at every line a pick can name) and, when its engine is the
                       active one for its kind, publish it, one completion to a transaction; another engine's forecast
                       is kept, computed, to compare and to swap to (forecasting.activate_engine); a forecast refused
                       (its own contract, or the database: stale, too late) is recorded with why
  readout_lines        a line appeared (a book quoted it, a ticket named it): the game's current forecasts read it out

At start and after any reconnect it catches up: every completion still pending. A completion that fails for another
reason (a lock, a timeout) is tried again, after a pause; after a few tries it is set aside with its bytes kept, so
one bad completion never holds the rest up.
"""

from __future__ import annotations

import asyncio
import hashlib
import json
import logging
from datetime import datetime
from uuid import UUID

import psycopg

from ..data.database import Database, Session
from ..forecasts.forecast import Forecast, ForecastRefusal
from ..forecasts.insights import EngineInsights, InsightRefusal
from ..forecasts.research import checkpoint_of, research_input
from ..ids import GameId
from ..league.reference import Player
from ..league.targets import Horizon, TargetRegistry, UnknownTarget
from .base import Clock, Events

LOG = logging.getLogger("quantlay.workers.forecast")
TRIES = 8  # a completion failing this often for reasons not its own is set aside
REFUSALS = ("22", "23")  # SQLSTATE classes: the data is wrong (22), a rule refused it (23)


class ForecastWorker:
    name = "forecast"

    def __init__(self, db: Database, clock: Clock | None = None) -> None:
        self._db = db
        self._clock = clock or Clock()
        self._registry: TargetRegistry | None = None

    async def registry(self, session: Session, *, fresh: bool = False) -> TargetRegistry:
        if self._registry is None or fresh:
            self._registry = await session.league.registry()
        return self._registry

    async def run(self, stop: asyncio.Event) -> None:
        events = Events(self._db, "engine_completions", "readout_lines", what="forecasts", clock=self._clock)
        await events.follow(stop, self.catch_up, self._handle)

    async def catch_up(self) -> None:
        """What a missed notice would have done: every pending completion, and every line the current forecasts of
        games still being played haven't read out."""
        await self.drain()
        async with self._db.transaction() as session:
            games = await session.forecasts.games_with_current()
        for game in games:
            await self.read_out(game)

    async def _handle(self, notice) -> None:
        if notice.channel == "engine_completions":
            await self.drain()
        else:
            for game in notice.payload.get("games", []):
                await self.read_out(GameId(game))

    # ---- completions → forecasts ----

    async def drain(self) -> int:
        """Every pending completion, one to a transaction; returns how many became forecasts (published, or kept for
        an engine that isn't the active one). A failure that isn't the completion's own (the database's lock or time
        limits, a lost connection) is raised, to be tried again."""
        published = 0
        while True:
            async with self._db.transaction() as session:
                completion = await session.forecasts.next_completion()
            if completion is None:
                return published
            async with self._db.transaction() as session:
                if completion.attempts > TRIES:
                    LOG.error("completion %s failed %s times; set aside, bytes kept", completion.id, TRIES)
                    await session.forecasts.refuse(completion.id, f"set aside after {TRIES} failed tries", keep=True)
                    continue
                pending = await session.forecasts.completion(completion.id)
                if pending is None:
                    continue
                outcome = await self.accept(session, *pending)
                if isinstance(outcome, UUID):
                    await session.forecasts.complete(completion.id, outcome)
                    published += 1
                else:
                    LOG.warning("completion %s refused: %s", completion.id, outcome)
                    await session.forecasts.refuse(completion.id, outcome)

    async def accept(
        self, session: Session, native: bytes, receipt: dict, source: dict | None, engine: str
    ) -> UUID | str:
        """One completion as a forecast (its id): published when engine is the active one for its kind, else kept
        computed; or why it isn't one. Nothing it wrote stays on refusal."""
        try:
            document = json.loads(native)
            known = await session.forecasts.known(document.get("prediction_id", ""))
            if known is not None:
                return known
            try:
                forecast = self._forecast(document, native, receipt, engine, await self.registry(session))
            except UnknownTarget:  # a migration may have added it since the registry was read
                forecast = self._forecast(document, native, receipt, engine, await self.registry(session, fresh=True))
        except (ForecastRefusal, UnknownTarget, KeyError, ValueError, TypeError) as error:
            return f"refused: {type(error).__name__}: {error}"[:500]
        active = False
        try:
            async with session.conn.transaction():  # a savepoint: a refusal leaves nothing behind
                await self._add_players(session, forecast)
                await session.forecasts.add(forecast, [forecast.summary(h) for h in Horizon])
                lines = await session.markets.readout_lines(forecast.game)
                readouts = [(m, line, forecast.readout(m, line)) for m, line in lines]
                await session.forecasts.add_readouts(forecast.id, forecast.game, (r for _, _, r in readouts))
                active = await session.forecasts.is_active(engine, forecast.kind)
                if active:
                    await session.forecasts.publish(forecast.id)
        except psycopg.Error as error:
            if (error.sqlstate or "")[:2] not in REFUSALS:
                raise
            return f"refused by the database: {error.diag.message_primary}"[:500]
        await self._add_insights(session, forecast, document)
        if not active:
            LOG.info("forecast %s kept: %s is not the active %s engine", forecast.id, engine, forecast.kind)
            return forecast.id
        try:
            async with session.conn.transaction():  # its report is asked for apart: the forecast stands either way
                await self._request_research(session, forecast, readouts)
        except psycopg.Error as error:
            if (error.sqlstate or "")[:2] not in REFUSALS + ("55",):
                raise
            LOG.error("forecast %s: its report was not asked for: %s", forecast.id, error.diag.message_primary)
        return forecast.id

    @staticmethod
    async def _add_insights(session: Session, forecast: Forecast, document: dict) -> None:
        """What the engine said about each team (forecasts.insights), beside the forecast; a section the slots refuse
        is logged and left out, and the forecast stands either way."""
        try:
            insights = EngineInsights.from_engine(document, forecast.game)
        except InsightRefusal as error:
            LOG.warning("forecast %s: its insights were left out: %s", forecast.id, error)
            return
        if insights.empty:
            return
        try:
            async with session.conn.transaction():
                await session.forecasts.add_insights(forecast.id, insights)
        except psycopg.Error as error:
            if (error.sqlstate or "")[:2] not in REFUSALS:
                raise
            LOG.warning("forecast %s: its insights were refused: %s", forecast.id, error.diag.message_primary)

    @staticmethod
    def _forecast(document: dict, native: bytes, receipt: dict, engine: str, registry: TargetRegistry) -> Forecast:
        return Forecast.from_engine(
            document,
            registry=registry,
            native_sha256=hashlib.sha256(native).hexdigest(),
            receipt_sha256=receipt["completion_receipt_sha256"],
            bundle_id=receipt["bundle_id"],
            engine=engine,
            forecast_time=_time(receipt.get("forecast_time")),
            source_availability=receipt.get("source_availability_status", "unknown"),
            population=receipt.get("population"),
        )

    async def _request_research(self, session: Session, forecast: Forecast, readouts: list[tuple]) -> None:
        """A forecast that stands for a report checkpoint freezes the team's input and queues the request."""
        event = period = remaining = None
        state = None
        if forecast.state_revision is not None:
            last = await session.games.state(forecast.game, forecast.state_revision)
            if last is not None:
                event, period, remaining = last.event, last.clock.period, last.clock.seconds_remaining
                state = {
                    "revision": last.revision,
                    "phase": last.phase.value,
                    "period": last.clock.period,
                    "secondsRemaining": last.clock.seconds_remaining,
                    "score": {"away": last.score.away, "home": last.score.home},
                    "lastPlay": last.last_play,
                }
        checkpoint = checkpoint_of(forecast, event, period, remaining)
        if checkpoint is None:
            return
        game = await session.games.get(forecast.game)
        main = await session.markets.main_lines(forecast.game)
        chosen = [(m, line, r) for m, line, r in readouts if main.get(m.id) == line.value]
        cutoff = forecast.forecast_time or forecast.computed_at
        document = research_input(forecast, checkpoint, cutoff, game.kickoff_at, chosen, state)
        await session.conn.execute(
            "SELECT reports.request_research(%s, %s, %s, %s, %s, %s)",
            [str(forecast.game), checkpoint, forecast.id, document, cutoff, forecast.state_revision or 0],
        )

    async def _add_players(self, session: Session, forecast: Forecast) -> None:
        """Players the graph names that no roster has carried yet: GSIS id and name from the node."""
        named = {e.player: e for e in forecast.players}
        known = await session.league.known_players(named)
        missing = [Player(pid, e.name or str(pid), _position(e.role)) for pid, e in named.items() if pid not in known]
        if missing:
            await session.league.add_players(missing)

    # ---- new lines → readouts ----

    async def read_out(self, game: GameId) -> int:
        """Readouts at every line of the game that its current forecasts haven't read out yet."""
        added = 0
        async with self._db.transaction() as session:
            registry = await self.registry(session)
            lines = await session.markets.readout_lines(game)
            for forecast_id in (await session.forecasts.current(game)).values():
                forecast = await session.forecasts.load(forecast_id, registry)
                if forecast is None:
                    continue
                done = await session.forecasts.readout_lines(forecast_id)
                todo = [(m, line) for m, line in lines if (m.id, str(line.value)) not in done]
                added += await session.forecasts.add_readouts(
                    forecast_id, game, (forecast.readout(m, line) for m, line in todo)
                )
        return added


def _time(value: str | None) -> datetime | None:
    if not value:
        return None
    parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
    if parsed.tzinfo is None:
        raise ValueError("a forecast time has its offset")
    return parsed


def _position(role: str | None) -> str | None:
    role = (role or "").strip().upper()
    return role if role.isalpha() and 1 <= len(role) <= 4 else None
