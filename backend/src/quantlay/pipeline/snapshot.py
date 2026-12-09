"""The frozen nflverse snapshot as the league's source.

quantmodel's pipeline freezes the nflverse releases it reads into a snapshot (nflverse_snapshot: schedule, players,
weekly rosters, play-by-play, ...). The store's league is loaded from that same snapshot, so the model and the store
are provably on one version of the data. The rows are the releases' own, so they go through the parsers the CSV
adapter uses (sources/nflverse.py): the values the store gets are the same.
"""

from __future__ import annotations

import math
from datetime import date, datetime
from pathlib import Path

import pyarrow.parquet as pq

from ..ids import PlayerId
from ..league.reference import Player, RosterEntry, Team
from ..sources.nflverse import ScheduledGame, VenueBook, players_of, rosters_of, schedule_of

FILES = ("games.parquet", "players.parquet")


def text(value: object) -> str:
    """A parquet value as the CSV release gives it: '' for a missing one, whole numbers without a decimal point."""
    if value is None:
        return ""
    if isinstance(value, bool):
        return "1" if value else "0"
    if isinstance(value, float):
        if math.isnan(value):
            return ""
        return str(int(value)) if value.is_integer() else repr(value)
    if isinstance(value, datetime):
        return value.isoformat(sep=" ")
    if isinstance(value, date):
        return value.isoformat()
    return str(value)


def rows_of(path: Path) -> list[dict[str, str]]:
    return [{k: text(v) for k, v in row.items()} for row in pq.read_table(path).to_pylist()]


def newest(root: Path, season: int) -> Path:
    """The newest snapshot under [root] that holds everything the league needs (a half-written one is skipped)."""
    needed = (*FILES, f"roster_weekly_{season}.parquet")
    complete = [d for d in sorted(root.glob("*"), reverse=True) if d.is_dir() and all((d / f).exists() for f in needed)]
    if not complete:
        raise FileNotFoundError(f"no complete nflverse snapshot under {root} (needs {', '.join(needed)})")
    return complete[0]


def named(root: Path, season: int, name: str) -> Path:
    """The snapshot [name] under [root], which a chain was started for: it must be whole, never swapped for another."""
    needed = (*FILES, f"roster_weekly_{season}.parquet")
    missing = [f for f in needed if not (root / name / f).exists()]
    if missing:
        raise FileNotFoundError(f"the nflverse snapshot {name} under {root} lacks {', '.join(missing)}")
    return root / name


class SnapshotNflverse:
    """The reference worker's source (sources.nflverse.NflverseSource) over one snapshot directory. The snapshot has no
    teams file (they do not change in a season), so the teams are the ones the store holds."""

    def __init__(self, directory: Path, teams: list[Team], venues: VenueBook | None = None) -> None:
        self._dir, self._teams, self._venues = directory, teams, venues or VenueBook()

    async def teams(self) -> list[Team]:
        return self._teams

    async def schedule(self, season: int) -> list[ScheduledGame]:
        return schedule_of(rows_of(self._dir / "games.parquet"), season, self._venues)

    async def players(self) -> tuple[list[Player], list[tuple[str, PlayerId]]]:
        return players_of(rows_of(self._dir / "players.parquet"))

    async def weekly_rosters(self, season: int) -> list[RosterEntry]:
        return rosters_of(rows_of(self._dir / f"roster_weekly_{season}.parquet"))
