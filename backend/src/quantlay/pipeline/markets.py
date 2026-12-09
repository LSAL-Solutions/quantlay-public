"""The stored odds reads applied to one env's store.

The odds worker's own apply (workers/odds.py OddsWorker.apply), run over what the lake holds: each event's newest full
read, then its newest game-lines read if that is newer. It writes only what moved, so a read applied twice changes
nothing, and a read applied before its roster existed is applied again when the roster does: nothing is lost to the
order the data arrived in.
"""

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime

from ..data.database import Database
from ..sources.odds_feed import FULL, LINES, OddsRead
from ..workers.base import Clock
from ..workers.odds import OddsPass, OddsWorker
from .lake import LakeFeed


class NoFeed:
    """The worker follows a feed only in `run`; the pipeline hands it reads."""

    def reads(self):
        raise RuntimeError("the pipeline applies stored reads; it does not follow a feed")


@dataclass(frozen=True, slots=True)
class Applied:
    event: str
    kind: str
    read_at: datetime
    player_markets_read: int  # the player markets the read carried, before any was matched to a player
    report: OddsPass


def player_markets(read: OddsRead) -> int:
    """The player markets a read has prices for (a market key with no outcome is a listing, not props)."""
    return sum(
        1
        for b in read.books
        for m in b.get("markets") or []
        if str(m.get("key", "")).startswith("player_") and m.get("outcomes")
    )


def in_order(reads: dict[str, OddsRead]) -> list[OddsRead]:
    """The reads to apply for one event: the full read, then the game lines if they are newer."""
    full, lines = reads.get(FULL), reads.get(LINES)
    newer = lines is not None and (full is None or lines.read_at > full.read_at)
    return [r for r in (full, lines if newer else None) if r]


async def apply_stored(db: Database, feed: LakeFeed, clock: Clock | None = None) -> list[Applied]:
    worker = OddsWorker(db, NoFeed(), clock)
    out = []
    for event in feed.events():
        for read in in_order(feed.latest(event)):
            report = await worker.apply(read)
            out.append(Applied(event, read.kind, read.read_at, player_markets(read), report))
    return out
