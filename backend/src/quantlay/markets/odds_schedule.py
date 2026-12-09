"""When the books are read, inside the month's credits: the old odds refresh (quantlay scripts/odds_refresh.mjs, owner
2026-09-27 "we need an auto refresh of odds", 2026-09-29 player props), moved here unchanged.

Every tick (ten minutes) decides, for the provider's events ahead:
  - a full read of an event (its listed markets first, about a credit; then every market the books list that this
    backend reads, about a credit a market: 90 to 160 a game) when it has none yet, and again at each checkpoint before
    its kickoff (24 hours; 75 minutes, after the inactives are named) that its last full read predates;
  - the game lines of every event read in full (one call for the slate, three credits) when the oldest is an hour old,
    or a quarter of an hour once any kickoff is within three hours;
  - an event read in full before the books posted its player props is asked every six hours which markets they now
    list (about a credit), and read in full as soon as they list player props;
  - nothing for an event within five minutes of kickoff.
The poller (workers/odds_poller.py) holds full reads at the full floor and the game lines and listings at the lines
floor, and keeps each event's ReadClock in the shared feed (sources/odds_feed.py).
"""

from __future__ import annotations

from dataclasses import dataclass, field
from datetime import datetime, timedelta


@dataclass(frozen=True, slots=True)
class OddsSchedule:
    full_at: tuple[timedelta, ...] = (timedelta(hours=24), timedelta(minutes=75))
    lines_every: timedelta = timedelta(minutes=60)
    lines_near: timedelta = timedelta(minutes=15)
    near: timedelta = timedelta(hours=3)
    lead: timedelta = timedelta(minutes=5)
    probe_every: timedelta = timedelta(hours=6)
    game_cost: int = 150  # a full read's credits when the event's listing is not known yet
    slack: timedelta = timedelta(minutes=1)  # the tick's own period would otherwise skip every other slot
    tick: timedelta = timedelta(minutes=10)


@dataclass(slots=True)
class ReadClock:
    """One event's last reads of the books: the schedule's clock."""

    event: str
    full_at: datetime | None = None
    lines_at: datetime | None = None
    probed_at: datetime | None = None
    listed: int | None = None  # how many markets it asked for at the last full read
    player_props: bool = False  # whether the books listed player props then (touchdown scorers do not count)

    def to_json(self) -> dict:
        def at(t: datetime | None) -> str | None:
            return None if t is None else t.isoformat()

        return dict(
            event=self.event,
            full_at=at(self.full_at),
            lines_at=at(self.lines_at),
            probed_at=at(self.probed_at),
            listed=self.listed,
            player_props=self.player_props,
        )

    @classmethod
    def from_json(cls, value: dict) -> ReadClock:
        def at(t: str | None) -> datetime | None:
            return None if t is None else datetime.fromisoformat(t)

        return cls(
            value["event"],
            at(value.get("full_at")),
            at(value.get("lines_at")),
            at(value.get("probed_at")),
            value.get("listed"),
            bool(value.get("player_props")),
        )


@dataclass(frozen=True, slots=True)
class OddsPlan:
    full: tuple[str, ...] = ()
    lines: tuple[str, ...] = ()
    probe: tuple[str, ...] = ()

    @property
    def empty(self) -> bool:
        return not (self.full or self.lines or self.probe)


@dataclass
class OddsPlanner:
    schedule: OddsSchedule = field(default_factory=OddsSchedule)

    def open_events(self, now: datetime, kickoffs: dict[str, datetime]) -> list[str]:
        """The events more than the lead from kickoff, soonest first."""
        return sorted((e for e, k in kickoffs.items() if k - now > self.schedule.lead), key=lambda e: (kickoffs[e], e))

    def plan(self, now: datetime, kickoffs: dict[str, datetime], clocks: dict[str, ReadClock]) -> OddsPlan:
        s = self.schedule
        open_ = self.open_events(now, kickoffs)
        clock = {e: clocks.get(e) or ReadClock(e) for e in open_}
        full = [e for e in open_ if self._full_due(now, kickoffs[e], clock[e])]
        near = any(kickoffs[e] - now <= s.near for e in open_)
        every = s.lines_near if near else s.lines_every
        read = [e for e in open_ if e not in full and clock[e].full_at is not None]
        never = datetime.min.replace(tzinfo=now.tzinfo)
        oldest = min((clock[e].lines_at or never for e in read), default=None)
        lines = tuple(read) if read and now - oldest >= every - s.slack else ()
        probe = tuple(
            e
            for e in read
            if not clock[e].player_props
            and (clock[e].probed_at is None or now - clock[e].probed_at >= s.probe_every - s.slack)
        )
        return OddsPlan(tuple(full), lines, probe)

    def _full_due(self, now: datetime, kickoff: datetime, clock: ReadClock) -> bool:
        if clock.full_at is None:
            return True
        passed = [kickoff - h for h in self.schedule.full_at if kickoff - h <= now]
        return bool(passed) and clock.full_at < max(passed)

    def cost(self, events: list[str], clocks: dict[str, ReadClock], listed: dict[str, int]) -> int:
        """Full reads' credits: a credit for each listing and about one a market asked for (the listing just read,
        else the last full read's count, else the schedule's default)."""

        def markets(e: str) -> int:
            known = listed.get(e) or (clocks[e].listed if e in clocks else None)
            return known or self.schedule.game_cost

        return sum(1 + markets(e) for e in events)
