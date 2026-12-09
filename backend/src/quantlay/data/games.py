"""Games and their timelines in Postgres (backend/db 0002). A loaded game remembers what it was, so saving writes only
what changed; the database's guard keeps the same state machine as quantlay.league.Game."""

from __future__ import annotations

from datetime import datetime

from psycopg import AsyncConnection

from ..ids import GameId
from ..league.games import Clock, Drive, FieldPosition, Game, GamePhase, GameState, GameStatus, Score

GAME_COLUMNS = (
    "game_id, venue_id, kickoff_at, status, away_score, home_score, away_periods, home_periods, "
    "kicked_off_at, finaled_at, postponed_at, cancelled_at"
)


def _game(row) -> Game:
    gid, venue, kickoff, status, away, home, away_p, home_p, kicked, finaled, postponed, cancelled = row
    score = Score(away, home, tuple(away_p or ()), tuple(home_p or ())) if away is not None else None
    return Game(GameId(gid), venue, kickoff, GameStatus(status), score, kicked, finaled, postponed, cancelled)


def _fields(game: Game) -> tuple:
    s = game.score
    return (
        game.venue,
        game.kickoff_at,
        str(game.status),
        s.away if s else None,
        s.home if s else None,
        list(s.away_periods) if s else [],
        list(s.home_periods) if s else [],
        game.kicked_off_at,
        game.finaled_at,
        game.postponed_at,
        game.cancelled_at,
    )


# The machine's steps (backend/db 0002, league.guard_game): a save that jumps (a backfilled final) walks them in order.
_STEPS = {
    GameStatus.SCHEDULED: (GameStatus.IN_PROGRESS, GameStatus.POSTPONED, GameStatus.CANCELLED),
    GameStatus.IN_PROGRESS: (GameStatus.FINAL,),
    GameStatus.POSTPONED: (GameStatus.SCHEDULED, GameStatus.CANCELLED),
}
_STAMPS = {GameStatus.IN_PROGRESS: 7, GameStatus.FINAL: 8, GameStatus.POSTPONED: 9, GameStatus.CANCELLED: 10}


def _path(start: GameStatus, end: GameStatus) -> list[GameStatus]:
    """The statuses from start to end, end included; empty when the machine has no way."""
    paths, seen = [[start]], {start}
    while paths:
        path = paths.pop(0)
        if path[-1] == end:
            return path[1:]
        for nxt in _STEPS.get(path[-1], ()):
            if nxt not in seen:
                seen.add(nxt)
                paths.append(path + [nxt])
    return []


def _step(fields: tuple, status: GameStatus) -> tuple:
    """The saved fields as they stand at an intermediate status: later states' stamps not yet set."""
    out = list(fields)
    out[2] = str(status)
    for later, index in _STAMPS.items():
        if later is not status and later in (GameStatus.FINAL, GameStatus.CANCELLED):
            out[index] = None
    if status is GameStatus.SCHEDULED:
        out[3:7] = [None, None, [], []]
    return tuple(out)


class PostgresGames:
    def __init__(self, conn: AsyncConnection) -> None:
        self._conn = conn
        self._loaded: dict[GameId, tuple] = {}

    def _remember(self, game: Game) -> Game:
        self._loaded[game.id] = _fields(game)
        return game

    async def get(self, game_id: GameId) -> Game | None:
        row = await (
            await self._conn.execute(f"SELECT {GAME_COLUMNS} FROM league.games WHERE game_id = %s", [str(game_id)])
        ).fetchone()
        return self._remember(_game(row)) if row else None

    async def of_week(self, season: int, week: int) -> list[Game]:
        rows = await (
            await self._conn.execute(
                f"SELECT {GAME_COLUMNS} FROM league.games WHERE season = %s AND week = %s ORDER BY kickoff_at, game_id",
                [season, week],
            )
        ).fetchall()
        return [self._remember(_game(r)) for r in rows]

    async def of_season(self, season: int) -> list[Game]:
        rows = await (
            await self._conn.execute(
                f"SELECT {GAME_COLUMNS} FROM league.games WHERE season = %s ORDER BY kickoff_at, game_id", [season]
            )
        ).fetchall()
        return [self._remember(_game(r)) for r in rows]

    async def between(self, start: datetime, end: datetime, *statuses: GameStatus) -> list[Game]:
        """Games kicking off in [start, end), in these statuses (any, when none are named)."""
        wanted = [str(s) for s in statuses] or [str(s) for s in GameStatus]
        rows = await (
            await self._conn.execute(
                f"SELECT {GAME_COLUMNS} FROM league.games WHERE kickoff_at >= %s AND kickoff_at < %s "
                "AND status = ANY(%s::league.game_status[]) ORDER BY kickoff_at, game_id",
                [start, end, wanted],
            )
        ).fetchall()
        return [self._remember(_game(r)) for r in rows]

    async def live(self) -> list[Game]:
        rows = await (
            await self._conn.execute(
                f"SELECT {GAME_COLUMNS} FROM league.games WHERE status = 'in_progress' ORDER BY kickoff_at"
            )
        ).fetchall()
        return [self._remember(_game(r)) for r in rows]

    async def save(self, game: Game) -> bool:
        """Insert a new game, or write what a loaded one changed. Returns whether anything was written."""
        fields = _fields(game)
        if game.id not in self._loaded:
            await self._conn.execute(
                "INSERT INTO league.games (game_id, venue_id, kickoff_at) VALUES (%s, %s, %s)",
                [str(game.id), game.venue, game.kickoff_at],
            )
            self._loaded[game.id] = _fields(Game(game.id, game.venue, game.kickoff_at))
        before = self._loaded[game.id]
        if before == fields:
            return False
        steps = [fields]
        if before[2] != fields[2]:
            path = _path(GameStatus(before[2]), game.status)
            steps = [_step(fields, s) for s in path[:-1]] + [fields] if path else [fields]
        for step in steps:
            await self._conn.execute(
                "UPDATE league.games SET venue_id = %s, kickoff_at = %s, status = %s, away_score = %s, home_score = "
                "%s, "
                "away_periods = %s, home_periods = %s, kicked_off_at = %s, finaled_at = %s, postponed_at = %s, "
                "cancelled_at = %s WHERE game_id = %s",
                [*step, str(game.id)],
            )
        self._loaded[game.id] = fields
        return True

    async def save_broadcasts(self, networks: dict[GameId, tuple[str, ...]]) -> int:
        """Write each game's networks where they changed; returns how many games changed."""
        changed = 0
        for game, names in networks.items():
            row = await (
                await self._conn.execute(
                    "INSERT INTO league.game_broadcasts (game_id, networks) VALUES (%s, %s) ON CONFLICT (game_id) "
                    "DO UPDATE SET networks = excluded.networks, observed_at = now() "
                    "WHERE game_broadcasts.networks IS DISTINCT FROM excluded.networks RETURNING game_id",
                    [str(game), list(names)],
                )
            ).fetchone()
            changed += row is not None
        return changed

    # ---- the timeline ----

    async def state(self, game_id: GameId, revision: int) -> GameState | None:
        """One state of the game's timeline."""
        found = await self._states(game_id, "AND revision = %s", [revision])
        return found[0] if found else None

    async def last_state(self, game_id: GameId) -> GameState | None:
        found = await self._states(game_id, "ORDER BY revision DESC LIMIT 1", [])
        return found[0] if found else None

    async def _states(self, game_id: GameId, rest: str, params: list) -> list[GameState]:
        rows = await (
            await self._conn.execute(
                "SELECT revision, observed_at, phase, period, seconds_remaining, away_score, home_score, possession, "
                "down, "
                "to_go, yardline_100, last_play, event, pending, away_timeouts, home_timeouts, second_half_receiver, "
                f"drive_number, drive_plays, drive_yards, state_sha256 FROM league.game_states WHERE game_id = %s "
                f"{rest}",
                [str(game_id), *params],
            )
        ).fetchall()
        out = []
        for row in rows:
            (
                rev,
                at,
                phase,
                period,
                secs,
                away,
                home,
                poss,
                down,
                to_go,
                yl,
                last,
                event,
                pending,
                away_to,
                home_to,
                receiver,
                drive_n,
                drive_p,
                drive_y,
                sha,
            ) = row
            field = FieldPosition(poss, down, to_go, yl) if poss else None
            out.append(
                GameState(
                    game_id,
                    rev,
                    at,
                    GamePhase(phase),
                    Clock(period, secs),
                    Score(away, home),
                    field,
                    last,
                    event or "play",
                    pending,
                    (away_to, home_to) if away_to is not None else None,
                    receiver,
                    Drive(drive_n, drive_p, drive_y) if drive_n is not None else None,
                    sha,
                )
            )
        return out

    async def add_state(self, state: GameState) -> None:
        f, t, d = state.field, state.timeouts, state.drive
        await self._conn.execute(
            "INSERT INTO league.game_states (game_id, revision, observed_at, phase, period, seconds_remaining, "
            "away_score, "
            "home_score, possession, down, to_go, yardline_100, last_play, event, pending, away_timeouts, "
            "home_timeouts, "
            "second_half_receiver, drive_number, drive_plays, drive_yards, state_sha256) "
            "VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)",
            [
                str(state.game),
                state.revision,
                state.observed_at,
                str(state.phase),
                state.clock.period,
                state.clock.seconds_remaining,
                state.score.away,
                state.score.home,
                f.possession if f else None,
                f.down if f else None,
                f.to_go if f else None,
                f.yardline_100 if f else None,
                state.last_play,
                state.event,
                state.pending,
                t[0] if t else None,
                t[1] if t else None,
                state.second_half_receiver,
                d.number if d else None,
                d.plays if d else None,
                d.yards if d else None,
                state.state_sha256,
            ],
        )
