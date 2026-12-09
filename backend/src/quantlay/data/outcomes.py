"""Outcomes in Postgres (backend/db 0005): one row per game × subject × target × horizon, saved only when it changed."""

from __future__ import annotations

from collections.abc import Iterable

from psycopg import AsyncConnection

from ..ids import GameId, PlayerId, TeamCode
from ..league.outcomes import Outcome, OutcomeKey, OutcomeStatus
from ..league.targets import Horizon, Subject, SubjectKind, TargetRegistry


class PostgresOutcomes:
    def __init__(self, conn: AsyncConnection) -> None:
        self._conn = conn
        self._loaded: set[tuple] = set()

    async def of_game(self, game: GameId, registry: TargetRegistry) -> dict[tuple, Outcome]:
        rows = await (
            await self._conn.execute(
                "SELECT subject_kind, player_id, team_id, target, horizon, value, status, source, observed_at, "
                "revision "
                "FROM league.outcomes WHERE game_id = %s",
                [str(game)],
            )
        ).fetchall()
        found = {}
        for kind, player, team, target, horizon, value, status, source, at, revision in rows:
            subject = Subject(SubjectKind(kind), PlayerId(player) if player else None, TeamCode(team) if team else None)
            key = OutcomeKey(game, subject, registry.target(target), Horizon(horizon))
            outcome = Outcome(key, value, OutcomeStatus(status), source, at, revision)
            ident = (subject.key, target, Horizon(horizon))
            found[ident] = outcome
            self._loaded.add((str(game), *ident))
        return found

    async def save(self, outcomes: Iterable[Outcome]) -> int:
        """New outcomes, and the loaded ones that changed."""
        inserts, updates = [], []
        for o in outcomes:
            k = o.key
            ident = (str(k.game), k.subject.key, k.target.name, k.horizon)
            values = (o.value, str(o.status), o.revision, o.source, o.observed_at)
            if ident not in self._loaded:
                inserts.append(
                    (
                        str(k.game),
                        str(k.subject.kind),
                        str(k.subject.player) if k.subject.player else None,
                        str(k.subject.team) if k.subject.team else None,
                        k.target.name,
                        str(k.target.task),
                        str(k.horizon),
                        *values,
                    )
                )
                self._loaded.add(ident)
            elif o.changed:
                updates.append((*values, str(k.game), k.subject.key, k.target.name, str(k.horizon)))
        async with self._conn.cursor() as cur:
            if inserts:
                await cur.executemany(
                    "INSERT INTO league.outcomes (game_id, subject_kind, player_id, team_id, target, task, horizon, "
                    "value, status, revision, source, observed_at) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, "
                    "%s, %s)",
                    inserts,
                )
            if updates:
                await cur.executemany(
                    "UPDATE league.outcomes SET value = %s, status = %s, revision = %s, source = %s, observed_at = %s "
                    "WHERE game_id = %s AND subject_key = %s AND target = %s AND horizon = %s",
                    updates,
                )
        return len(inserts) + len(updates)
