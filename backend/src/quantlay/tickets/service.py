"""The ticket reader's HTTP: POST /api/tickets/read {image_data_uri} → each leg bound (its market, line, side, and
chance now when there is one) or refused with why. Served on the site's origin, to a page of it (a browser's Origin),
a few slips a reader at a time and two at once in all (each is two calls to the image model); nothing about the
request is kept beyond the lines it names, which its forecasts then read out."""

from __future__ import annotations

import asyncio
import json
import os
import time
from collections import deque
from datetime import timedelta

import psycopg

from starlette.applications import Starlette
from starlette.requests import Request
from starlette.responses import JSONResponse
from starlette.routing import Route

from ..data.database import Database
from ..data.forecasts import parse_chance
from ..league.games import GameStatus
from ..workers.base import Clock
from .reader import BoundLeg, LegReader, LegRefusal, SlipReader, WeekGame

MAX_IMAGE = 8_000_000
MAX_LEGS = 15  # a slip's legs bound at most (each names a line every forecast of its game then reads out)
PER_READER, PER_READER_WINDOW = 6, 600.0  # slips one address may read in the window
AT_ONCE = 2  # slips read at the same time, in all


class Pace:
    """How many slips an address has read lately: in memory only, gone with the process, keyed by the address."""

    def __init__(self, allowed: int, window: float) -> None:
        self._allowed, self._window = allowed, window
        self._reads: dict[str, deque[float]] = {}

    def admit(self, address: str, now: float | None = None) -> bool:
        now = time.monotonic() if now is None else now
        for key in [k for k, v in self._reads.items() if not v or now - v[-1] > self._window]:
            del self._reads[key]
        reads = self._reads.setdefault(address, deque())
        while reads and now - reads[0] > self._window:
            reads.popleft()
        if len(reads) >= self._allowed:
            return False
        reads.append(now)
        return True


class TicketService:
    def __init__(
        self,
        db: Database,
        slips: SlipReader,
        origins: frozenset[str],
        pace: Pace | None = None,
        clock: Clock | None = None,
    ) -> None:
        self._db, self._slips, self._origins = db, slips, origins
        self._clock = clock or Clock()
        self._pace = pace or Pace(PER_READER, PER_READER_WINDOW)
        self._reading = asyncio.Semaphore(AT_ONCE)

    async def week(self) -> list[WeekGame]:
        """The games a slip can name: those of the next week still to settle, with their two rosters."""
        now = self._clock.now()
        async with self._db.transaction() as session:
            games = await session.games.between(
                now - timedelta(hours=8), now + timedelta(days=8), GameStatus.SCHEDULED, GameStatus.IN_PROGRESS
            )
            teams = {t.code: t for t in await session.league.teams()}
            out = []
            for g in games:
                players = []
                for code in (g.id.away, g.id.home):
                    entries = await session.league.roster(g.id.season, g.id.week, code)
                    names = await session.league.player_names([e.player for e in entries])
                    players += [(e.player, n, code) for e, n in zip(entries, names, strict=True)]
                words = {
                    code: tuple(
                        {
                            teams[code].name.lower(),
                            teams[code].nickname.lower(),
                            code.value.lower(),
                            teams[code].name.lower().removesuffix(" " + teams[code].nickname.lower()),
                        }
                    )
                    for code in (g.id.away, g.id.home)
                    if code in teams
                }
                out.append(WeekGame(g.id, words, tuple(players)))
        return out

    async def read(self, request: Request) -> JSONResponse:
        host = request.headers.get("x-forwarded-host") or request.headers.get("host")
        origin = f"{request.headers.get('x-forwarded-proto', 'http')}://{host}"
        if origin not in self._origins:
            return JSONResponse({"error": "ORIGIN_NOT_SERVED"}, 403)
        if request.headers.get("origin") != origin:
            return JSONResponse({"error": "CROSS_SITE"}, 403)
        address = (
            request.headers.get("cf-connecting-ip")
            or request.headers.get("x-real-ip")
            or (request.client.host if request.client else "unknown")
        )
        if not self._pace.admit(address):
            return JSONResponse({"error": "TOO_MANY"}, 429, headers={"Retry-After": str(int(PER_READER_WINDOW))})
        raw = await request.body()
        if len(raw) > MAX_IMAGE:
            return JSONResponse({"error": "TOO_LARGE"}, 413)
        try:
            image = json.loads(raw).get("image_data_uri")
        except (ValueError, AttributeError):
            return JSONResponse({"refusal": "INVALID_JSON"}, 400)
        if not isinstance(image, str) or not image.startswith("data:image/"):
            return JSONResponse({"refusal": "INVALID_IMAGE"}, 400)
        async with self._reading:
            legs = await self._slips.legs(image)
        reader = LegReader(await self.week())
        answers = []
        async with self._db.transaction() as session:
            for text in legs[:MAX_LEGS]:
                try:
                    bound = reader.bind(text)
                except LegRefusal as refusal:
                    answers.append({"text": text, "status": "refused", "reason": str(refusal)})
                    continue
                except (ValueError, ArithmeticError):  # a line no market can carry (off its lattice, out of range)
                    answers.append({"text": text, "status": "refused", "reason": "no market carries the leg's line"})
                    continue
                try:
                    async with session.conn.transaction():  # a savepoint: one leg the database refuses is that leg's
                        answers.append(await self._place(session, bound))
                except psycopg.Error as error:
                    if (error.sqlstate or "")[:2] not in ("22", "23"):
                        raise
                    answers.append({"text": text, "status": "refused", "reason": "no market carries the leg's line"})
            for text in legs[MAX_LEGS:]:
                answers.append({"text": text, "status": "refused", "reason": f"a slip is read to {MAX_LEGS} legs"})
        return JSONResponse({"legs": answers}, headers={"Cache-Control": "no-store"})

    @staticmethod
    async def _place(session, leg: BoundLeg) -> dict:
        market = await session.markets.find_or_open(leg.definition)
        game = await session.games.get(leg.definition.game)
        if market.open and game is not None and game.status not in (GameStatus.SCHEDULED, GameStatus.POSTPONED):
            market.close()  # opened after kickoff: closed like the rest of its game's, to settle at the final
            await session.markets.save(market)
        await session.markets.track(market.id, leg.line)
        row = await (
            await session.conn.execute(
                "SELECT yes, no, push FROM api.line_readouts WHERE market_id = %s AND line = %s AND current "
                "ORDER BY kind DESC LIMIT 1",
                [market.id, leg.line.value],
            )
        ).fetchone()
        chance = None
        if row is not None:
            read = parse_chance(row[0] if leg.side.value == "yes" else row[1])
            chance = {"point": read.point, "lower": read.lower, "upper": read.upper, "status": read.status}
        return {
            "text": leg.text,
            "status": "bound",
            "gameId": str(leg.definition.game),
            "marketId": str(market.id),
            "subject": leg.definition.subject.key,
            "target": leg.definition.target,
            "horizon": leg.definition.horizon.value,
            "line": float(leg.line),
            "side": leg.side.value,
            "chance": chance,
        }

    def app(self) -> Starlette:
        return Starlette(
            routes=[
                Route("/api/tickets/read", self.read, methods=["POST"]),
                Route("/healthz", lambda r: JSONResponse({"ok": True})),
            ]
        )


def from_env(db: Database) -> TicketService:
    origins = frozenset(o.strip() for o in os.environ.get("QUANTLAY_ORIGINS", "").split(",") if o.strip())
    return TicketService(db, SlipReader(os.environ["TICKET_MODEL_URL"], os.environ["TICKET_MODEL"]), origins)
