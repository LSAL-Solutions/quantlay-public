"""Saved picks' lines and live retention (§12): every line a pick can name gets readouts and settles; a live
forecast's detail goes once a newer one replaces it, its summary stays."""

import json

import psycopg

from conftest import (CHANCE, GAME, add_forecast, add_market, add_state, chance, kick_off, quote, refused, role,
                      seed)


def readout(db, forecast, market, line, game=GAME):
    db.execute(f"""insert into forecasting.line_readouts (forecast_id, game_id, market_id, line, yes, no, push)
                   values (%s, %s, %s, %s, {CHANCE}, {CHANCE}, {CHANCE})""",
               (forecast, game, market, line, *chance(0.5), *chance(0.5), *chance(0.0)))


def kept(db, forecast):
    counts = {}
    for table in ("distributions", "forecast_entities", "line_readouts", "insight_edges", "forecast_summaries"):
        counts[table] = db.execute(f"select count(*) from forecasting.{table} where forecast_id = %s", (forecast,)).fetchone()[0]
    return counts


def test_a_replaced_live_forecast_keeps_only_its_summary(db):
    seed(db)
    market = add_market(db)
    quote(db, market, "draftkings", 64.5)
    kick_off(db)
    add_state(db, 1)
    add_state(db, 2)
    first = add_forecast(db, kind="live", state_revision=1)
    readout(db, first, market, 64.5)
    db.execute("insert into forecasting.insight_edges (forecast_id, edge_key, ordinal, name, side, strength, text, matters) "
               "values (%s, 'line', 0, 'The line', 'ATL', 0.4, 'ATL protects well.', 'Some')", (first,))
    db.execute("select forecasting.publish(%s)", (first,))
    second = add_forecast(db, kind="live", state_revision=2)
    readout(db, second, market, 64.5)
    with role(db, "forecast_worker"):
        db.execute("select forecasting.publish(%s)", (second,))
    assert kept(db, first) == dict(distributions=0, forecast_entities=0, line_readouts=0, insight_edges=0,
                                   forecast_summaries=1)
    assert kept(db, second)["distributions"] == 3 and kept(db, second)["line_readouts"] == 1
    # the who-wins-now history still has both updates
    assert db.execute("select count(*) from api.forecast_summaries where game_id = %s and kind = 'live'", (GAME,)).fetchone()[0] == 2


def test_a_replaced_pregame_forecast_keeps_its_detail(db):
    seed(db)
    first = add_forecast(db, forecast_time="2026-10-11 12:00+00")
    db.execute("select forecasting.publish(%s)", (first,))
    second = add_forecast(db, forecast_time="2026-10-11 14:00+00")
    db.execute("select forecasting.publish(%s)", (second,))
    assert kept(db, first)["distributions"] == 3


def lines(db, market):
    return sorted(float(line) for line, in db.execute("select line from markets.readout_lines where market_id = %s", (market,)))


def test_every_line_a_pick_can_name_gets_readouts_and_settles(db):
    seed(db)
    market = add_market(db)
    quote(db, market, "draftkings", 64.5, observed_at="now() - interval '1 hour'")
    quote(db, market, "draftkings", 66.5)                      # the line moved: a pick at 64.5 still tracks
    with role(db, "ticket_reader"):
        db.execute("insert into markets.tracked_lines (market_id, line) values (%s, 70.5) on conflict do nothing", (market,))
        db.execute("insert into markets.tracked_lines (market_id, line) values (%s, 70.5) on conflict do nothing", (market,))
    assert lines(db, market) == [64.5, 66.5, 70.5]
    db.execute("""insert into league.outcomes (game_id, subject_kind, player_id, target, task, horizon, value, status,
                                               source, observed_at)
                  values (%s, 'player', '00-0039917', 'rushing_yards', 'regression', 'full_game', 68, 'official',
                          'nflverse_pbp', now())""", (GAME,))
    settled = dict(db.execute("select line, result::text from api.line_settlements where market_id = %s", (market,)).fetchall())
    assert settled == {64.5: "yes", 66.5: "yes", 70.5: "no"}


def test_the_ticket_reader_binds_legs_and_nothing_more(db):
    seed(db)
    with role(db, "ticket_reader"):
        market = add_market(db, target="receptions")            # a market no book quotes yet
        db.execute("insert into markets.tracked_lines (market_id, line) values (%s, 4.5)", (market,))
        db.execute("select count(*) from api.line_readouts").fetchone()
        refused(db, "insert into markets.quotes (quote_id, market_id, book_id, line, side, price, main, status, quoted_at) "
                    "values (shared.uuid_v7(), %s, 'draftkings', 4.5, 'yes', -110, true, 'active', now())", (market,),
                match="permission denied")
        refused(db, "select * from accounts.accounts", match="permission denied")
        refused(db, "insert into league.player_aliases values ('ticket', 'B. Robinson', '00-0039917')",
                match="permission denied")
        refused(db, "insert into markets.tracked_lines (market_id, line) values (%s, 4.3)", (market,),
                match="tracked_lines_line_check")


def test_a_new_line_is_an_event_for_the_forecast_worker(migrated):
    # Notices arrive at commit, so this runs in its own database rather than the rolled-back test transaction.
    with psycopg.connect(migrated["dsn"], autocommit=True) as conn:
        conn.execute("create database events")
    migrated["migrate"]("events")
    dsn = migrated["dsn"].rsplit("/", 1)[0] + "/events"
    with psycopg.connect(dsn, autocommit=True) as listener, psycopg.connect(dsn) as writer:
        listener.execute("listen readout_lines")
        seed(writer)
        market = add_market(writer)
        writer.commit()
        quote(writer, market, "draftkings", 64.5)
        quote(writer, market, "fanduel", 65.5)
        writer.commit()
        writer.execute("insert into markets.tracked_lines (market_id, line) values (%s, 70.5)", (market,))
        writer.commit()
        notices = [json.loads(n.payload) for n in listener.notifies(timeout=2, stop_after=3)]
    # one per transaction: the odds poll's two quotes say it once (identical notices collapse), the ticket once
    assert notices == [{"games": [GAME]}] * 2
