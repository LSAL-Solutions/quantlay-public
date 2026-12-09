"""The league's reference data and every source's spellings, in Postgres (backend/db 0001)."""

from __future__ import annotations

from collections.abc import Iterable

from psycopg import AsyncConnection

from ..ids import GameId, PlayerId, TeamCode
from ..league.aliases import AliasBook
from ..league.reference import Player, RosterEntry, Team, Venue, Week
from ..league.targets import Horizon, SubjectKind, Target, TargetRegistry, TargetTask, TargetUnits


class PostgresLeague:
    def __init__(self, conn: AsyncConnection) -> None:
        self._conn = conn

    async def registry(self) -> TargetRegistry:
        targets = [
            Target(name, TargetTask(task), TargetUnits(units))
            for name, task, units in await (
                await self._conn.execute("SELECT target, task, units FROM league.targets")
            ).fetchall()
        ]
        scopes = [
            (t, SubjectKind(k), Horizon(h))
            for t, k, h in await (
                await self._conn.execute("SELECT target, subject_kind, horizon FROM league.target_scopes")
            ).fetchall()
        ]
        return TargetRegistry(targets, scopes)

    # ---- reference ----

    async def save_teams(self, teams: Iterable[Team]) -> None:
        async with self._conn.cursor() as cur:
            await cur.executemany(
                "INSERT INTO league.teams (team_id, name, nickname, conference, division) VALUES (%s, %s, %s, %s, %s) "
                "ON CONFLICT (team_id) DO UPDATE SET name = excluded.name, nickname = excluded.nickname, "
                "conference = excluded.conference, division = excluded.division "
                "WHERE (teams.name, teams.nickname, teams.conference, teams.division) IS DISTINCT FROM "
                "(excluded.name, excluded.nickname, excluded.conference, excluded.division)",
                [(str(t.code), t.name, t.nickname, t.conference, t.division) for t in teams],
            )

    async def save_venues(self, venues: Iterable[Venue]) -> None:
        async with self._conn.cursor() as cur:
            await cur.executemany(
                "INSERT INTO league.venues (venue_id, name, city, roof, surface, latitude, longitude, timezone) "
                "VALUES (%s, %s, %s, %s, %s, %s, %s, %s) ON CONFLICT (venue_id) DO UPDATE SET name = excluded.name, "
                "city = excluded.city, roof = excluded.roof, surface = excluded.surface, latitude = excluded.latitude, "
                "longitude = excluded.longitude, timezone = excluded.timezone",
                [(v.id, v.name, v.city, v.roof, v.surface, v.latitude, v.longitude, v.timezone) for v in venues],
            )

    async def venues(self) -> dict[str, Venue]:
        rows = await (
            await self._conn.execute(
                "SELECT venue_id, name, city, roof, surface, latitude, longitude, timezone FROM league.venues"
            )
        ).fetchall()
        return {r[0]: Venue(*r) for r in rows}

    async def save_players(self, players: Iterable[Player]) -> None:
        async with self._conn.cursor() as cur:
            await cur.executemany(
                "INSERT INTO league.players (player_id, name, position) VALUES (%s, %s, %s) "
                "ON CONFLICT (player_id) DO UPDATE SET name = excluded.name, position = excluded.position, "
                "updated_at = now() WHERE (players.name, players.position) IS DISTINCT FROM (excluded.name, "
                "excluded.position)",
                [(str(p.id), p.name, p.position) for p in players],
            )

    async def add_players(self, players: Iterable[Player]) -> None:
        """Players not yet known, as given; a known one is left as it is (insert only)."""
        async with self._conn.cursor() as cur:
            await cur.executemany(
                "INSERT INTO league.players (player_id, name, position) VALUES (%s, %s, %s) ON CONFLICT DO NOTHING",
                [(str(p.id), p.name, p.position) for p in players],
            )

    async def player_names(self, players: list[PlayerId]) -> list[str]:
        """Each player's name, in the order given."""
        rows = dict(
            await (
                await self._conn.execute(
                    "SELECT player_id, name FROM league.players WHERE player_id = ANY(%s)", [[str(p) for p in players]]
                )
            ).fetchall()
        )
        return [rows.get(str(p), "") for p in players]

    async def teams(self) -> list[Team]:
        rows = await (
            await self._conn.execute(
                "SELECT team_id, name, nickname, conference, division FROM league.teams ORDER BY team_id"
            )
        ).fetchall()
        return [Team(TeamCode(r[0]), r[1], r[2], r[3], r[4]) for r in rows]

    async def known_players(self, players: Iterable[PlayerId]) -> set[PlayerId]:
        ids = [str(p) for p in players]
        rows = await (
            await self._conn.execute("SELECT player_id FROM league.players WHERE player_id = ANY(%s)", [ids])
        ).fetchall()
        return {PlayerId(r[0]) for r in rows}

    async def save_weeks(self, weeks: Iterable[Week]) -> None:
        async with self._conn.cursor() as cur:
            await cur.executemany(
                "INSERT INTO league.weeks (season, week, season_type, starts_at, ends_at) VALUES (%s, %s, %s, %s, %s) "
                "ON CONFLICT (season, week) DO UPDATE SET starts_at = excluded.starts_at, ends_at = excluded.ends_at",
                [(w.season, w.week, w.season_type, w.starts_at, w.ends_at) for w in weeks],
            )

    async def weeks(self, season: int) -> list[Week]:
        rows = await (
            await self._conn.execute(
                "SELECT season, week, starts_at, ends_at FROM league.weeks WHERE season = %s ORDER BY week", [season]
            )
        ).fetchall()
        return [Week(*r) for r in rows]

    async def replace_roster(self, season: int, week: int, entries: Iterable[RosterEntry]) -> None:
        """A week's rosters as the source has them now: every team's, replacing what was there."""
        await self._conn.execute("DELETE FROM league.roster_entries WHERE season = %s AND week = %s", [season, week])
        async with self._conn.cursor() as cur:
            await cur.executemany(
                "INSERT INTO league.roster_entries (season, week, team_id, player_id, status, position) "
                "VALUES (%s, %s, %s, %s, %s, %s) ON CONFLICT DO NOTHING",
                [(e.season, e.week, str(e.team), str(e.player), e.status, e.position) for e in entries],
            )

    async def roster(self, season: int, week: int, team: TeamCode) -> list[RosterEntry]:
        rows = await (
            await self._conn.execute(
                "SELECT season, week, team_id, player_id, status, position FROM league.roster_entries "
                "WHERE season = %s AND week = %s AND team_id = %s",
                [season, week, str(team)],
            )
        ).fetchall()
        return [RosterEntry(r[0], r[1], TeamCode(r[2]), PlayerId(r[3]), r[4], r[5]) for r in rows]

    # ---- spellings ----

    async def alias_book(self) -> AliasBook:
        teams = [
            (s, a, TeamCode(t))
            for s, a, t in await (
                await self._conn.execute("SELECT source, alias, team_id FROM league.team_aliases")
            ).fetchall()
        ]
        players = [
            (s, e, PlayerId(p))
            for s, e, p in await (
                await self._conn.execute("SELECT source, external_id, player_id FROM league.player_aliases")
            ).fetchall()
        ]
        games = [
            (s, e, GameId(g))
            for s, e, g in await (
                await self._conn.execute("SELECT source, external_id, game_id FROM league.game_aliases")
            ).fetchall()
        ]
        return AliasBook(teams, players, games)

    async def save_team_aliases(self, aliases: Iterable[tuple[str, str, TeamCode]]) -> None:
        async with self._conn.cursor() as cur:
            await cur.executemany(
                "INSERT INTO league.team_aliases (source, alias, team_id) VALUES (%s, %s, %s) ON CONFLICT DO NOTHING",
                [(s, a, str(t)) for s, a, t in aliases],
            )

    async def save_learned(self, book: AliasBook) -> None:
        players, games = book.learned()
        async with self._conn.cursor() as cur:
            if players:
                await cur.executemany(
                    "INSERT INTO league.player_aliases (source, external_id, player_id) VALUES (%s, %s, %s) "
                    "ON CONFLICT DO NOTHING",
                    [(s, e, str(p)) for s, e, p in players],
                )
            if games:
                await cur.executemany(
                    "INSERT INTO league.game_aliases (source, external_id, game_id) VALUES (%s, %s, %s) "
                    "ON CONFLICT DO NOTHING",
                    [(s, e, str(g)) for s, e, g in games],
                )
