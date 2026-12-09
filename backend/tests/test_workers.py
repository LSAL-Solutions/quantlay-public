"""The workers against a database of their own, each as its own login, with its sources stood in for."""

import asyncio
import hashlib
import json
from datetime import UTC, datetime, timedelta
from pathlib import Path

import pytest

from engine_document import BIJAN, GAME, LAMAR, document, encoded, receipt
from quantlay.data.database import Database
from quantlay.ids import GameId, PlayerId, TeamCode
from quantlay.league.reference import Player, RosterEntry, Team, Venue
from quantlay.league.stat_lines import FinalScore, StatLine
from quantlay.live.espn_state import LiveStateDocument
from quantlay.sources.espn import broadcasts, scoreboard_week
from quantlay.sources.nflverse import ScheduledGame
from quantlay.workers.base import Clock, Events
from quantlay.workers.forecast import TRIES, ForecastWorker
from quantlay.workers.live import LiveWorker
from quantlay.sources.odds_feed import FULL, LINES, OddsRead
from quantlay.workers.odds import OddsWorker
from quantlay.workers.outcome import OutcomeWorker
from quantlay.workers.reference import ReferenceWorker

KICKOFF = datetime(2026, 10, 12, 0, 20, tzinfo=UTC)
VENUE = Venue("mercedes-benz-stadium", "Mercedes-Benz Stadium", "Atlanta, GA", "closed", "fieldturf", 33.755, -84.401,
              "America/New_York")
TEAMS = [Team(TeamCode("ATL"), "Atlanta Falcons", "Falcons", "NFC", "South"),
         Team(TeamCode("BAL"), "Baltimore Ravens", "Ravens", "AFC", "North")]


class FixedClock(Clock):
    def __init__(self, now: datetime) -> None:
        self.at = now

    def now(self) -> datetime:
        return self.at


class FakeNflverse:
    def __init__(self, played_score=None):
        self.played_score = played_score

    async def teams(self):
        return TEAMS

    async def schedule(self, season):
        past = ScheduledGame(GameId("2026_04_ATL_BAL"), "REG", KICKOFF - timedelta(days=7), VENUE, "401", 17, 20, False)
        now = ScheduledGame(GameId(GAME), "REG", KICKOFF, VENUE, "402", *(self.played_score or (None, None)), False)
        return [past, now]

    async def players(self):
        return [Player(PlayerId(BIJAN), "Bijan Robinson", "RB"), Player(PlayerId(LAMAR), "Lamar Jackson", "QB")], \
            [("3916387", PlayerId(BIJAN)), ("3916388", PlayerId(LAMAR))]

    async def weekly_rosters(self, season):
        return [RosterEntry(2026, w, TeamCode(t), PlayerId(p), "ACT", pos) for w in (4, 5)
                for t, p, pos in (("ATL", BIJAN, "RB"), ("BAL", LAMAR, "QB"))]


async def reference(fresh, now=KICKOFF - timedelta(hours=8), played_score=None):
    async with Database(fresh.url("reference_worker")) as db:
        return await ReferenceWorker(db, FakeNflverse(played_score), 2026, FixedClock(now)).sync()


def test_the_reference_worker_loads_the_league(fresh):
    report = asyncio.run(reference(fresh))
    assert (report.games, report.finished, report.roster_weeks) == (2, 1, 2)
    with fresh.connect() as conn:
        assert conn.execute("select status, home_score from league.games order by game_id").fetchall() == \
            [("final", 20), ("scheduled", None)]
        assert conn.execute("select game_id from league.game_aliases where source = 'espn' and external_id = '402'"
                            ).fetchone() == (GAME,)
        assert conn.execute("select player_id from league.player_aliases where external_id = '3916387'").fetchone() == (BIJAN,)
    again = asyncio.run(reference(fresh))
    assert again.finished == 0


class FakeScoreboard:
    """ESPN's scoreboard for the reference worker: what it lists, and each week it was asked for."""

    def __init__(self, payload):
        self.payload, self.asked = payload, []

    async def scoreboard(self, season, week, season_type=2):
        self.asked.append((season, week, season_type))
        return self.payload


def listing(*events):
    return {"events": [{"id": event, "competitions": [{"broadcasts": [{"market": "national", "names": list(names)}]}]}
                       for event, names in events]}


def test_espn_lists_where_a_game_is_on():
    payload = {"events": [
        {"id": "1", "competitions": [{"broadcasts": [{"market": "national", "names": ["ESPN", "ABC", "ESPN"]},
                                                     {"market": "home", "names": ["KCRA"]}]}]},
        {"id": "2", "competitions": [{"broadcasts": [{"market": "away", "names": ["WFLD"]}]}]},
        {"id": "3", "competitions": [{"broadcasts": []}]},
        {"id": "4", "competitions": [{"broadcasts": [{"market": "national", "names": [" ", None]}]}]},
    ]}
    assert broadcasts(payload) == {"1": ("ESPN", "ABC"), "2": ("WFLD",)}
    assert [scoreboard_week(w) for w in (1, 18, 19, 21, 22)] == [(2, 1), (2, 18), (3, 1), (3, 3), (3, 5)]


def test_the_reference_worker_reads_where_the_week_is_on(fresh):
    espn = FakeScoreboard(listing(("402", ("Prime Video",)), ("999", ("CBS",))))

    async def load(times):
        async with Database(fresh.url("reference_worker")) as db:
            worker = ReferenceWorker(db, FakeNflverse(), 2026, FixedClock(KICKOFF - timedelta(hours=8)), espn=espn)
            return [(await worker.sync()).broadcasts for _ in range(times)]

    # The week the schedule is on is the game's (the week before it is final); an event the league doesn't know is
    # left out, and the same networks again write nothing.
    assert asyncio.run(load(2)) == [1, 0]
    assert espn.asked[0] == (2026, GameId(GAME).week, 2)
    with fresh.connect() as conn:
        networks = "select networks from api.games where game_id = %s"
        assert conn.execute(networks, (GAME,)).fetchone() == (["Prime Video"],)
        assert conn.execute(networks, ("2026_04_ATL_BAL",)).fetchone() == ([],)
    espn.payload = listing(("402", ("ESPN", "ABC")))
    assert asyncio.run(load(1)) == [1]
    with fresh.connect() as conn:
        assert conn.execute(networks, (GAME,)).fetchone() == (["ESPN", "ABC"],)


def quote_line(fresh, line=64.5):
    """A book's over/under on Bijan's rushing yards, as the odds worker would have written it."""
    with fresh.connect() as conn:
        conn.execute("insert into markets.sportsbooks values ('draftkings', 'DraftKings') on conflict do nothing")
        market = conn.execute("""insert into markets.markets (market_id, game_id, subject_kind, player_id, target, horizon,
                                  comparator, settlement) values (shared.uuid_v7(), %s, 'player', %s, 'rushing_yards',
                                  'full_game', 'over', 'push_at_line')
                                 on conflict (game_id, subject_key, target, horizon, comparator, settlement)
                                 do update set status = markets.status returning market_id""", (GAME, BIJAN)).fetchone()[0]
        for side, price in (("yes", -115), ("no", -105)):
            conn.execute("""insert into markets.quotes (quote_id, market_id, book_id, line, side, price, main, status, quoted_at)
                            values (shared.uuid_v7(), %s, 'draftkings', %s, %s, %s, true, 'active', now())""",
                         (market, line, side, price))
        return market


def hand_over(fresh, doc, source=None):
    raw = encoded(doc)
    with fresh.connect("tensorlens_engine") as conn:
        return conn.execute("select forecasting.receive_engine_completion(%s, %s::jsonb, %s::jsonb)",
                            (raw.decode(), json.dumps(receipt(raw)), json.dumps(source) if source else None)).fetchone()[0]


async def drain(fresh):
    async with Database(fresh.url("forecast_worker")) as db:
        return await ForecastWorker(db).drain()


def test_the_forecast_worker_publishes_what_the_engine_hands_over(fresh):
    asyncio.run(reference(fresh))
    market = quote_line(fresh)
    assert hand_over(fresh, document())["status"] == "received"
    assert hand_over(fresh, document())["status"] == "duplicate"
    assert asyncio.run(drain(fresh)) == 1
    with fresh.connect() as conn:
        forecast, = conn.execute("select forecast_id from forecasting.forecast_selections where kind = 'pregame'").fetchone()
        assert conn.execute("select count(*) from forecasting.forecast_summaries where forecast_id = %s",
                            (forecast,)).fetchone()[0] == 7
        assert conn.execute("select count(*) from forecasting.line_readouts where forecast_id = %s and market_id = %s",
                            (forecast, market)).fetchone()[0] == 1
        assert conn.execute("select native is null, forecast_id = %s from forecasting.engine_completions",
                            (forecast,)).fetchone() == (True, True)
        request = conn.execute("select event from reports.research_requests").fetchone()[0]
        assert request["checkpoint"] == "pregame"
        assert request["input"]["path"] == f"research_inputs?sha256=eq.{request['input']['sha256']}&select=raw"
        stored = conn.execute("select document from api.research_inputs").fetchone()[0]
        assert conn.execute("select prediction_digest from api.forecasts where forecast_id = %s",
                            (forecast,)).fetchone() == ("a" * 64,)
        assert conn.execute("select team_id, name from api.forecast_players where forecast_id = %s and player_id = %s",
                            (forecast, BIJAN)).fetchone() == ("ATL", "Bijan Robinson")
        raw, digest = conn.execute("select raw, sha256 from api.research_inputs").fetchone()
        assert hashlib.sha256(raw.encode()).hexdigest() == digest == request["input"]["sha256"]
        assert stored["mainLines"][0]["line"] == 64.5 and stored["forecast"]["forecastId"] == str(forecast)
        # the receipt's population, as the input names the TensorStore run the report's research reads
        assert stored["population"] == {"sha256": "f" * 64, "tensors": f"/tensors/games/{GAME}/populations/{'f' * 64}"}
        assert conn.execute("select provenance -> 'population' from forecasting.forecasts where forecast_id = %s",
                            (forecast,)).fetchone()[0] == {"sha256": "f" * 64, "header_sha256": "9" * 64}
    # a line a ticket names later is read out by the current forecast at once
    with fresh.connect() as conn:
        conn.execute("insert into markets.tracked_lines values (%s, 80.5)", (market,))

    async def read_out():
        async with Database(fresh.url("forecast_worker")) as db:
            return await ForecastWorker(db).read_out(GameId(GAME))
    assert asyncio.run(read_out()) == 1


def insights(team="ATL"):
    """The Teams tab as the old reading built it (reading.edges_and_teams), in the engine document's section."""
    return dict(
        team_volumes=[dict(team=team, plays=58.8, pass_per100=59, carries=24.2, targets=37.5, qb_starter="Kirk Cousins",
                           qb_td_rate=1.042, head_coach="Raheem Morris", offensive_coordinator="Zac Robinson",
                           defensive_coordinator="Jimmy Lake",
                           opponent_defense=dict(games=4, rush_allowed=112.5, rush_rank=17, pass_allowed=201.0,
                                                 pass_rank=9)),
                      dict(team="BAL", plays=61.0, pass_per100=52, carries=29.0, targets=31.0)],
        team_rates=[dict(team=team, rate_key="tdPer100Drives", tonight=32.5, league=21.5),
                    dict(team=team, rate_key="sacksPer100", tonight=2.76, league=4.05)],
        watch_items=[dict(team=team, item_key="run_volume", name="Run volume", unit="expected carries", threshold=24.3,
                          value=24.2, past=False),
                     dict(team=team, item_key="pass_volume", name="Pass volume", unit="expected targets",
                          threshold=33.4, value=37.5, past=True)],
        scripts=[dict(key="away_lead_half", name="BAL lead at half", share=31, home_win=12, away_win=86, home_final=17.0,
                      away_final=27.0),
                 dict(key="close_half", name="Close at half", share=40, home_win=52, away_win=46, home_final=23.0,
                      away_final=21.0)],
        tipping_points=[dict(key="atl_score_first", label="Atlanta score first", share=54, home_win=60, away_win=39)],
        edges=[dict(key="quarterbacks", name="Quarterbacks", side="ATL", strength=0.42, text="Both starters are at "
                    "their usual level.", matters="Most with backups", rho=0.26),
               dict(key="refs", name="Penalties and refs", side="waiting", strength=0.0,
                    text="Tonight's crew is not in the data before the game.", matters="A little")],
        featured_props=[dict(player_id=BIJAN, target="rushing_yards"), dict(player_id=LAMAR, target="passing_yards")])


def test_an_engines_insights_fill_the_teams_tab_beside_its_forecast(fresh):
    """The old reading's Teams tab from the engine's insights section (owner 2026-10-14: what worked before)."""
    asyncio.run(reference(fresh))
    hand_over(fresh, document("1" * 64) | dict(insights=insights()))
    assert asyncio.run(drain(fresh)) == 1
    with fresh.connect() as conn:
        assert conn.execute("""select team_id, plays, pass_per100, qb_starter, head_coach, opponent_rush_rank
                               from api.insight_team_volumes order by team_id""").fetchall() == [
            ("ATL", pytest.approx(58.8), 59, "Kirk Cousins", "Raheem Morris", 17),
            ("BAL", pytest.approx(61.0), 52, None, None, None)]
        assert conn.execute("select rate_key, tonight, league from api.insight_team_rates order by rate_key"
                            ).fetchall() == [("sacksPer100", pytest.approx(2.76), pytest.approx(4.05)),
                                             ("tdPer100Drives", pytest.approx(32.5), pytest.approx(21.5))]
        assert conn.execute("select item_key, ordinal, past from api.insight_watch_items order by ordinal").fetchall() == \
            [("run_volume", 0, False), ("pass_volume", 1, True)]
        assert conn.execute("select script_key, ordinal, share, home_win, away_final from api.insight_scripts "
                            "order by ordinal").fetchall() == [("away_lead_half", 0, 31, 12, pytest.approx(27.0)),
                                                               ("close_half", 1, 40, 52, pytest.approx(21.0))]
        assert conn.execute("select tipping_key, label, share, home_win from api.insight_tipping_points").fetchall() == \
            [("atl_score_first", "Atlanta score first", 54, 60)]
        assert conn.execute("select edge_key, ordinal, side, strength from api.insight_edges order by ordinal"
                            ).fetchall() == [("quarterbacks", 0, "ATL", pytest.approx(0.42)), ("refs", 1, "waiting", 0.0)]
        assert conn.execute("select ordinal, player_id, target from api.insight_featured_props order by ordinal"
                            ).fetchall() == [(0, BIJAN, "rushing_yards"), (1, LAMAR, "passing_yards")]


OLD_RINGS = json.loads((Path(__file__).parent / "fixtures" / "old_reading_matchup_rings_2026_04_NE_BUF.json").read_text())


def test_where_the_points_come_from_lands_as_the_old_reading_had_it(fresh):
    """The old reading's matchupRings block (its NE @ BUF one, teams renamed for this game) in the insights section:
    the block, both directions, their rings and each ring's measures, in the slots the app reads."""
    asyncio.run(reference(fresh))
    hand_over(fresh, document("4" * 64) | dict(insights=dict(matchup_rings=OLD_RINGS)))
    assert asyncio.run(drain(fresh)) == 1
    with fresh.connect() as conn:
        assert conn.execute("select provisional, through_season, through_weeks, cardinality(summary) "
                            "from api.insight_matchups").fetchone() == (True, 2026, [1, 2, 3], len(OLD_RINGS["summary"]))
        directions = conn.execute("select offence_team_id, defence_team_id, total_pts from api.insight_matchup_directions "
                                  "order by offence_team_id").fetchall()
        assert directions == sorted((d["offence"], d["defence"], pytest.approx(d["totalPts"]))
                                    for d in OLD_RINGS["directions"])
        rings = sum(len(d["rings"]) for d in OLD_RINGS["directions"])
        measures = sum(len(r["measures"]) for d in OLD_RINGS["directions"] for r in d["rings"])
        assert conn.execute("select count(*) from api.insight_matchup_rings").fetchone()[0] == rings
        assert conn.execute("select count(*) from api.insight_matchup_measures").fetchone()[0] == measures
        first = OLD_RINGS["directions"][0]["rings"][0]
        assert conn.execute("""select label, offence_pts, pts, untracked from api.insight_matchup_rings
                               where offence_team_id = %s and ring = %s""",
                            (OLD_RINGS["directions"][0]["offence"], first["ring"])).fetchone() == \
            (first["label"], pytest.approx(first["offencePts"]), pytest.approx(first["pts"]),
             pytest.approx(first["untracked"]))


def test_a_ring_whose_parts_do_not_add_up_is_left_out(fresh):
    asyncio.run(reference(fresh))
    broken = json.loads(json.dumps(OLD_RINGS))
    broken["directions"][0]["rings"][0]["pts"] += 1
    hand_over(fresh, document("5" * 64) | dict(insights=dict(matchup_rings=broken)))
    assert asyncio.run(drain(fresh)) == 1
    with fresh.connect() as conn:
        assert conn.execute("select count(*) from forecasting.insight_matchups").fetchone()[0] == 0
        assert conn.execute("select count(*) from forecasting.forecasts").fetchone()[0] == 1


def test_insights_the_slots_refuse_are_left_out_and_the_forecast_stands(fresh):
    asyncio.run(reference(fresh))
    hand_over(fresh, document("2" * 64) | dict(insights=insights(team="KC")))
    shouting = insights()
    shouting["tipping_points"][0]["key"] = "ATL_score_first"              # the old reading's key, not lower snake case
    hand_over(fresh, document("3" * 64) | dict(insights=shouting))
    assert asyncio.run(drain(fresh)) == 2
    with fresh.connect() as conn:
        assert conn.execute("select count(*) from forecasting.forecasts").fetchone()[0] == 2
        assert conn.execute("select count(*) from forecasting.insight_team_volumes").fetchone()[0] == 0
        assert conn.execute("select count(*) from forecasting.insight_tipping_points").fetchone()[0] == 0
def counted(doc, row_id, *pairs):
    """Give one engine row its count: the share of the engine's simulated games at each value."""
    row = next(r for r in doc["distribution"]["rows"] if r["id"] == row_id)
    row["counts"] = [dict(value=v, share=s) for v, s in pairs]


def test_a_counted_distribution_reads_its_chances_from_the_engines_count(fresh):
    """An engine that simulates hands over its count; the summaries and every line chance read from it exactly,
    before and after the round trip through the database (owner 2026-10-14: the old site counted the paths)."""
    asyncio.run(reference(fresh))
    market = quote_line(fresh)
    doc = document("c" * 64)
    counted(doc, "T:ATL|team_margin|q1", (-7, .2), (-3, .15), (0, .3), (3, .15), (7, .2))
    counted(doc, "T:BAL|team_margin|q1", (-7, .2), (-3, .15), (0, .3), (3, .15), (7, .2))
    counted(doc, f"G:ATL:person:{BIJAN}|rushing_yards|fullGame",
            (40, .1), (60, .2), (64, .25), (65, .15), (90, .2), (120, .1))
    hand_over(fresh, doc)
    assert asyncio.run(drain(fresh)) == 1
    method = "engine_value_counts_v1"
    with fresh.connect() as conn:
        forecast, = conn.execute("select forecast_id from forecasting.forecast_selections where kind = 'pregame'"
                                 ).fetchone()
        summary = """select (home_win).point, (away_win).point, (tie).point, (tie).method
                     from forecasting.forecast_summaries where forecast_id = %s and horizon = %s"""
        assert conn.execute(summary, (forecast, "q1")).fetchone() == \
            (pytest.approx(.35), pytest.approx(.35), pytest.approx(.3), method)
        # a horizon without a count reads its quantiles as before
        assert conn.execute(summary, (forecast, "full_game")).fetchone()[3] == "linear_quantile_cdf_with_lattice_midpoints_v1"
        assert conn.execute("""select (yes).point, (yes).method, (no).point, (no).method, (push).method
                               from forecasting.line_readouts where forecast_id = %s and market_id = %s""",
                            (forecast, market)).fetchone() == \
            (pytest.approx(.45), method, pytest.approx(.55), method, "declared_stat_lattice")
        assert conn.execute("""select count_values, count_shares from forecasting.distributions
                               where forecast_id = %s and player_id = %s and target = 'rushing_yards'
                                 and horizon = 'full_game'""", (forecast, BIJAN)).fetchone() == \
            ([40, 60, 64, 65, 90, 120], [.1, .2, .25, .15, .2, .1])
        assert conn.execute("select count(*) from forecasting.distributions where forecast_id = %s "
                            "and count_values is not null", (forecast,)).fetchone()[0] == 3
        # the old reading's dots from the count (40 games here): the player's, and the quarter's margin strip
        dots, = conn.execute("""select dots from api.distributions where forecast_id = %s and player_id = %s
                                and target = 'rushing_yards' and horizon = 'full_game'""", (forecast, BIJAN)).fetchone()
        assert len(dots) == 20 and dots[0] == 40 and dots[-1] == 120 and dots == sorted(dots)
        total, margin = conn.execute("select total_dots, margin_dots from api.forecast_summaries "
                                     "where forecast_id = %s and horizon = 'q1'", (forecast,)).fetchone()
        assert total is None and len(margin) == 20 and margin[0] == -7 and margin[-1] == 7
        conn.execute("insert into markets.tracked_lines values (%s, 80.5)", (market,))

    # a line named later is read out by the forecast reloaded from the database, from the same count
    async def read_out():
        async with Database(fresh.url("forecast_worker")) as db:
            return await ForecastWorker(db).read_out(GameId(GAME))
    assert asyncio.run(read_out()) == 1
    with fresh.connect() as conn:
        assert conn.execute("""select (yes).point, (yes).method from forecasting.line_readouts
                               where forecast_id = %s and market_id = %s and line = 80.5""",
                            (forecast, market)).fetchone() == (pytest.approx(.3), method)


def test_a_count_is_refused_unless_it_is_whole(fresh):
    """A count whose shares do not sum to one, or whose values repeat, is the engine's mistake: the completion is
    refused with why, and nothing is published."""
    asyncio.run(reference(fresh))
    doc = document("e" * 64)
    counted(doc, "T:ATL|team_margin|q1", (-3, .5), (3, .4))
    hand_over(fresh, doc)
    assert asyncio.run(drain(fresh)) == 0
    with fresh.connect() as conn:
        refusal, = conn.execute("select refusal from forecasting.engine_completions").fetchone()
        assert "sum to one" in refusal
        assert conn.execute("select count(*) from forecasting.forecasts").fetchone()[0] == 0


def test_a_forecast_too_late_is_refused_with_why(fresh):
    asyncio.run(reference(fresh))
    with fresh.connect() as conn:
        conn.execute("update league.games set status = 'in_progress', away_score = 0, home_score = 0 where game_id = %s",
                     (GAME,))
    hand_over(fresh, document("d" * 64))
    assert asyncio.run(drain(fresh)) == 0
    with fresh.connect() as conn:
        refusal, forecast = conn.execute("select refusal, forecast_id from forecasting.engine_completions").fetchone()
        assert "too late" in refusal and forecast is None
        assert conn.execute("select count(*) from forecasting.forecasts").fetchone()[0] == 0


EVENT = {"id": "odds-1", "home_team": "Atlanta Falcons", "away_team": "Baltimore Ravens",
         "commence_time": KICKOFF.isoformat().replace("+00:00", "Z")}


def books(*rushing, moneyline=(-180, 150)):
    stamp = "2026-10-11T18:00:00Z"
    return [{"key": "draftkings", "title": "DraftKings", "markets": [
        {"key": "h2h", "last_update": stamp, "outcomes": [{"name": "Atlanta Falcons", "price": moneyline[0]},
                                                           {"name": "Baltimore Ravens", "price": moneyline[1]}]},
        {"key": "player_rush_yds", "last_update": stamp, "outcomes": [
            {"name": side, "description": "Bijan Robinson", "price": price, "point": line} for side, price, line in rushing]}]}]


def full_read(*rushing, minute=0):
    return OddsRead(FULL, EVENT, KICKOFF - timedelta(hours=8) + timedelta(minutes=minute), books(*rushing))


class FakeFeed:
    """The shared odds feed as one env follows it: the reads it was given, in order, each acked once written."""

    def __init__(self, reads):
        self.pending, self.acked = list(reads), []

    async def reads(self):
        while self.pending:
            read = self.pending.pop(0)

            async def ack(read=read):
                self.acked.append(read)
            yield read, ack
        await asyncio.Event().wait()  # the feed stays open


def test_the_odds_worker_writes_what_moved_and_closes_at_kickoff(fresh):
    asyncio.run(reference(fresh))

    async def reads():
        async with Database(fresh.url("odds_worker")) as db:
            worker = OddsWorker(db, FakeFeed([]), FixedClock(KICKOFF - timedelta(hours=8)))
            await worker.apply(full_read(("Over", -115, 64.5), ("Under", -105, 64.5)))
            first = await count_quotes(fresh)
            await worker.apply(full_read(("Over", -115, 64.5), ("Under", -105, 64.5), minute=60))   # nothing moved
            same = await count_quotes(fresh)
            await worker.apply(full_read(("Over", -120, 64.5), minute=75))  # the over moved, the under came down
            moved = await count_quotes(fresh)
            # the slate's game lines: the moneyline moves; the player's lines are not this read's to withdraw
            moneyline = [{**book, "markets": book["markets"][:1]} for book in books(moneyline=(-200, 170))]
            await worker.apply(OddsRead(LINES, EVENT, KICKOFF - timedelta(hours=6), moneyline))
            lines = await count_quotes(fresh)
            await worker.game_moved(GameId(GAME), "in_progress")
            return first, same, moved, lines
    first, same, moved, lines = asyncio.run(reads())
    assert (first, same, moved, lines) == (4, 4, 6, 8)
    with fresh.connect() as conn:
        assert {r[0] for r in conn.execute("select status from markets.markets")} == {"closed"}
        assert conn.execute("select status from markets.current_quotes where side = 'no' and line = 64.5").fetchone() == \
            ("withdrawn",)
        assert conn.execute("select status, price from markets.current_quotes where side = 'yes' and line = 64.5"
                            ).fetchone() == ("active", -120)


def test_the_odds_worker_follows_the_feed_in_order_and_skips_what_it_cannot_read(fresh):
    asyncio.run(reference(fresh))
    other = OddsRead(FULL, {**EVENT, "id": "odds-2", "home_team": "Chicago Bears"}, KICKOFF, books())
    feed = FakeFeed([None, other, full_read(("Over", -115, 64.5), ("Under", -105, 64.5))])

    async def follow():
        async with Database(fresh.url("odds_worker")) as db:
            stop = asyncio.Event()
            worker = OddsWorker(db, feed, FixedClock(KICKOFF - timedelta(hours=8)))
            following = asyncio.create_task(worker.follow(stop))
            while len(feed.acked) < 3:
                await asyncio.sleep(0.05)
            stop.set()
            await following
    asyncio.run(follow())
    assert [r and r.event["id"] for r in feed.acked] == [None, "odds-2", "odds-1"]   # a game this env lacks: no write
    assert asyncio.run(count_quotes(fresh)) == 4


async def count_quotes(fresh):
    with fresh.connect() as conn:
        return conn.execute("select count(*) from markets.quotes").fetchone()[0]


class FakeEspn:
    """ESPN for one game: each poll serves the next (plays, summary) it was given."""

    def __init__(self, polls, final_summary=None):
        self.polls, self.final_summary = list(polls), final_summary

    async def core_plays(self, event):
        return self.polls[0][0]

    async def summary(self, event):
        plays, summary = self.polls.pop(0) if len(self.polls) > 1 else self.polls[0]
        return summary if summary is not None else self.final_summary


def play(seq, period, clock, home, away, team, down=None, distance=None, ytez=None, kind="5"):
    return dict(id=str(seq), sequenceNumber=str(seq), type=dict(id=kind, text="play"), text=f"play {seq}",
                shortText=f"play {seq}", period=dict(number=period), clock=dict(value=clock), homeScore=home,
                awayScore=away, start=dict(down=down, distance=distance, yardsToEndzone=ytez,
                                           team={"$ref": f"http://x/teams/{team}?lang=en"}))


def summary(status="STATUS_IN_PROGRESS", score=("0", "0"), lines=None):
    competitors = [dict(homeAway="home", team=dict(id="1", abbreviation="ATL"), score=score[0], timeoutsUsed=0),
                   dict(homeAway="away", team=dict(id="33", abbreviation="BAL"), score=score[1], timeoutsUsed=0)]
    if lines:
        for c, line in zip(competitors, lines, strict=True):
            c["linescores"] = [{"displayValue": str(v)} for v in line]
    return dict(header=dict(competitions=[dict(status=dict(type=dict(name=status)), competitors=competitors)]),
                boxscore=dict(players=[{"team": {"abbreviation": "ATL"}, "statistics": [
                    {"name": "rushing", "labels": ["CAR", "YDS", "AVG", "TD", "LONG"],
                     "athletes": [{"athlete": {"id": "3916387"}, "stats": ["18", "83", "4.6", "1", "21"]}]}]}]),
                drives={}, scoringPlays=[])


class Lane:
    def __init__(self):
        self.seen: list[LiveStateDocument] = []

    async def observe(self, document):
        self.seen.append(document)


def test_the_live_worker_follows_a_game_to_its_final(fresh):
    asyncio.run(reference(fresh))
    plays = [play(1, 1, 900, 0, 0, "33", kind="53"), play(2, 1, 880, 0, 0, "1", 1, 10, 75)]
    lane = Lane()
    espn = FakeEspn([(plays, summary()), (plays, summary()),
                     (plays + [play(3, 4, 0, 27, 24, "1", kind="66")], summary("STATUS_FINAL", ("27", "24"),
                                                                                 [(10, 7, 3, 7), (7, 3, 7, 7)]))])

    async def follow():
        async with Database(fresh.url("live_worker")) as db:
            worker = LiveWorker(db, espn, lane, FixedClock(KICKOFF + timedelta(minutes=5)), pace=0)
            await worker.step()
            await worker.step()                                  # nothing moved: no state
            await worker.step()
    asyncio.run(follow())
    with fresh.connect() as conn:
        assert conn.execute("select status, home_score, away_score from league.games where game_id = %s",
                            (GAME,)).fetchone() == ("final", 27, 24)
        states = conn.execute("select revision, phase, state_sha256 from league.game_states order by revision").fetchall()
    assert [(r, p) for r, p, _ in states] == [(2, "in_play"), (3, "final")]
    assert [d.revision for d in lane.seen] == [2, 3] and states[0][2] == lane.seen[0].sha256
    assert lane.seen[-1].state["phase"] == "final"


def test_espns_second_copy_of_the_first_quarters_end_is_not_halftime(fresh):
    # 2026-10-18 ARI@LAR: after END QUARTER 1 (End Period, period 1) ESPN filed another END QUARTER 1, typed End of
    # Half, in period 2. Read as it stood, the game was at halftime 32 minutes in, the end of the first quarter asked
    # for the half's report, and the first quarter's was never asked for.
    asyncio.run(reference(fresh))
    first = [play(1, 1, 900, 0, 0, "33", kind="53"), play(2, 1, 880, 0, 0, "1", 1, 10, 75),
             play(3, 1, 17, 0, 0, "1", 2, 4, 60)]
    ends = [play(4, 1, 0, 0, 0, "1", kind="2"), play(5, 2, 0, 0, 0, "1", kind="65")]
    second = [play(6, 2, 900, 0, 0, "1", 3, 2, 58)]
    espn = FakeEspn([(first, summary()), (first + ends, summary()), (first + ends + second, summary())])

    async def follow():
        async with Database(fresh.url("live_worker")) as db:
            worker = LiveWorker(db, espn, Lane(), FixedClock(KICKOFF + timedelta(minutes=32)), pace=0)
            for _ in range(3):
                await worker.step()
    asyncio.run(follow())
    with fresh.connect() as conn:
        states = conn.execute("select phase::text, period, seconds_remaining, event from league.game_states "
                              "order by revision").fetchall()
    assert states[1] == ("end_of_period", 1, 0, "quarter")      # the end of the first quarter: q1's checkpoint
    assert states[2][:2] == ("in_play", 2)
    assert "halftime" not in {phase for phase, *_ in states} | {event for *_, event in states}


class FakeOfficial:
    async def finals(self, season):
        return {GameId(GAME): FinalScore(24, 27, False)}

    async def week_stats(self, season):
        return {GameId(GAME): {PlayerId(BIJAN): StatLine(carries=18, rushing_yards=85, rushing_tds=1, receptions=2,
                                                         receiving_yards=11, receiving_tds=0)}}

    async def played(self, season):
        return {GameId(GAME): {PlayerId(BIJAN)}}


def test_outcomes_come_provisional_then_official_and_settle(fresh):
    asyncio.run(reference(fresh))
    market = quote_line(fresh)
    lamar = None
    with fresh.connect() as conn:
        lamar = conn.execute("""insert into markets.markets (market_id, game_id, subject_kind, player_id, target, horizon,
                                 comparator, settlement) values (shared.uuid_v7(), %s, 'player', %s, 'passing_yards',
                                 'full_game', 'over', 'push_at_line') returning market_id""", (GAME, LAMAR)).fetchone()[0]
        conn.execute("update league.games set status = 'in_progress', away_score = 0, home_score = 0 where game_id = %s",
                     (GAME,))
        conn.execute("update markets.markets set status = 'closed'")
        conn.execute("""update league.games set status = 'final', away_score = 24, home_score = 27,
                        away_periods = '{7,3,7,7}', home_periods = '{10,7,3,7}' where game_id = %s""", (GAME,))
    final = summary("STATUS_FINAL", ("27", "24"), [(10, 7, 3, 7), (7, 3, 7, 7)])

    async def run():
        async with Database(fresh.url("outcome_worker")) as db:
            worker = OutcomeWorker(db, FakeEspn([([], final)]), FakeOfficial(), FixedClock(KICKOFF + timedelta(days=1)))
            await worker.provisional(GameId(GAME))
            await worker.officialize()
    asyncio.run(run())
    with fresh.connect() as conn:
        assert conn.execute("""select value, status from league.outcomes where player_id = %s and target = 'rushing_yards'""",
                            (BIJAN,)).fetchone() == (85.0, "official")
        assert conn.execute("""select value from league.outcomes where team_id = 'ATL' and target = 'team_points'
                               and horizon = 'first_half'""").fetchone() == (17.0,)
        statuses = dict(conn.execute("select market_id, status from markets.markets").fetchall())
        assert (statuses[market], statuses[lamar]) == ("settled", "void")
        assert conn.execute("select result::text from api.line_settlements where market_id = %s", (market,)).fetchone() == \
            ("yes",)


def test_a_completion_that_keeps_failing_is_set_aside_with_its_bytes(fresh):
    asyncio.run(reference(fresh))
    hand_over(fresh, document("e" * 64))
    with fresh.connect() as conn:
        conn.execute("update forecasting.engine_completions set attempts = %s", (TRIES,))
    assert asyncio.run(drain(fresh)) == 0
    with fresh.connect() as conn:
        refusal, kept = conn.execute("select refusal, native is not null from forecasting.engine_completions").fetchone()
        assert refusal.startswith("set aside") and kept
        conn.execute("select forecasting.retry_completion(completion_id) from forecasting.engine_completions")
    assert asyncio.run(drain(fresh)) == 1


def test_a_live_state_the_lane_refused_is_handed_over_again_after_the_final(fresh):
    asyncio.run(reference(fresh))

    class Flaky(Lane):
        def __init__(self):
            super().__init__()
            self.down = True

        async def observe(self, document):
            if self.down:
                raise ConnectionError("the lane is down")
            await super().observe(document)

    plays = [play(1, 1, 900, 0, 0, "33", kind="53"), play(2, 1, 880, 0, 0, "1", 1, 10, 75)]
    final = (plays + [play(3, 4, 0, 27, 24, "1", kind="66")],
             summary("STATUS_FINAL", ("27", "24"), [(10, 7, 3, 7), (7, 3, 7, 7)]))
    lane = Flaky()

    async def follow():
        async with Database(fresh.url("live_worker")) as db:
            worker = LiveWorker(db, FakeEspn([(plays, summary()), final]), lane,
                                FixedClock(KICKOFF + timedelta(minutes=5)), pace=0)
            await worker.step()                 # written, not taken
            first = len(worker._followed[GameId(GAME)].unhanded)
            await worker.step()                 # nothing newer goes ahead of it
            lane.down = False
            await worker.step()                 # taken, then the final state is written and taken
            await worker.step()                 # the final game is no longer followed
            return first, worker._followed
    first, followed = asyncio.run(follow())
    assert first == 1 and [d.revision for d in lane.seen] == [2, 3] and not followed
    with fresh.connect() as conn:
        shas = [r[0] for r in conn.execute("select state_sha256 from league.game_states order by revision")]
    assert shas == [d.sha256 for d in lane.seen]   # the same bytes the database recorded


def test_missed_kickoffs_and_finals_are_caught_up(fresh):
    asyncio.run(reference(fresh))
    market = quote_line(fresh)
    with fresh.connect() as conn:
        conn.execute("update league.games set status = 'in_progress', away_score = 0, home_score = 0 where game_id = %s",
                     (GAME,))
        conn.execute("update league.games set status = 'final', away_score = 24, home_score = 27 where game_id = %s",
                     (GAME,))
    final = summary("STATUS_FINAL", ("27", "24"), [(10, 7, 3, 7), (7, 3, 7, 7)])

    async def catch_up():
        async with Database(fresh.url("odds_worker")) as db:
            closed = await OddsWorker(db, FakeFeed([]), FixedClock(KICKOFF + timedelta(days=1))).close_started()
        async with Database(fresh.url("outcome_worker")) as db:
            worker = OutcomeWorker(db, FakeEspn([([], final)]), FakeOfficial(), FixedClock(KICKOFF + timedelta(days=1)))
            return closed, await worker.catch_up(), await worker.catch_up()
    assert asyncio.run(catch_up()) == (1, 2, 0)   # this final and last week's, which the reference finished
    with fresh.connect() as conn:
        assert conn.execute("select status from markets.markets where market_id = %s", (market,)).fetchone() == ("closed",)
        assert conn.execute("""select value, status from league.outcomes where subject_kind = 'game'
                               and target = 'total_points' and horizon = 'full_game'""").fetchone() == (51.0, "provisional")


def test_game_markets_settle_from_the_official_final_without_periods(fresh):
    asyncio.run(reference(fresh))
    with fresh.connect() as conn:
        total = conn.execute("""insert into markets.markets (market_id, game_id, subject_kind, target, horizon, comparator,
                                 settlement) values (shared.uuid_v7(), %s, 'game', 'total_points', 'full_game', 'over',
                                 'push_at_line') returning market_id""", (GAME,)).fetchone()[0]
        conn.execute("update league.games set status = 'in_progress', away_score = 0, home_score = 0 where game_id = %s",
                     (GAME,))
        conn.execute("update league.games set status = 'final', away_score = 24, home_score = 27 where game_id = %s",
                     (GAME,))

    class NoEspn(FakeEspn):
        async def summary(self, event):
            from quantlay.sources.http import SourceUnavailable
            raise SourceUnavailable("espn", "down")

    async def run():
        async with Database(fresh.url("outcome_worker")) as db:
            worker = OutcomeWorker(db, NoEspn([]), FakeOfficial(), FixedClock(KICKOFF + timedelta(days=1)))
            await worker.officialize()   # the market opened late was never closed: it closes, then settles
            async with db.transaction() as session:
                return await worker._official_done(session, GameId(GAME))
    assert asyncio.run(run())   # the game's official numbers are in: no need to look again
    with fresh.connect() as conn:
        assert conn.execute("""select value, status from league.outcomes where subject_kind = 'game'
                               and target = 'total_points' and horizon = 'full_game'""").fetchone() == (51.0, "official")
        assert conn.execute("select status from markets.markets where market_id = %s", (total,)).fetchone() == ("settled",)
        assert conn.execute("select count(*) from league.outcomes where horizon = 'first_half'").fetchone()[0] == 0


def test_events_catch_up_first_and_survive_a_failing_handler(fresh):
    calls = []

    async def run():
        stop = asyncio.Event()
        async with Database(fresh.url()) as db:
            async def catch_up():
                calls.append("catch up")

            async def handle(notice):
                calls.append(notice.payload["n"])
                if notice.payload["n"] == 1:
                    raise RuntimeError("one bad notice")
                stop.set()

            class Quick(Clock):
                async def wait(self, seconds, stop):
                    return stop.is_set()

            follow = asyncio.ensure_future(Events(db, "test_events", what="test", clock=Quick()).follow(stop, catch_up, handle))
            while not calls:
                await asyncio.sleep(0.05)
            with fresh.connect() as conn:
                conn.execute("""select pg_notify('test_events', '{"n": 1}')""")
                conn.execute("""select pg_notify('test_events', '{"n": 2}')""")
            await asyncio.wait_for(follow, 10)
    asyncio.run(run())
    assert calls == ["catch up", 1, "catch up", 2]


def test_a_backfill_reaches_finals_beyond_the_usual_window(fresh):
    asyncio.run(reference(fresh))   # last week's game is final (nflverse's score)
    final = summary("STATUS_FINAL", ("20", "17"), [(3, 7, 7, 3), (7, 0, 3, 7)])
    later = KICKOFF + timedelta(days=30)

    async def run(window):
        async with Database(fresh.url("outcome_worker")) as db:
            worker = OutcomeWorker(db, FakeEspn([([], final)]), FakeOfficial(), FixedClock(later), window=window)
            return (await worker.backfill())[0]
    assert asyncio.run(run(timedelta(days=10))) == 0
    assert asyncio.run(run(timedelta(days=60))) == 1


def test_the_app_reads_a_targets_floor_and_step(fresh):
    with fresh.connect() as conn:
        rows = {t: (f, float(step)) for t, f, step in conn.execute("select target, floor, lattice from api.targets")}
    assert rows["rushing_yards"] == (None, 1.0) and rows["receptions"] == (0, 1.0) and rows["sacks"] == (0, 0.5)
    assert rows["team_margin"] == (None, 1.0) and rows["team_points"] == (0, 1.0)


def test_another_engines_forecast_is_kept_and_a_swap_shows_it(fresh):
    asyncio.run(reference(fresh))
    raw = encoded(document("7" * 64))
    with fresh.connect("hypervolume_engine") as conn:
        answer = conn.execute("select forecasting.receive_engine_completion(%s, %s::jsonb)",
                              (raw.decode(), json.dumps(receipt(raw) | {"bundle_id": "hv-1"}))).fetchone()[0]
    assert answer["status"] == "received"
    assert asyncio.run(drain(fresh)) == 1                      # a forecast, kept: TensorLens is the active engine
    with fresh.connect() as conn:
        forecast, engine, state = conn.execute(
            "select forecast_id, engine, status from forecasting.forecasts").fetchone()
        assert (engine, state) == ("hypervolume", "computed")
        assert conn.execute("select count(*) from forecasting.forecast_selections").fetchone()[0] == 0
        assert conn.execute("select count(*) from reports.research_requests").fetchone()[0] == 0
        assert conn.execute("select forecasting.activate_engine('hypervolume')").fetchone()[0] == 1
        assert conn.execute("select forecast_id from forecasting.forecast_selections where kind = 'pregame'"
                            ).fetchone()[0] == forecast
