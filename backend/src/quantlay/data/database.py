"""The database (backend/db): one pool per worker login, transactions that hand out the aggregates' repositories, and
the notices the database sends (pg_notify) as the events workers act on."""

from __future__ import annotations

import json
from collections.abc import AsyncIterator, Callable
from contextlib import asynccontextmanager
from typing import Any

from psycopg import AsyncConnection
from psycopg_pool import AsyncConnectionPool


class Database:
    """A worker's connection to Postgres, as its own role (backend/db/roles.sql): it can write only its aggregates."""

    def __init__(self, url: str, *, min_size: int = 1, max_size: int = 4) -> None:
        self._url = url
        self._pool = AsyncConnectionPool(
            url, min_size=min_size, max_size=max_size, open=False, kwargs={"autocommit": False}
        )

    async def open(self) -> Database:
        await self._pool.open(wait=True)
        return self

    async def close(self) -> None:
        await self._pool.close()

    async def __aenter__(self) -> Database:
        return await self.open()

    async def __aexit__(self, *_: object) -> None:
        await self.close()

    @asynccontextmanager
    async def transaction(self) -> AsyncIterator[Session]:
        """One unit of work: everything a session's repositories write commits together, or nothing does."""
        async with self._pool.connection() as conn, conn.transaction():
            yield Session(conn)

    @asynccontextmanager
    async def listening(self, *channels: str) -> AsyncIterator[AsyncIterator[Notice]]:
        """The database's notices on these channels, as they commit. LISTEN is in place once this enters, so anything
        committed after that arrives. Its own connection, outside the pool, since a listening connection is held."""
        async with await AsyncConnection.connect(self._url, autocommit=True) as conn:
            for channel in channels:
                await conn.execute(f'LISTEN "{channel}"')
            yield _notices(conn)


async def _notices(conn: AsyncConnection) -> AsyncIterator[Notice]:
    async for notify in conn.notifies():
        yield Notice(notify.channel, json.loads(notify.payload) if notify.payload else {})


class Notice:
    """One pg_notify: its channel and its JSON payload."""

    def __init__(self, channel: str, payload: dict[str, Any]) -> None:
        self.channel = channel
        self.payload = payload

    def __repr__(self) -> str:
        return f"Notice({self.channel!r}, {self.payload!r})"


class Session:
    """One transaction's repositories, each created on first use, all on the transaction's connection."""

    def __init__(self, conn: AsyncConnection) -> None:
        self.conn = conn
        self._repositories: dict[str, Any] = {}

    def _repository(self, name: str, make: Callable[[AsyncConnection], Any]) -> Any:
        if name not in self._repositories:
            self._repositories[name] = make(self.conn)
        return self._repositories[name]

    @property
    def league(self):
        from .league import PostgresLeague

        return self._repository("league", PostgresLeague)

    @property
    def games(self):
        from .games import PostgresGames

        return self._repository("games", PostgresGames)

    @property
    def markets(self):
        from .markets import PostgresMarkets

        return self._repository("markets", PostgresMarkets)

    @property
    def forecasts(self):
        from .forecasts import PostgresForecasts

        return self._repository("forecasts", PostgresForecasts)

    @property
    def outcomes(self):
        from .outcomes import PostgresOutcomes

        return self._repository("outcomes", PostgresOutcomes)

    @property
    def context(self):
        from .context import PostgresContext

        return self._repository("context", PostgresContext)

    @property
    def accounts(self):
        from .accounts import PostgresAccounts

        return self._repository("accounts", PostgresAccounts)
