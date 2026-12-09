"""The producer pipeline's plain parts (src/quantlay/pipeline): the snapshot as the league's source, the odds feed on the
lake, the stored reads applied to a store, and the findings. The week-7 failure is the regression: a read that arrives
before its roster is caught, and applied when the roster is."""

import asyncio
import csv
import io
from datetime import timedelta
from pathlib import Path

import pyarrow as pa
import pyarrow.parquet as pq

from engine_document import BIJAN, GAME, LAMAR
from quantlay.data.database import Database
from quantlay.markets.odds_schedule import ReadClock
from quantlay.pipeline.checks import player_props_applied, rosters_cover
from quantlay.pipeline.lake import LakeFeed, MemoryObjects
from quantlay.pipeline.league import roster_cover, sync_league
from quantlay.pipeline.markets import apply_stored, player_markets
from quantlay.pipeline.snapshot import SnapshotNflverse, newest, rows_of
from quantlay.sources.nflverse import VenueBook, players_of, rosters_of, schedule_of
from quantlay.sources.odds_feed import FULL, LINES, OddsRead
from quantlay.workers.odds_poller import OddsPoller
from test_workers import EVENT, KICKOFF, TEAMS, FakeNflverse, FixedClock, books, full_read, reference

AT = KICKOFF - timedelta(hours=8)

GAMES = [
    dict(game_id="2026_04_ATL_BAL", season=2026, week=4, game_type="REG", gameday="2026-10-05", gametime="20:15",
         away_score=17.0, home_score=20.0, stadium="Mercedes-Benz Stadium", stadium_id="ATL00", roof="closed",
         surface="fieldturf", espn="401.0", overtime=0.0),
    dict(game_id=GAME, season=2026, week=5, game_type="REG", gameday="2026-10-11", gametime="20:20",
         away_score=None, home_score=None, stadium="Mercedes-Benz Stadium", stadium_id="ATL00", roof="closed",
         surface="fieldturf", espn="402", overtime=None),
]
PLAYERS = [dict(gsis_id=BIJAN, display_name="Bijan Robinson", position="RB", espn_id=3916387.0),
           dict(gsis_id=LAMAR, display_name="Lamar Jackson", position="QB", espn_id=3916388.0),
           dict(gsis_id=None, display_name="No Gsis Id", position="WR", espn_id=None)]


def roster_rows(*weeks):
    return [dict(season=2026, week=w, team=t, gsis_id=p, status="ACT", position=pos)
            for w in weeks for t, p, pos in (("ATL", BIJAN, "RB"), ("BAL", LAMAR, "QB"))]


def write(directory: Path, name: str, rows: list[dict]) -> None:
    pq.write_table(pa.Table.from_pylist(rows), directory / name)


def snapshot(tmp_path: Path, name="20261022T000000Z", weeks=(4, 5)) -> Path:
    d = tmp_path / name
    d.mkdir()
    write(d, "games.parquet", GAMES)
    write(d, "players.parquet", PLAYERS)
    write(d, "roster_weekly_2026.parquet", roster_rows(*weeks))
    return d


def as_csv(rows: list[dict]) -> list[dict]:
    """The same rows as the CSV release gives them: every value text, a missing one empty, a whole number without a
    decimal point."""
    out = io.StringIO()
    writer = csv.DictWriter(out, fieldnames=list(rows[0]))
    writer.writeheader()
    for row in rows:
        writer.writerow({k: "" if v is None else (int(v) if isinstance(v, float) and v.is_integer() else v)
                         for k, v in row.items()})
    return list(csv.DictReader(io.StringIO(out.getvalue())))


def test_the_snapshot_gives_the_store_what_the_csv_release_would(tmp_path):
    d = snapshot(tmp_path)
    assert schedule_of(rows_of(d / "games.parquet"), 2026, VenueBook()) == schedule_of(as_csv(GAMES), 2026, VenueBook())
    assert players_of(rows_of(d / "players.parquet")) == players_of(as_csv(PLAYERS))
    assert rosters_of(rows_of(d / "roster_weekly_2026.parquet")) == rosters_of(as_csv(roster_rows(4, 5)))
    games = asyncio.run(SnapshotNflverse(d, TEAMS).schedule(2026))
    assert [(g.id.value, g.away_score, g.home_score, g.espn_event, g.overtime) for g in games] == \
        [("2026_04_ATL_BAL", 17, 20, "401", False), (GAME, None, None, "402", False)]


def test_the_newest_complete_snapshot_is_the_one_used(tmp_path):
    snapshot(tmp_path, "20261020T000000Z")
    complete = snapshot(tmp_path, "20261021T000000Z")
    half = tmp_path / "20261022T000000Z"
    half.mkdir()
    write(half, "games.parquet", GAMES)       # still being written: no players, no rosters
    assert newest(tmp_path, 2026) == complete


def test_the_lake_feed_keeps_each_read_and_each_clock():
    feed = LakeFeed(MemoryObjects())
    early, late = full_read(("Over", -115, 64.5), minute=0), full_read(("Over", -120, 64.5), minute=60)
    lines = OddsRead(LINES, EVENT, AT + timedelta(minutes=90), books())

    async def go():
        for read in (early, late, lines):
            await feed.publish(read)
        await feed.save(ReadClock("odds-1", AT, AT, AT, 3, True))
        return await feed.clocks(["odds-1", "odds-2"])
    clocks = asyncio.run(go())
    assert set(clocks) == {"odds-1"} and clocks["odds-1"].player_props and clocks["odds-1"].full_at == AT
    assert feed.events() == ["odds-1"]
    newest_reads = feed.latest("odds-1")
    assert newest_reads[FULL].read_at == late.read_at and newest_reads[LINES].read_at == lines.read_at
    assert feed.prune(AT + timedelta(hours=5)) == 1                                  # only the older full read
    assert feed.latest("odds-1")[FULL].read_at == late.read_at


def test_a_league_loaded_from_the_snapshot_is_what_the_reference_worker_loads(fresh, tmp_path):
    asyncio.run(reference(fresh))                                                    # the store holds its teams
    d = snapshot(tmp_path)

    async def go():
        async with Database(fresh.url("reference_worker")) as db:
            return await sync_league(db, d, 2026, clock=FixedClock(AT))
    report = asyncio.run(go())
    assert (report.games, report.finished, report.roster_weeks) == (2, 0, 2)      # the first game was finished already
    with fresh.connect() as conn:
        assert conn.execute("select status, home_score from league.games order by game_id").fetchall() == \
            [("final", 20), ("scheduled", None)]
        assert conn.execute("select count(*) from league.roster_entries where week = 5").fetchone()[0] == 2
        assert conn.execute("select game_id from league.game_aliases where source = 'espn' and external_id = '402'"
                            ).fetchone() == (GAME,)


class WeekFiveLate(FakeNflverse):
    """nflverse before it posts week 5's rosters: the weeks before it only."""

    async def weekly_rosters(self, season):
        return [e for e in await super().weekly_rosters(season) if e.week < 5]


async def stored(fresh, source, feed, check=None):
    async with Database(fresh.url("reference_worker")) as ref, Database(fresh.url("odds_worker")) as odds:
        from quantlay.workers.reference import ReferenceWorker
        await ReferenceWorker(ref, source, 2026, FixedClock(AT)).sync()
        return await apply_stored(odds, feed, FixedClock(AT)), await roster_cover(ref, 2026, AT)


def test_player_props_read_before_the_roster_are_caught_and_applied_when_it_arrives(fresh):
    """The week-7 failure: the books' player props came first and the week's roster later, so nothing matched and nothing
    said so. The read is kept; the check names it; the roster's arrival makes the same read open its markets."""
    feed = LakeFeed(MemoryObjects())
    asyncio.run(feed.publish(full_read(("Over", -115, 64.5), ("Under", -105, 64.5))))

    before, cover = asyncio.run(stored(fresh, WeekFiveLate(), feed))
    finding = player_props_applied(before)
    assert not finding.ok and finding.detail["games"][0]["game"] == GAME
    assert "no line matched" in finding.detail["games"][0]["why"]
    assert not rosters_cover(cover).ok
    with fresh.connect() as conn:
        assert conn.execute("select count(*) from markets.markets where subject_kind = 'player'").fetchone()[0] == 0
        assert conn.execute("select count(*) from markets.markets where subject_kind <> 'player'").fetchone()[0] > 0

    after, cover = asyncio.run(stored(fresh, FakeNflverse(), feed))                  # week 5's roster is in; the same read
    assert player_props_applied(after).ok and rosters_cover(cover).ok
    with fresh.connect() as conn:
        assert conn.execute("select count(*) from markets.markets where subject_kind = 'player'").fetchone()[0] == 1
        assert conn.execute("select count(*) from markets.quotes q join markets.markets m using (market_id) "
                            "where m.subject_kind = 'player'").fetchone()[0] == 2

    again, _ = asyncio.run(stored(fresh, FakeNflverse(), feed))                      # applying it again moves nothing
    assert [a.report.quotes for a in again] == [0]
    assert all(a.report.markets_opened == 0 for a in again)


def test_a_game_the_store_does_not_hold_is_not_a_finding(fresh):
    feed = LakeFeed(MemoryObjects())
    asyncio.run(feed.publish(OddsRead(FULL, {**EVENT, "id": "odds-9", "home_team": "Chicago Bears"}, AT, books())))
    applied, _ = asyncio.run(stored(fresh, FakeNflverse(), feed))
    assert applied[0].report.game is None and player_props_applied(applied).ok


class FakeOdds:
    """The Odds API as the poller reads it: one event, what the books list for it, and their lines."""

    credits_left = 1_000

    def __init__(self, *rushing):
        self.rushing = rushing or (("Over", -115, 64.5), ("Under", -105, 64.5))
        self.full_reads = 0

    async def events(self):
        return [EVENT]

    async def event_markets(self, event_id):
        return {"h2h", "player_rush_yds"}

    async def event_odds(self, event_id, markets):
        self.full_reads += 1
        return books(*self.rushing)

    async def game_lines(self):
        return [{**EVENT, "bookmakers": books()}]

    async def close(self):
        pass


def test_the_poller_says_what_is_fresh_and_what_is_due_without_reading():
    clock, odds, feed = FixedClock(AT), FakeOdds(), LakeFeed(MemoryObjects())
    poller = OddsPoller(odds, feed, clock)
    assert not asyncio.run(poller.fresh_since(AT - timedelta(hours=1)))             # never read
    assert asyncio.run(poller.due()).full == ("odds-1",) and odds.full_reads == 0   # due, and asking read nothing

    asyncio.run(poller.step(full=True))
    assert odds.full_reads == 1
    assert asyncio.run(poller.fresh_since(AT)) and not asyncio.run(poller.fresh_since(AT + timedelta(minutes=1)))
    assert asyncio.run(poller.due()).empty                                           # just read: nothing is due

    clock.at = AT + timedelta(hours=2)                                               # the game lines are hourly
    plan = asyncio.run(poller.due())
    assert plan.lines == ("odds-1",) and not plan.full and odds.full_reads == 1


def test_a_listing_without_prices_is_not_a_player_market_read():
    assert player_markets(full_read(("Over", -115, 64.5), ("Under", -105, 64.5))) == 1
    assert player_markets(full_read()) == 0                                          # the key listed, nothing priced
