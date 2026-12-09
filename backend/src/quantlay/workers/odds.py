"""The odds worker (domain model §8): this env's markets and quotes, from the shared odds feed.

One poller reads The Odds API for lab and prod (workers/odds_poller.py, sources/odds_feed.py; owner 2026-10-14: one key,
one poll for both); this worker follows its reads in order, with this env's own durable consumer, and writes this env's
database. A full read covers every market of its event, a game-lines read the main full-game moneyline, spread and
total; each writes only what moved: a market first named, and a quote whose price, main flag or status changed since
the book's last word, and a line the book stopped offering is withdrawn among the quotes the read covers. A read whose
game this env doesn't hold, or that kicked off, changes nothing; one the database refuses is logged and skipped; a lost
connection retries the same read, so the order holds. A game's kickoff closes its markets and a cancellation voids
them, on the games notice, not by a clock; at start and after a reconnect, any market a missed notice left open is
settled the same way.
"""

from __future__ import annotations

import asyncio
import logging
from collections.abc import Callable
from dataclasses import dataclass
from datetime import datetime, timedelta

from ..data.database import Database
from ..ids import GameId
from ..league.games import Game, GameStatus
from ..league.targets import Horizon
from ..markets.market import Comparator, MarketDefinition, Quote, QuoteStatus
from ..sources.odds import GameRoster, OddsReading
from ..sources.odds_feed import FULL, OddsFeedSource, OddsRead
from .base import Clock, Events, connection_lost

LOG = logging.getLogger("quantlay.workers.odds")
SAME_GAME = timedelta(hours=6)  # an event and a game kicking off this close, between the same teams, are one
RETRY = 10.0  # seconds before a read the database couldn't take is tried again


def game_line(definition: MarketDefinition, quote: Quote) -> bool:
    """Whether a quote is one a game-lines read covers: a main full-game moneyline, spread or total."""
    return (
        quote.main
        and definition.horizon is Horizon.FULL_GAME
        and (
            (definition.target == "team_margin" and definition.comparator in (Comparator.WINS, Comparator.OVER))
            or (definition.target == "total_points" and definition.comparator is Comparator.OVER)
        )
    )


@dataclass
class OddsPass:
    games: int = 0
    markets_opened: int = 0
    quotes: int = 0
    unmatched_players: int = 0
    game: GameId | None = None  # the game the read landed on (None: this env doesn't hold it, or it kicked off)
    player_lines: int = 0  # lines of rostered players the read carried
    players_matched: int = 0  # how many players those lines name


class OddsWorker:
    name = "odds"

    def __init__(self, db: Database, feed: OddsFeedSource, clock: Clock | None = None) -> None:
        self._db, self._feed = db, feed
        self._clock = clock or Clock()

    async def run(self, stop: asyncio.Event) -> None:
        games = Events(self._db, "games", what="markets at kickoff", clock=self._clock)
        await asyncio.gather(
            self.follow(stop),
            games.follow(stop, self.close_started, self._game_notice),
        )

    async def follow(self, stop: asyncio.Event) -> None:
        """Each read of the feed, in order, written here and then marked done."""
        reads = aiter(self._feed.reads())
        while not stop.is_set():
            pending = asyncio.ensure_future(anext(reads))
            stopped = asyncio.ensure_future(stop.wait())
            done, _ = await asyncio.wait({pending, stopped}, return_when=asyncio.FIRST_COMPLETED)
            if pending not in done:
                pending.cancel()
                return
            stopped.cancel()
            read, ack = pending.result()
            while not await self._apply(read) and not await self._clock.wait(RETRY, stop):
                pass  # the database went away: the same read again, so the order holds
            await ack()

    async def _apply(self, read: OddsRead | None) -> bool:
        """False only when the database went away (try the same read again)."""
        if read is None:
            LOG.warning("odds: a message on the feed that is not a read; skipped")
            return True
        try:
            report = await self.apply(read)
        except Exception as error:
            if connection_lost(error):
                LOG.warning("odds: the database went away writing %s; trying again", read.subject)
                return False
            LOG.exception("odds: %s not written", read.subject)
            return True
        LOG.info("odds: %s %s", read.subject, report)
        return True

    async def apply(self, read: OddsRead) -> OddsPass:
        """One read of the feed, written to this env's markets: the game its event is, if this env holds it."""
        report = OddsPass()
        kickoff = datetime.fromisoformat(read.event["commence_time"].replace("Z", "+00:00"))
        async with self._db.transaction() as session:
            names = {t.code: t.name for t in await session.league.teams()}
            games = await session.games.between(kickoff - SAME_GAME, kickoff + SAME_GAME, GameStatus.SCHEDULED)
        game = next((g for g in games if _event_of(g, [read.event], names) is not None), None)
        if game is not None:
            await self.read_game(game, read.books, names, report, covers=None if read.kind == FULL else game_line)
            report.game = game.id
        return report

    async def _game_notice(self, notice) -> None:
        await self.game_moved(GameId(notice.payload["game_id"]), notice.payload.get("status"))

    async def game_moved(self, game: GameId, status: str | None) -> None:
        """Kickoff closes the game's markets; a cancellation voids them."""
        if status not in ("in_progress", "final", "cancelled"):
            return
        async with self._db.transaction() as session:
            for market in (await session.markets.of_game(game)).values():
                if market.open:
                    _settle_open(market, status)
                    await session.markets.save(market)

    async def close_started(self) -> int:
        """Every open market of a game no longer ahead, closed (or voided, the game cancelled)."""
        async with self._db.transaction() as session:
            left_open = await session.markets.open_of_started_games()
            for market, status in left_open:
                _settle_open(market, status)
                await session.markets.save(market)
        if left_open:
            LOG.info("closed %s markets a missed kickoff left open", len(left_open))
        return len(left_open)

    async def read_game(
        self,
        game: Game,
        books: list[dict],
        names: dict,
        report: OddsPass,
        covers: Callable[[MarketDefinition, Quote], bool] | None = None,
    ) -> bool:
        """The books' word on one game, written where it moved. A line a book stopped offering is withdrawn among
        the quotes this read covers ([covers]: all of the game's, for a full read). False when the game kicked off
        while the books were read."""
        async with self._db.transaction() as session:
            fresh = await session.games.get(game.id)
            if fresh is None or fresh.status is not GameStatus.SCHEDULED:
                return False  # it kicked off while the books were read
            roster = []
            for team in (game.id.away, game.id.home):
                entries = await session.league.roster(game.id.season, game.id.week, team)
                roster += [
                    (e.player, n)
                    for e, n in zip(
                        entries, await session.league.player_names([e.player for e in entries]), strict=True
                    )
                ]
            if game.id.home not in names or game.id.away not in names:
                LOG.warning("odds: %s names a team the league doesn't know", game.id)
                return False
            reading = OddsReading(game.id, names[game.id.home], names[game.id.away], GameRoster(roster))
            lines = reading.lines(books)
            await session.markets.save_books({(b["key"], b.get("title") or b["key"]) for b in books})
            markets = await session.markets.of_game(game.id)
            current = await session.markets.current_quotes(game.id)
            new_quotes = []
            for line in lines:
                market = markets.get(line.definition.identity)
                if market is None:
                    market = await session.markets.find_or_open(line.definition)
                    markets[line.definition.identity] = market
                    report.markets_opened += 1
                if not market.open:
                    continue
                quote = Quote(
                    market.id,
                    line.book,
                    line.line,
                    line.side,
                    line.price,
                    line.main,
                    QuoteStatus.ACTIVE,
                    line.quoted_at,
                )
                if not quote.same_word(current.get((market.id, line.book, line.line, line.side))):
                    new_quotes.append(quote)
            offered = {
                (markets[ln.definition.identity].id, ln.book, ln.line, ln.side)
                for ln in lines
                if ln.definition.identity in markets
            }
            by_id = {m.id: m for m in markets.values()}
            for key, last in current.items():  # a line a book stopped offering is withdrawn
                market = by_id.get(key[0])
                if key in offered or last.status is not QuoteStatus.ACTIVE or market is None or not market.open:
                    continue
                if covers is not None and not covers(market.definition, last):
                    continue  # another read's market
                new_quotes.append(
                    Quote(
                        last.market,
                        last.book,
                        last.line,
                        last.side,
                        last.price,
                        last.main,
                        QuoteStatus.WITHDRAWN,
                        self._clock.now(),
                    )
                )
            report.quotes += await session.markets.add_quotes(new_quotes)
            report.games += 1
            report.unmatched_players += len(reading.unmatched_players)
            players = {ln.definition.subject.player for ln in lines if ln.definition.subject.player is not None}
            report.player_lines += sum(1 for ln in lines if ln.definition.subject.player is not None)
            report.players_matched += len(players)
            return True


def _settle_open(market, game_status: str) -> None:
    """An open market once its game is no longer ahead: closed at kickoff (and at a final), voided if cancelled."""
    if game_status == "cancelled":
        market.void("the game was cancelled")
    else:
        market.close()


def _event_of(game: Game, events: list[dict], names: dict) -> dict | None:
    """The provider's event for a game: its two teams, kicking off the same day (within a few hours)."""
    for event in events:
        if event.get("home_team") != names.get(game.id.home) or event.get("away_team") != names.get(game.id.away):
            continue
        commence = datetime.fromisoformat(event["commence_time"].replace("Z", "+00:00"))
        if abs(commence - game.kickoff_at) < timedelta(hours=6):
            return event
    return None
