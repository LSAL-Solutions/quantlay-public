"""The domain, without a database: games, outcomes, forecasts from the engine, summaries and readouts, odds, tickets,
stat lines."""

import json
from datetime import UTC, datetime, timedelta
from pathlib import Path

import pytest

from engine_document import BIJAN, GAME, document
from quantlay.forecasts import Chance, Distribution, Forecast, ForecastKind, ForecastRefusal
from quantlay.ids import GameId, PlayerId, TeamCode, new_id
from quantlay.league import (
    Game, GameRefusal, GameStatus, Horizon, Outcome, OutcomeKey, Score, Subject, SubjectKind, Target, TargetRegistry,
    TargetTask, TargetUnits,
)
from quantlay.forecasts.research import checkpoint_of, research_input
from quantlay.league.stat_lines import FinalScore, GameLine, Scored, StatLine
from quantlay.markets import Comparator, Line, Market, MarketDefinition, MarketRefusal, QuoteSide, SettlementRule
from quantlay.sources.odds import GameRoster, OddsReading, classify
from quantlay.tickets.reader import LegReader, LegRefusal, WeekGame

KICKOFF = datetime(2026, 10, 12, 0, 20, tzinfo=UTC)
TARGETS = [("team_margin", "regression", "points", "team"), ("team_points", "regression", "points", "team"),
           ("touchdowns", "regression", "count", "team"), ("first_score", "classification", "indicator", "team"),
           ("total_points", "regression", "points", "game"), ("overtime", "classification", "indicator", "game"),
           ("rushing_yards", "regression", "yards", "player"), ("passing_yards", "regression", "yards", "player"),
           ("anytime_touchdown", "classification", "indicator", "player"), ("sacks", "regression", "count", "player"),
           ("receptions", "regression", "count", "player")]


@pytest.fixture
def registry():
    targets = [Target(n, TargetTask(t), TargetUnits(u)) for n, t, u, _ in TARGETS]
    scopes = [(n, SubjectKind(k), h) for n, _, _, k in TARGETS for h in Horizon
              if n != "overtime" or h is Horizon.FULL_GAME]
    return TargetRegistry(targets, scopes)


def test_ids_are_what_the_league_calls_them():
    game = GameId("2026_05_BAL_ATL")
    assert (game.season, game.week, game.away, game.home, game.week_key) == (2026, 5, TeamCode("BAL"), TeamCode("ATL"), "2026_05")
    for bad in ("2026_05_ATL_ATL", "2026_5_BAL_ATL"):
        with pytest.raises(ValueError):
            GameId(bad)
    assert new_id().version == 7


def test_a_game_moves_only_along_its_machine():
    game = Game.schedule(GameId(GAME), "mercedes-benz-stadium", KICKOFF)
    with pytest.raises(GameRefusal):
        game.finish(Score(24, 27), KICKOFF)
    game.kick_off(KICKOFF)
    game.record_score(Score(7, 10))
    game.finish(Score(24, 27, (7, 3, 7, 7), (10, 7, 3, 7)), KICKOFF + timedelta(hours=3))
    assert game.settled and game.score.reconciled
    with pytest.raises(GameRefusal):
        game.record_score(Score(24, 28))
    postponed = Game.schedule(GameId(GAME), "x", KICKOFF)
    postponed.postpone(KICKOFF)
    with pytest.raises(GameRefusal):
        postponed.reschedule(KICKOFF)
    postponed.reschedule(KICKOFF + timedelta(days=1))
    assert postponed.status is GameStatus.SCHEDULED


def test_an_official_outcome_changes_only_as_its_next_revision(registry):
    key = OutcomeKey(GameId(GAME), Subject.of_player(PlayerId(BIJAN)), registry.target("rushing_yards"), Horizon.FULL_GAME)
    outcome = Outcome.provisional(key, 71, "espn_box_score", KICKOFF)
    outcome.observe(74, "espn_box_score", KICKOFF)
    outcome.officialize(73, "nflverse_pbp", KICKOFF)
    outcome.observe(80, "espn_box_score", KICKOFF)                 # a provisional reading can't move an official one
    assert (outcome.value, outcome.status.value, outcome.revision) == (73, "official", 1)
    outcome.officialize(75, "nflverse_pbp", KICKOFF)
    assert (outcome.value, outcome.revision) == (75, 2)


def test_a_forecast_from_the_engine(registry):
    forecast = Forecast.from_engine(document(), registry=registry, native_sha256="b" * 64, receipt_sha256="c" * 64, engine="tensorlens",
                                    bundle_id="tl")
    assert forecast.kind is ForecastKind.PREGAME and forecast.game == GameId(GAME)
    assert {e.node_id for e in forecast.players} == {f"G:ATL:person:{BIJAN}", "G:BAL:person:00-0034796"}
    rushing = forecast.distribution(Subject.of_player(PlayerId(BIJAN)), "rushing_yards", Horizon.FULL_GAME)
    assert rushing.quantiles[3] == 71
    unavailable = forecast.distribution(Subject.of_player(PlayerId("00-0034796")), "rushing_yards", Horizon.FULL_GAME)
    assert unavailable.status == "not_emitted" and unavailable.quantiles is None
    summary = forecast.summary(Horizon.FULL_GAME)
    assert round(summary.home_win.point + summary.away_win.point + summary.tie.point, 9) == 1.0
    assert summary.home_win.point > 0.5 and summary.total_points.middle == 47
    with pytest.raises(ForecastRefusal):
        Forecast.from_engine(document() | {"game_id": "2026_05_BAL_NO"}, registry=registry, native_sha256="b" * 64,
                             receipt_sha256="c" * 64, engine="tensorlens", bundle_id="tl")


def test_a_forecast_keeps_the_population_its_receipt_names_and_the_research_input_points_at_it(registry):
    """The report's tensor research reads the run the forecast was simulated from. The old pipeline named it through
    the week snapshot the request pinned; now the engine's receipt names it and the input carries it (2026-10-15: the
    requests cited a 19:31Z forecast while the store held a 20:17Z run, and the analyst could not tell)."""
    from datetime import UTC, datetime

    from quantlay.forecasts.research import research_input

    sha = "f" * 64
    kwargs = dict(registry=registry, native_sha256="b" * 64, receipt_sha256="c" * 64, engine="hypervolume", bundle_id="hv")
    forecast = Forecast.from_engine(document(), population={"sha256": sha, "header_sha256": "9" * 64}, **kwargs)
    assert forecast.identity.provenance["population"] == {"sha256": sha, "header_sha256": "9" * 64}
    at = datetime(2026, 10, 15, 19, 31, 44, tzinfo=UTC)
    document_ = json.loads(research_input(forecast, "pregame", at, at, []))
    assert document_["population"] == {"sha256": sha, "tensors": f"/tensors/games/{GAME}/populations/{sha}"}
    # an engine that wrote none (TensorLens), or one that names it badly, leaves the input without one
    for population in (None, {}, {"sha256": "short"}, {"header_sha256": "9" * 64}):
        without = Forecast.from_engine(document(), population=population, **kwargs)
        assert "population" not in without.identity.provenance
        assert "population" not in json.loads(research_input(without, "pregame", at, at, []))


def test_a_forecasts_content_digest_is_what_it_says_not_which_run_said_it(registry):
    def made(prediction, shift, receipt):
        return Forecast.from_engine(document(prediction, shift=shift), registry=registry, native_sha256=receipt * 64,
                                    receipt_sha256=receipt * 64, engine="tensorlens", bundle_id="tl-" + receipt)
    first, again, moved = made("a" * 64, 0.0, "b"), made("d" * 64, 0.0, "e"), made("a" * 64, 1.0, "b")
    assert first.id != again.id and first.identity.prediction_digest != again.identity.prediction_digest
    assert first.content_digest() == again.content_digest()            # another run, the same prediction: no new report
    assert moved.content_digest() != first.content_digest()            # a distribution moved: a new report
    document_ = json.loads(research_input(first, "pregame", first.computed_at, first.computed_at, []))
    assert document_["forecast"]["contentDigest"] == first.content_digest()


def test_a_readout_answers_the_markets_question(registry):
    forecast = Forecast.from_engine(document(), registry=registry, native_sha256="b" * 64, receipt_sha256="c" * 64, engine="tensorlens",
                                    bundle_id="tl")
    game, home = GameId(GAME), Subject.of_team(TeamCode("ATL"))
    over = Market(MarketDefinition(game, Subject.of_player(PlayerId(BIJAN)), "rushing_yards", Horizon.FULL_GAME,
                                   Comparator.OVER, SettlementRule.PUSH_AT_LINE))
    readout = forecast.readout(over, Line.of(64.5))
    assert readout.yes.point > readout.no.point and readout.push.point == 0
    assert round(readout.yes.point + readout.no.point, 9) == 1.0
    whole = forecast.readout(over, Line.of(70))
    assert round(whole.yes.point + whole.no.point + whole.push.point, 9) == 1.0 and whole.push.point > 0
    wins = Market(MarketDefinition(game, home, "team_margin", Horizon.FULL_GAME, Comparator.WINS, SettlementRule.TIE_PUSH))
    r = forecast.readout(wins, Line.of(0))
    s = forecast.summary(Horizon.FULL_GAME)
    assert (r.yes.point, r.no.point, r.push.point) == (s.home_win.point, s.away_win.point, s.tie.point)
    td = Market(MarketDefinition(game, Subject.of_player(PlayerId(BIJAN)), "anytime_touchdown", Horizon.FULL_GAME,
                                 Comparator.OVER, SettlementRule.BOOLEAN_QUESTION))
    assert forecast.readout(td, Line.of(0.5)).yes.point == pytest.approx(0.48)
    unknown = Market(MarketDefinition(game, Subject.of_player(PlayerId(BIJAN)), "receptions", Horizon.FULL_GAME,
                                      Comparator.OVER, SettlementRule.PUSH_AT_LINE))
    assert forecast.readout(unknown, Line.of(3.5)).yes.status == "unavailable_target_not_emitted"


def test_a_chance_beyond_the_known_quantiles_is_a_bound(registry):
    d = Distribution(registry.target("rushing_yards"), "available", 40, quantiles=(22, 35, 52, 71, 92, 118, 135))
    beyond = d.chance("over", 150.5)
    assert beyond.point is None and beyond.status == "bounded"
    assert (beyond.lower, beyond.upper) == (0.0, pytest.approx(0.05))
    assert Chance.at(1.4, "m").point == 1.0


def test_a_count_reads_every_chance_exactly_and_must_be_whole(registry):
    """The engine's count (share of simulated games at each value) answers each comparator as the paths would;
    the quantiles still give the range. A count that is not whole is refused."""
    yards = registry.target("rushing_yards")
    count = ((40, .1), (60, .2), (64, .25), (65, .15), (90, .2), (120, .1))
    d = Distribution(yards, "available", 40, quantiles=(22, 35, 52, 71, 92, 118, 135), counts=count)
    paths = [v for v, share in count for _ in range(round(share * 100))]

    def share(holds):
        return sum(map(holds, paths)) / len(paths)
    for comparator, line, holds in (("over", 64.5, lambda v: v > 64.5), ("under", 64.5, lambda v: v < 64.5),
                                    ("over", 65, lambda v: v > 65), ("at_least", 65, lambda v: v >= 65),
                                    ("at_most", 64, lambda v: v <= 64), ("equals", 64, lambda v: v == 64),
                                    ("over", 150.5, lambda v: v > 150.5)):
        chance = d.chance(comparator, line)
        assert (chance.point, chance.method) == (pytest.approx(share(holds)), "engine_value_counts_v1"), \
            (comparator, line)
    assert d.likely_range().middle == 71
    margin = registry.target("team_margin")
    for bad, why in ((((-3, .5), (3, .4)), "sum to one"), (((3, .5), (-3, .5)), "increasing"),
                     (((0, 1.0), (0, 0.0)), "increasing"), ((), "increasing"), (((0, 1.5), (1, -.5)), "sum to one")):
        with pytest.raises(ValueError, match=why):
            Distribution(margin, "available", 40, quantiles=(-17, -10, -3, 2.5, 8, 14, 18), counts=bad)
    with pytest.raises(ValueError, match="only an available regression"):
        Distribution(registry.target("overtime"), "available", 40, probability=.06, counts=((0, .94), (1, .06)))


def test_the_dots_are_the_old_readings_from_the_same_paths(registry):
    """The old site's own files for one game (tests/fixtures): from the paths' exact count, the backend draws the very
    dots the old reading drew (reading.dots), the total's and the away side's margin's."""
    old = json.loads((Path(__file__).parent / "fixtures" / "old_reading_dots_2026_04_NE_BUF.json").read_text())

    def counted(target, counts):
        n = sum(c for _, c in counts)
        return Distribution(registry.target(target), "available", n, quantiles=(0, 1, 2, 3, 4, 5, 6),
                            counts=tuple((float(v), c / n) for v, c in sorted(counts)))
    assert counted("total_points", old["total"]["counts"]).dots() == tuple(old["total"]["dots"])
    away = [(-v, c) for v, c in old["home_margin"]["counts"]]
    assert counted("team_margin", away).dots() == tuple(old["home_margin"]["away_margin_dots"])
    # a count that is not whole games of the training support, or no count, draws none
    assert Distribution(registry.target("team_margin"), "available", 3, quantiles=(-17, -10, -3, 2.5, 8, 14, 18),
                        counts=((-3, .5), (3, .5))).dots() is None
    assert Distribution(registry.target("team_margin"), "available", 40,
                        quantiles=(-17, -10, -3, 2.5, 8, 14, 18)).dots() is None


def test_a_market_closes_then_settles_or_voids():
    market = Market(MarketDefinition(GameId(GAME), Subject.game(), "total_points", Horizon.FULL_GAME, Comparator.OVER,
                                     SettlementRule.PUSH_AT_LINE))
    with pytest.raises(MarketRefusal):
        market.settle()
    market.close()
    market.settle()
    with pytest.raises(MarketRefusal):
        market.void("late")
    with pytest.raises(MarketRefusal):
        MarketDefinition(GameId(GAME), Subject.game(), "total_points", Horizon.FULL_GAME, Comparator.OVER,
                         SettlementRule.TIE_PUSH)
    with pytest.raises(ValueError):
        Line.of(24.3)


def test_the_books_read_as_questions():
    assert classify("alternate_spreads_h1") == ("spreads", Horizon.FIRST_HALF, False)
    assert classify("player_rush_yds_alternate") == ("player", Horizon.FULL_GAME, False)
    assert classify("correct_score") is None
    roster = GameRoster([(PlayerId(BIJAN), "Bijan Robinson"), (PlayerId("00-0034796"), "Lamar Jackson")])
    reading = OddsReading(GameId(GAME), "Atlanta Falcons", "Baltimore Ravens", roster)
    stamp = "2026-10-11T18:00:00Z"
    books = [{"key": "draftkings", "title": "DraftKings", "markets": [
        {"key": "spreads", "last_update": stamp, "outcomes": [
            {"name": "Atlanta Falcons", "price": 105, "point": -3.5}, {"name": "Baltimore Ravens", "price": -125, "point": 3.5}]},
        {"key": "h2h", "last_update": stamp, "outcomes": [
            {"name": "Atlanta Falcons", "price": -180}, {"name": "Baltimore Ravens", "price": 150}]},
        {"key": "player_rush_yds", "last_update": stamp, "outcomes": [
            {"name": "Over", "description": "Bijan Robinson", "price": -115, "point": 64.5},
            {"name": "Under", "description": "Bijan Robinson", "price": -105, "point": 64.5}]},
        {"key": "player_anytime_td", "last_update": stamp, "outcomes": [
            {"name": "Yes", "description": "Bijan Robinson", "price": 110},
            {"name": "Yes", "description": "Nobody Known", "price": 500}]},
    ]}]
    lines = {(b.definition.target, b.definition.comparator.value, str(b.line), b.side.value) for b in reading.lines(books)}
    assert ("team_margin", "over", "3.5", "yes") in lines and ("team_margin", "over", "3.5", "no") in lines
    assert ("team_margin", "wins", "0", "yes") in lines and ("team_margin", "wins", "0", "no") in lines
    assert ("rushing_yards", "over", "64.5", "yes") in lines and ("rushing_yards", "over", "64.5", "no") in lines
    assert ("anytime_touchdown", "over", "0.5", "yes") in lines
    assert reading.unmatched_players == {"Nobody Known"}


def test_a_ticket_leg_binds_to_one_question_or_is_refused():
    week = [WeekGame(GameId(GAME), {TeamCode("ATL"): ("atlanta falcons", "falcons", "atl", "atlanta"),
                                    TeamCode("BAL"): ("baltimore ravens", "ravens", "bal", "baltimore")},
                     ((PlayerId(BIJAN), "Bijan Robinson", TeamCode("ATL")),))]
    reader = LegReader(week)
    leg = reader.bind("Bijan Robinson Over 64.5 Rushing Yards")
    assert (leg.definition.target, str(leg.line), leg.side) == ("rushing_yards", "64.5", QuoteSide.YES)
    alt = reader.bind("Bijan Robinson 80+ Rush Yds")
    assert (str(alt.line), alt.side) == ("79.5", QuoteSide.YES)
    assert reader.bind("Bijan Robinson Anytime TD Scorer").definition.target == "anytime_touchdown"
    spread = reader.bind("Baltimore Ravens +3.5")
    assert (spread.definition.target, str(spread.line), spread.side) == ("team_margin", "3.5", QuoteSide.NO)
    assert reader.bind("Falcons ML").definition.comparator is Comparator.WINS
    total = reader.bind("Ravens @ Falcons Under 47.5")
    assert (total.definition.target, total.side) == ("total_points", QuoteSide.NO)
    for bad in ("Some Guy Over 50.5 Rushing Yards", "Bijan Robinson to dance"):
        with pytest.raises(LegRefusal):
            reader.bind(bad)


def test_what_happened_as_the_targets_measure_it():
    line = StatLine(passing_yards=225, rushing_yards=40, rushing_tds=1, receiving_tds=0, fg_made=None)
    values = line.targets()
    assert values["pass_rush_yards"] == 265 and values["touchdowns"] == 1 and values["anytime_touchdown"] == 1
    assert "kicking_points" not in values
    game = GameLine((7, 3, 7, 7), (10, 7, 3, 7), (Scored(1, "home", True), Scored(1, "away", True), Scored(4, "away", False)))
    assert game.game_values(Horizon.FIRST_HALF)["total_points"] == 27
    assert game.team_values(Horizon.Q1, "home")["first_score"] == 1
    assert game.team_values(Horizon.FULL_GAME, "away")["last_score"] == 1
    assert game.game_values(Horizon.FULL_GAME)["overtime"] == 0


@pytest.mark.parametrize("event, period, seconds, expected", [
    ("quarter", 1, 0, "q1"),        # the end-of-period row keeps the period that ended, at 0:00
    ("quarter", 2, 900, "q1"),      # its row went unseen between polls: the next period's first state closes it
    ("halftime", 2, 0, "half"),
    ("quarter", 3, 0, "q3"),
    ("quarter", 4, 900, "q3"),
    ("quarter", 4, 0, "q4"),        # the end of regulation, before overtime
    ("final", 4, 0, "final"),
    ("score", 2, 431, None),
])
def test_a_live_forecast_stands_for_the_checkpoint_its_state_closes(registry, event, period, seconds, expected):
    live = Forecast.from_engine(document(live=True, state_revision=7), registry=registry, native_sha256="b" * 64,
                                receipt_sha256="c" * 64, engine="tensorlens", bundle_id="tl")
    assert checkpoint_of(live, event, period, seconds) == expected


def test_the_official_final_carries_the_full_game_only():
    final = FinalScore(24, 27, False)
    assert final.agrees_with(GameLine((7, 3, 7, 7), (10, 7, 3, 7)))
    assert not final.agrees_with(GameLine((7, 3, 7, 7), (10, 7, 3, 0)))   # ESPN's periods short of the final
    assert not final.agrees_with(None)
    assert final.game_values()["total_points"] == 51 and final.game_values()["overtime"] == 0
    assert final.team_values("away") == {"team_points": 24.0, "team_margin": -3.0}
