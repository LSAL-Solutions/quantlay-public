"""Markets, quotes and the books in Postgres (backend/db 0003, 0010)."""

from __future__ import annotations

from collections.abc import Iterable
from uuid import UUID

from psycopg import AsyncConnection

from ..ids import GameId, PlayerId, TeamCode
from ..league.targets import Horizon, Subject, SubjectKind
from ..markets.market import (
    AmericanPrice,
    Comparator,
    Line,
    Market,
    MarketDefinition,
    MarketStatus,
    Quote,
    QuoteSide,
    QuoteStatus,
    SettlementRule,
)

MARKET_COLUMNS = (
    "market_id, game_id, subject_kind, player_id, team_id, target, horizon, comparator, settlement, status, void_reason"
)


def _subject(kind: str, player: str | None, team: str | None) -> Subject:
    return Subject(SubjectKind(kind), PlayerId(player) if player else None, TeamCode(team) if team else None)


def _market(row) -> Market:
    mid, game, kind, player, team, target, horizon, comparator, settlement, status, reason = row
    definition = MarketDefinition(
        GameId(game),
        _subject(kind, player, team),
        target,
        Horizon(horizon),
        Comparator(comparator),
        SettlementRule(settlement),
    )
    return Market(definition, mid, MarketStatus(status), reason)


class PostgresMarkets:
    def __init__(self, conn: AsyncConnection) -> None:
        self._conn = conn
        self._status: dict[UUID, MarketStatus] = {}

    async def save_books(self, books: Iterable[tuple[str, str]]) -> None:
        async with self._conn.cursor() as cur:
            await cur.executemany(
                "INSERT INTO markets.sportsbooks (book_id, name) VALUES (%s, %s) "
                "ON CONFLICT (book_id) DO UPDATE SET name = excluded.name WHERE sportsbooks.name <> excluded.name",
                list(books),
            )

    async def of_game(self, game: GameId) -> dict[tuple, Market]:
        rows = await (
            await self._conn.execute(f"SELECT {MARKET_COLUMNS} FROM markets.markets WHERE game_id = %s", [str(game)])
        ).fetchall()
        markets = [_market(r) for r in rows]
        self._status.update({m.id: m.status for m in markets})
        return {m.definition.identity: m for m in markets}

    async def get(self, market_id: UUID) -> Market | None:
        row = await (
            await self._conn.execute(f"SELECT {MARKET_COLUMNS} FROM markets.markets WHERE market_id = %s", [market_id])
        ).fetchone()
        if row is None:
            return None
        market = _market(row)
        self._status[market.id] = market.status
        return market

    async def find_or_open(self, definition: MarketDefinition) -> Market:
        """The market for this question, opened if no book (or ticket) has named it before. Opening is one insert
        that yields to a market opened meanwhile (by the odds worker or a ticket), never a second one."""
        d = definition
        market = Market(definition)
        opened = await (
            await self._conn.execute(
                "INSERT INTO markets.markets (market_id, game_id, subject_kind, player_id, team_id, target, horizon, "
                "comparator, settlement) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s) "
                "ON CONFLICT DO NOTHING RETURNING market_id",
                [
                    market.id,
                    str(d.game),
                    str(d.subject.kind),
                    str(d.subject.player) if d.subject.player else None,
                    str(d.subject.team) if d.subject.team else None,
                    d.target,
                    str(d.horizon),
                    str(d.comparator),
                    str(d.settlement),
                ],
            )
        ).fetchone()
        if opened is None:
            row = await (
                await self._conn.execute(
                    f"SELECT {MARKET_COLUMNS} FROM markets.markets WHERE game_id = %s AND subject_key = %s "
                    "AND target = %s AND horizon = %s AND comparator = %s AND settlement = %s",
                    [str(d.game), d.subject.key, d.target, str(d.horizon), str(d.comparator), str(d.settlement)],
                )
            ).fetchone()
            market = _market(row)
        self._status[market.id] = market.status
        return market

    async def open_of_started_games(self) -> list[tuple[Market, str]]:
        """Open markets whose game is no longer ahead (kicked off, final or cancelled), with its status: what a
        missed kickoff or cancellation left open."""
        rows = await (
            await self._conn.execute(
                f"SELECT {', '.join('m.' + c.strip() for c in MARKET_COLUMNS.split(','))}, g.status::text "
                "FROM markets.markets m JOIN league.games g USING (game_id) "
                "WHERE m.status = 'open' AND g.status NOT IN ('scheduled', 'postponed')"
            )
        ).fetchall()
        out = []
        for row in rows:
            market = _market(row[:-1])
            self._status[market.id] = market.status
            out.append((market, row[-1]))
        return out

    async def save(self, market: Market) -> None:
        """Write a loaded market's new status (its definition never changes)."""
        if self._status.get(market.id) == market.status:
            return
        await self._conn.execute(
            "UPDATE markets.markets SET status = %s, void_reason = %s WHERE market_id = %s",
            [str(market.status), market.void_reason, market.id],
        )
        self._status[market.id] = market.status

    # ---- quotes ----

    async def current_quotes(self, game: GameId) -> dict[tuple, Quote]:
        """Each book's newest word on each line and side of the game's markets."""
        rows = await (
            await self._conn.execute(
                "SELECT q.quote_id, q.market_id, q.book_id, q.line, q.side, q.price, q.main, q.status, q.quoted_at "
                "FROM markets.current_quotes q JOIN markets.markets m USING (market_id) WHERE m.game_id = %s",
                [str(game)],
            )
        ).fetchall()
        quotes = [
            Quote(r[1], r[2], Line(r[3]), QuoteSide(r[4]), AmericanPrice(r[5]), r[6], QuoteStatus(r[7]), r[8], r[0])
            for r in rows
        ]
        return {(q.market, q.book, q.line, q.side): q for q in quotes}

    async def add_quotes(self, quotes: Iterable[Quote]) -> int:
        rows = [
            (q.id, q.market, q.book, q.line.value, str(q.side), q.price.value, q.main, str(q.status), q.quoted_at)
            for q in quotes
        ]
        if rows:
            async with self._conn.cursor() as cur:
                await cur.executemany(
                    "INSERT INTO markets.quotes (quote_id, market_id, book_id, line, side, price, main, status, "
                    "quoted_at) "
                    "VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s)",
                    rows,
                )
        return len(rows)

    # ---- the lines picks can name ----

    async def readout_lines(self, game: GameId) -> list[tuple[Market, Line]]:
        """Every line of the game's markets that gets a readout: ever quoted, or tracked (a ticket named it)."""
        rows = await (
            await self._conn.execute(
                f"SELECT {', '.join('m.' + c.strip() for c in MARKET_COLUMNS.split(','))}, l.line "
                "FROM markets.readout_lines l JOIN markets.markets m USING (market_id) WHERE m.game_id = %s "
                "ORDER BY m.market_id, l.line",
                [str(game)],
            )
        ).fetchall()
        return [(_market(r[:-1]), Line(r[-1])) for r in rows]

    async def main_lines(self, game: GameId) -> dict[UUID, object]:
        """Each of the game's markets' main line (the one rule: markets.market_main_lines)."""
        rows = await (
            await self._conn.execute(
                "SELECT ml.market_id, ml.line FROM markets.market_main_lines ml JOIN markets.markets m USING "
                "(market_id) "
                "WHERE m.game_id = %s",
                [str(game)],
            )
        ).fetchall()
        return dict(rows)

    async def track(self, market: UUID, line: Line) -> None:
        await self._conn.execute(
            "INSERT INTO markets.tracked_lines (market_id, line) VALUES (%s, %s) ON CONFLICT DO NOTHING",
            [market, line.value],
        )
