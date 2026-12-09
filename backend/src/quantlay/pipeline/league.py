"""The league into one env's store, from the frozen nflverse snapshot.

The reference worker's own sync (workers/reference.py), unchanged, over the snapshot instead of nflverse's CSV releases
and run as a pipeline step after the snapshot, not on a trigger of its own: teams, venues, weeks, games (and their ESPN
ids), players, and who is on each team every week, then where the week is broadcast (ESPN's scoreboard).
"""

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timedelta
from pathlib import Path

from ..data.database import Database
from ..ids import GameId
from ..sources.espn import EspnApi
from ..sources.nflverse import NflverseReleases
from ..workers.base import Clock
from ..workers.reference import ReferenceWorker, SyncReport
from .snapshot import SnapshotNflverse

AHEAD = timedelta(days=7)  # the games the odds are read for (workers/odds_poller.py AHEAD)


async def sync_league(
    db: Database, directory: Path, season: int, *, espn: EspnApi | None = None, clock: Clock | None = None
) -> SyncReport:
    async with db.transaction() as session:
        teams = await session.league.teams()
    if not teams:  # a store that has none yet (a new env): nflverse's own list, once
        releases = NflverseReleases()
        try:
            teams = await releases.teams()
        finally:
            await releases.close()
    return await ReferenceWorker(db, SnapshotNflverse(directory, teams), season, clock, espn=espn).sync()


@dataclass(frozen=True, slots=True)
class RosterCover:
    """How many players the store holds for each team of a game, in the week the game is played."""

    game: GameId
    away: int
    home: int

    @property
    def complete(self) -> bool:
        return self.away > 0 and self.home > 0


async def roster_cover(db: Database, season: int, now: datetime) -> list[RosterCover]:
    """The games still to be played within a week of [now], each with its two rosters' sizes."""
    out = []
    async with db.transaction() as session:
        for game in await session.games.of_season(season):
            if game.settled or game.kickoff_at > now + AHEAD:
                continue
            away = await session.league.roster(season, game.id.week, game.id.away)
            home = await session.league.roster(season, game.id.week, game.id.home)
            out.append(RosterCover(game.id, len(away), len(home)))
    return sorted(out, key=lambda c: c.game.value)
