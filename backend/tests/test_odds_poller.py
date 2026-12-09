"""The one odds poller (workers/odds_poller.py): the old refresh's schedule (markets/odds_schedule.py), each full read
asking only for the markets the books list, the floors, and the shared feed's reads (sources/odds_feed.py)."""

import asyncio
from datetime import UTC, datetime, timedelta

from quantlay.markets.odds_schedule import OddsPlanner, ReadClock
from quantlay.sources.odds import MARKET_KEYS, player_props, readable
from quantlay.sources.odds_feed import FULL, LINES, OddsRead
from quantlay.workers.base import Clock
from quantlay.workers.odds_poller import OddsPoller

KICKOFF = datetime(2026, 10, 18, 17, 0, tzinfo=UTC)
EVENT = {"id": "ev-1", "home_team": "Atlanta Falcons", "away_team": "Baltimore Ravens",
         "commence_time": KICKOFF.isoformat().replace("+00:00", "Z")}
SCORERS_ONLY = {"h2h", "spreads", "totals", "player_anytime_td", "btts", "made_up_market"}
WITH_PROPS = SCORERS_ONLY | {"player_rush_yds", "player_reception_yds"}


class Moving(Clock):
    def __init__(self, at):
        self.at = at

    def now(self):
        return self.at


class FakeProvider:
    """The Odds API for one event: what each call costs, and every market a call named (a market not listed: 422)."""

    def __init__(self, listed, credits=20_000):
        self.listed, self.credits_left = set(listed), credits
        self.calls = []

    async def events(self):
        self.calls.append(("events",))
        return [EVENT]

    async def event_markets(self, event_id):
        self.calls.append(("listing", event_id))
        self.credits_left -= 1
        return set(self.listed)

    async def event_odds(self, event_id, markets):
        markets = list(markets)
        assert set(markets) <= self.listed, "the provider refuses a market it does not list (HTTP 422)"
        self.calls.append(("odds", event_id, tuple(markets)))
        self.credits_left -= len(markets)
        return [{"key": "draftkings", "markets": [{"key": k} for k in markets]}]

    async def game_lines(self):
        self.calls.append(("lines",))
        self.credits_left -= 3
        return [{**EVENT, "bookmakers": [{"key": "draftkings", "markets": [{"key": "h2h"}]}]}]


class FakeSink:
    def __init__(self):
        self.reads, self.saved = [], {}

    async def publish(self, read):
        self.reads.append(read)

    async def clocks(self, events):
        return {e: self.saved[e] for e in events if e in self.saved}

    async def save(self, clock):
        self.saved[clock.event] = ReadClock.from_json(clock.to_json())


def tick(poller, clock, at):
    clock.at = at
    return asyncio.run(poller.step())


def kinds(provider):
    return [c[0] for c in provider.calls if c[0] != "events"]


def test_a_full_read_asks_only_for_the_listed_markets_the_backend_reads_then_waits_for_its_checkpoints():
    provider, sink, clock = FakeProvider(SCORERS_ONLY), FakeSink(), Moving(None)
    poller = OddsPoller(provider, sink, clock)
    assert tick(poller, clock, KICKOFF - timedelta(hours=30)) == 600
    _, _, asked = provider.calls[-1]
    assert set(asked) == {"h2h", "spreads", "totals", "player_anytime_td"} == set(readable(SCORERS_ONLY))
    assert [r.kind for r in sink.reads] == [FULL]
    held = sink.saved["ev-1"]
    assert (held.full_at, held.listed, held.player_props) == (KICKOFF - timedelta(hours=30), 4, False)
    # nothing is due again until an hour of game lines, or the 24-hour checkpoint
    provider.calls.clear()
    tick(poller, clock, KICKOFF - timedelta(hours=29, minutes=30))
    assert kinds(provider) == []
    tick(poller, clock, KICKOFF - timedelta(hours=28, minutes=59, seconds=30))
    assert kinds(provider) == ["lines"] and sink.reads[-1].kind == LINES
    provider.calls.clear()
    tick(poller, clock, KICKOFF - timedelta(hours=24))
    assert kinds(provider) == ["listing", "odds"]


def test_the_game_lines_every_quarter_hour_within_three_hours_and_nothing_inside_five_minutes():
    provider, sink, clock = FakeProvider(WITH_PROPS), FakeSink(), Moving(None)
    poller = OddsPoller(provider, sink, clock)
    tick(poller, clock, KICKOFF - timedelta(minutes=170))        # first read: in full
    provider.calls.clear()
    tick(poller, clock, KICKOFF - timedelta(minutes=155))
    assert kinds(provider) == ["lines"]
    tick(poller, clock, KICKOFF - timedelta(minutes=75))          # the inactives' checkpoint: in full again
    assert kinds(provider)[-2:] == ["listing", "odds"]
    provider.calls.clear()
    tick(poller, clock, KICKOFF - timedelta(minutes=4))
    assert kinds(provider) == []


def test_a_game_without_player_props_is_listed_every_six_hours_and_read_in_full_once_they_post():
    provider, sink, clock = FakeProvider(SCORERS_ONLY), FakeSink(), Moving(None)
    poller = OddsPoller(provider, sink, clock)
    tick(poller, clock, KICKOFF - timedelta(days=5))
    provider.calls.clear()
    tick(poller, clock, KICKOFF - timedelta(days=5) + timedelta(hours=6))
    assert kinds(provider) == ["listing", "lines"]                 # no props yet: only the listing and the lines
    provider.listed = set(WITH_PROPS)
    provider.calls.clear()
    tick(poller, clock, KICKOFF - timedelta(days=5) + timedelta(hours=12))
    assert kinds(provider)[:2] == ["listing", "odds"]              # posted: the listing just read, then in full
    assert sink.saved["ev-1"].player_props is True and sink.reads[-1].kind == FULL


def test_the_floors_hold_full_reads_first_and_the_game_lines_last():
    provider, sink, clock = FakeProvider(WITH_PROPS, credits=120), FakeSink(), Moving(None)
    poller = OddsPoller(provider, sink, clock, credit_floor=100, lines_floor=10)
    tick(poller, clock, KICKOFF - timedelta(hours=30))
    assert kinds(provider) == [] and sink.reads == []             # about 151 credits would take 120 under 100
    sink.saved["ev-1"] = ReadClock("ev-1", full_at=KICKOFF - timedelta(hours=31), listed=8, player_props=True)
    tick(poller, clock, KICKOFF - timedelta(hours=29))
    assert kinds(provider) == ["lines"]                            # the lines floor lets the game lines through


def test_the_schedule_and_the_feeds_read_round_trip():
    planner = OddsPlanner()
    now = KICKOFF - timedelta(hours=10)
    kickoffs = {"a": KICKOFF, "b": now + timedelta(minutes=3)}
    assert planner.plan(now, kickoffs, {}).full == ("a",)          # b is inside the lead
    read = OddsRead(FULL, EVENT, now, [{"key": "draftkings", "markets": []}])
    again = OddsRead.decode(read.encode())
    assert (again.kind, again.event["id"], again.read_at, again.books) == (FULL, "ev-1", now, read.books)
    assert read.subject == "sources.odds.full.ev-1" and read.message_id.startswith("full-ev-1-")
    assert readable(MARKET_KEYS) == list(MARKET_KEYS) and readable({"made_up"}) == []
    assert not player_props({"player_anytime_td", "player_1st_td_q1", "player_tds_over"})
    assert player_props({"player_rush_yds_alternate"})
