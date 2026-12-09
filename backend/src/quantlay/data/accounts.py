"""Accounts, passes and free questions in Postgres (backend/db 0008), as the account service's role."""

from __future__ import annotations

from datetime import datetime
from uuid import UUID

from psycopg import AsyncConnection

from ..ids import new_id


class PostgresAccounts:
    def __init__(self, conn: AsyncConnection) -> None:
        self._conn = conn

    async def account(self, sub: str) -> UUID:
        """The account for an Auth0 subject, created at its first need."""
        row = await (
            await self._conn.execute("SELECT account_id FROM accounts.accounts WHERE auth_subject = %s", [sub])
        ).fetchone()
        if row:
            return row[0]
        account = new_id()
        await self._conn.execute(
            "INSERT INTO accounts.accounts (account_id, auth_subject) VALUES (%s, %s) ON CONFLICT (auth_subject) DO "
            "NOTHING",
            [account, sub],
        )
        return (
            await (
                await self._conn.execute("SELECT account_id FROM accounts.accounts WHERE auth_subject = %s", [sub])
            ).fetchone()
        )[0]

    async def pass_of(self, sub: str, season: int) -> dict | None:
        row = await (
            await self._conn.execute(
                "SELECT p.status, p.valid_until FROM accounts.season_passes p JOIN accounts.accounts a USING "
                "(account_id) "
                "WHERE a.auth_subject = %s AND p.season = %s",
                [sub, season],
            )
        ).fetchone()
        return {"status": row[0], "valid_until": row[1]} if row else None

    async def open_pass(self, pass_id: UUID, account: UUID, season: int, valid_until: datetime, checkout: str) -> None:
        """A pending pass for this checkout; a new checkout replaces a pending one's, a paid one is left alone."""
        await self._conn.execute(
            "INSERT INTO accounts.season_passes (pass_id, account_id, season, valid_until, checkout_ref) "
            "VALUES (%s, %s, %s, %s, %s) ON CONFLICT (account_id, season) DO UPDATE "
            "SET checkout_ref = excluded.checkout_ref WHERE season_passes.status = 'pending'",
            [pass_id, account, season, valid_until, checkout],
        )

    async def activate_pass(
        self, checkout: str, payment: str, valid_until: datetime, *, sub: str | None = None, season: int | None = None
    ) -> bool:
        """The pending pass this checkout was opened for, active; with `sub` (the checkout is ours), that account's
        pending pass for the season, whichever checkout it last opened. False when no pending pass matches."""
        row = await (
            await self._conn.execute(
                "UPDATE accounts.season_passes SET status = 'active', payment_ref = %s, valid_until = %s "
                "WHERE status = 'pending' AND (checkout_ref = %s OR (%s::text IS NOT NULL AND season = %s AND "
                "account_id = (SELECT account_id FROM accounts.accounts WHERE auth_subject = %s))) "
                "RETURNING pass_id",
                [payment, valid_until, checkout, sub, season, sub],
            )
        ).fetchone()
        return row is not None

    async def used(self, sub: str, window_start: datetime) -> int:
        row = await (
            await self._conn.execute(
                "SELECT q.used FROM accounts.question_allowances q JOIN accounts.accounts a USING (account_id) "
                "WHERE a.auth_subject = %s AND q.window_start = %s",
                [sub, window_start],
            )
        ).fetchone()
        return row[0] if row else 0

    async def spend(self, account: UUID, window_start: datetime, window_kind: str, allowed: int) -> bool:
        left = (
            await (
                await self._conn.execute(
                    "SELECT accounts.spend_question(%s, %s, %s, %s::smallint)",
                    [account, window_start, window_kind, allowed],
                )
            ).fetchone()
        )[0]
        return left is not None
