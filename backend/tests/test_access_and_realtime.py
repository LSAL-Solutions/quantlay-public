"""Who can read and write what, the caller's own account rows, and the Realtime hints (§8, §9.1)."""

import json

from conftest import CHANCE, GAME, add_forecast, add_market, add_state, chance, kick_off, quote, refused, role, seed, uuid7


def api_views(db):
    return [r[0] for r in db.execute("select table_name from information_schema.views where table_schema = 'api' order by 1")]


def test_anon_reads_every_api_view_and_nothing_private(db):
    seed(db)
    f = add_forecast(db)
    db.execute("select forecasting.publish(%s)", (f,))
    views = api_views(db)
    assert {"games", "weeks", "current_week", "team_records", "game_states_current", "roster", "forecast_summaries",
            "line_readouts", "prop_counts", "distributions", "outcomes", "line_settlements", "track_record",
            "weather_readings", "weather_hours", "news", "insight_edges", "insight_scenes", "my_season_passes",
            "my_question_allowances"} <= set(views)
    with role(db, "anon"):
        for view in views:
            db.execute(f"select * from api.{view} limit 1").fetchall()
        assert db.execute("select count(*) from api.forecast_summaries where current").fetchone()[0] == 1
        for private in ("league.games", "forecasting.forecasts", "markets.quotes"):
            refused(db, f"select * from {private}", match="permission denied")
        # single-table views are updatable in principle: only the missing grant stops a write
        refused(db, "update api.teams set name = 'Atlanta'", match="permission denied")
        refused(db, "delete from api.players", match="permission denied")


def test_each_worker_writes_only_its_aggregates(db):
    seed(db)
    with role(db, "forecast_worker"):
        refused(db, "update league.games set kickoff_at = now()", match="permission denied")
        refused(db, "insert into markets.sportsbooks values ('x', 'X')", match="permission denied")
    with role(db, "odds_worker"):
        refused(db, "select forecasting.publish(%s)", (uuid7(),), match="permission denied")
    with role(db, "live_worker"):
        kick_off(db)
        add_state(db, 1)
        refused(db, "insert into league.outcomes (game_id, subject_kind, team_id, target, task, horizon, value, status, "
                    "source, observed_at) values (%s, 'team', 'ATL', 'team_points', 'regression', 'full_game', 7, "
                    "'provisional', 'espn', now())", (GAME,), match="permission denied")


def test_the_forecast_worker_publishes_as_itself(db):
    seed(db)
    with role(db, "forecast_worker"):
        f = add_forecast(db)
        assert db.execute("select forecasting.publish(%s)", (f,)).fetchone()[0] == 1


def claims(sub):
    return json.dumps({"sub": sub, "aud": "https://quantlay.world/api"})


def test_a_caller_sees_only_their_own_pass(db):
    with role(db, "account_service"):
        mine, theirs = uuid7(), uuid7()
        db.execute("insert into accounts.accounts (account_id, auth_subject) values (%s, 'auth0|mine'), (%s, 'google-oauth2|theirs')",
                   (mine, theirs))
        for account, ref in ((mine, "cs_mine"), (theirs, "cs_theirs")):
            db.execute("insert into accounts.season_passes (pass_id, account_id, season, valid_until, checkout_ref) "
                       "values (%s, %s, 2026, '2027-02-15', %s)", (uuid7(), account, ref))
        db.execute("update accounts.season_passes set status = 'active', payment_ref = 'pi_mine' where account_id = %s", (mine,))
        refused(db, "update accounts.season_passes set status = 'pending' where account_id = %s", (mine,),
                match="cannot go from active to pending")
    for request_role in ("anon", "authenticated"):
        with role(db, request_role, claims("auth0|mine")):
            assert db.execute("select season, status::text, in_force from api.my_season_passes").fetchall() == [(2026, "active", True)]
    with role(db, "anon", claims("google-oauth2|theirs")):
        assert db.execute("select status::text from api.my_season_passes").fetchall() == [("pending",)]
    with role(db, "anon"):
        assert db.execute("select count(*) from api.my_season_passes").fetchone()[0] == 0
        assert db.execute("select count(*) from accounts.accounts").fetchone()[0] == 0


def test_free_questions_run_out(db):
    with role(db, "account_service"):
        account = uuid7()
        db.execute("insert into accounts.accounts (account_id, auth_subject) values (%s, 'auth0|asker')", (account,))
        spend = "select accounts.spend_question(%s, '2026-10-12', 'day', 3::smallint)"
        assert [db.execute(spend, (account,)).fetchone()[0] for _ in range(4)] == [2, 1, 0, None]
    with role(db, "anon", claims("auth0|asker")):
        assert db.execute("select used, left_over from api.my_question_allowances").fetchone() == (3, 0)


def hints(db):
    return [(t, e) for t, e in db.execute("select topic, event from realtime.sent")]


def test_writes_end_with_a_hint_on_their_topics(db):
    seed(db)
    db.execute("delete from realtime.sent")
    kick_off(db)
    add_state(db, 1)
    f = add_forecast(db, kind="live", state_revision=1)
    db.execute("select forecasting.publish(%s)", (f,))
    market = add_market(db)
    quote(db, market, "draftkings", 64.5)
    db.execute(f"""insert into forecasting.line_readouts (forecast_id, game_id, market_id, line, yes, no, push)
                   select %s, %s, %s, line, {CHANCE}, {CHANCE}, {CHANCE} from unnest(array[64.5, 65.5]) line""",
               (f, GAME, market, *chance(0.5), *chance(0.5), *chance(0.0)))
    db.execute("insert into forecasting.insight_edges (forecast_id, edge_key, ordinal, name, side, strength, text, matters) "
               "values (%s, 'line', 0, 'The line', 'ATL', 0.4, 'ATL protects well.', 'Some')", (f,))
    assert hints(db) == [("week:2026_05", "game"), (f"game:{GAME}", "game"), (f"game:{GAME}", "state"),
                         (f"game:{GAME}", "forecast"), ("week:2026_05", "forecast"),
                         (f"game:{GAME}", "lines"), (f"game:{GAME}", "insight")]
