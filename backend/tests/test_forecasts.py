"""Forecasts: distributions' shape, the state machine, and which forecast is current (§3 Forecast, §4, §5.2)."""

import json

from conftest import (CHANCE, GAME, add_forecast, add_market, add_state, chance, kick_off, quote, refused, role,
                      seed)
from engine_document import document, encoded

DISTRIBUTION = """insert into forecasting.distributions (forecast_id, node_id, subject_kind, player_id, team_id, target,
                    task, horizon, status, training_support, q05, q10, q25, q50, q75, q90, q95, probability)
                  values (%(f)s, %(node)s, %(kind)s, %(player)s, %(team)s, %(target)s, %(task)s, %(horizon)s,
                          %(status)s, 10, %(q05)s, %(q10)s, %(q25)s, %(q50)s, %(q75)s, %(q90)s, %(q95)s, %(p)s)"""


def distribution(forecast_id, **change):
    row = dict(f=forecast_id, node="G:ATL:person:00-0039917", kind="player", player="00-0039917", team=None,
               target="receiving_yards", task="regression", horizon="full_game", status="available",
               q05=0, q10=0.5, q25=1, q50=2, q75=3, q90=4, q95=5, p=None)
    return row | change


def selection(db, kind="pregame"):
    return db.execute("select forecast_id, revision from forecasting.forecast_selections where game_id = %s and kind = %s",
                      (GAME, kind)).fetchone()


def status(db, forecast_id):
    return db.execute("select status from forecasting.forecasts where forecast_id = %s", (forecast_id,)).fetchone()[0]


def test_a_distribution_has_the_shape_its_target_asks_for(db):
    seed(db)
    f = add_forecast(db)
    db.execute(DISTRIBUTION, distribution(f))
    refused(db, DISTRIBUTION, distribution(f, target="receptions", q10=-1), match="distributions_check")   # decreasing
    refused(db, DISTRIBUTION, distribution(f, target="receptions", p=0.4), match="distributions_check")   # both
    no_quantiles = dict(q05=None, q10=None, q25=None, q50=None, q75=None, q90=None, q95=None)
    refused(db, DISTRIBUTION, distribution(f, target="receptions", task="classification", p=0.4, **no_quantiles),
            match="foreign key")                                                            # the target's task
    refused(db, DISTRIBUTION, distribution(f, target="receptions", status="unavailable_no_training_support"),
            match="distributions_check")                                                    # numbers without support
    # overtime is a full-game question about the game, never a player's or a half's
    refused(db, DISTRIBUTION, distribution(f, target="overtime", task="classification", p=0.05, **no_quantiles),
            match="target_scopes")
    refused(db, DISTRIBUTION, distribution(f, target="receptions", kind="team"), match="distributions_check")
    refused(db, "update forecasting.distributions set probability = 0.5 where forecast_id = %s", (f,),
            match="written once")


def test_chances_are_points_bounds_or_unavailable(db):
    seed(db)
    f = add_forecast(db, summary=False)
    insert = f"""insert into forecasting.forecast_summaries (forecast_id, horizon, home_win, away_win, tie, overtime,
                   home_first_score, away_first_score) values (%s, %s, {CHANCE}, {CHANCE}, {CHANCE}, {CHANCE},
                   {CHANCE}, {CHANCE})"""
    ok = (*chance(0.6), *chance(0.39), *chance(0.01), None, 0.0, 0.05, "bounded", *chance(0.5), *chance(0.5))
    db.execute(insert, (f, "full_game", *ok))
    for bad in [(0.6, 0.5, 0.7, "available"),        # a point is its own bounds
                (None, None, None, "available"),     # available needs a point
                (None, 0.2, 0.1, "bounded"),         # bounds in order
                (1.2, 1.2, 1.2, "available"),        # within 0..1
                (None, None, None, None)]:           # always says what it is
        refused(db, insert, (f, "first_half", *bad, *ok[4:]), match="chance")


def test_publishing_makes_a_forecast_current_and_supersedes_the_last(db):
    seed(db)
    first = add_forecast(db, forecast_time="2026-10-11 12:00+00")
    assert db.execute("select forecasting.publish(%s)", (first,)).fetchone()[0] == 1
    second = add_forecast(db, forecast_time="2026-10-11 14:00+00")
    assert db.execute("select forecasting.publish(%s)", (second,)).fetchone()[0] == 2
    assert selection(db) == (second, 2)
    assert (status(db, first), status(db, second)) == ("superseded", "published")
    refused(db, "select forecasting.publish(%s)", (second,), match="only a computed forecast")
    late = add_forecast(db, forecast_time="2026-10-11 13:00+00")
    refused(db, "select forecasting.publish(%s)", (late,), match="older than the current")


LIVE = """insert into forecasting.forecasts (forecast_id, game_id, kind, state_revision, prediction_digest, bundle_id,
            model_revision, engine_revision, native_sha256, completion_receipt_sha256, source_availability, calibrated,
            production_qualified, computed_at, engine)
          values (shared.uuid_v7(), %s, 'live', %s, repeat('a', 64), 'b', 'm', 'e', repeat('b', 64), repeat('c', 64),
                  'unknown', false, false, now(), 'tensorlens')"""


def test_a_forecast_needs_its_summary_and_its_moment(db):
    seed(db)
    bare = add_forecast(db, summary=False)
    refused(db, "select forecasting.publish(%s)", (bare,), match="no full-game summary")
    kick_off(db)
    pregame = add_forecast(db)
    refused(db, "select forecasting.publish(%s)", (pregame,), match="pregame forecast is too late")
    add_state(db, 10)
    add_state(db, 12)
    newer = add_forecast(db, kind="live", state_revision=12)
    db.execute("select forecasting.publish(%s)", (newer,))
    older = add_forecast(db, kind="live", state_revision=10)
    refused(db, "select forecasting.publish(%s)", (older,), match="older than the current")
    assert selection(db, "live") == (newer, 1)


def test_a_live_forecast_needs_kickoff_and_names_a_state_it_has(db):
    seed(db)
    refused(db, LIVE, (GAME, None), match="forecasts_check")      # a live forecast names its state
    refused(db, LIVE, (GAME, 99), match="foreign key")            # one the game has


def test_what_the_engine_said_never_changes(db):
    seed(db)
    f = add_forecast(db)
    db.execute("select forecasting.publish(%s)", (f,))
    refused(db, "update forecasting.forecasts set model_revision = 'other' where forecast_id = %s", (f,),
            match="written once")
    refused(db, "update forecasting.forecasts set status = 'computed' where forecast_id = %s", (f,),
            match="cannot go from published to computed")


def test_a_retraction_leaves_the_game_without_a_current_forecast(db):
    seed(db)
    f = add_forecast(db)
    db.execute("select forecasting.publish(%s)", (f,))
    db.execute("select forecasting.retract(%s, 'wrong roster')", (f,))
    assert selection(db) == (None, 2)
    assert status(db, f) == "retracted"
    assert db.execute("select count(*) from api.forecasts where forecast_id = %s", (f,)).fetchone()[0] == 0


def test_readouts_lean_to_the_likelier_side_and_stay_in_their_game(db):
    seed(db)
    f = add_forecast(db)
    market = add_market(db)
    quote(db, market, "draftkings", 64.5)
    insert = f"""insert into forecasting.line_readouts (forecast_id, game_id, market_id, line, yes, no, push)
                 values (%s, %s, %s, %s, {CHANCE}, {CHANCE}, {CHANCE})"""
    db.execute(insert, (f, GAME, market, 64.5, *chance(0.57), *chance(0.43), *chance(0.0)))
    side, per100 = db.execute("select lean_side, lean_per100 from forecasting.line_readouts where forecast_id = %s",
                              (f,)).fetchone()
    assert (side, round(per100)) == ("yes", 57)
    refused(db, insert, (f, GAME, market, 64.3, *chance(0.5), *chance(0.5), *chance(0.0)), match="line_readouts_line_check")
    refused(db, "update forecasting.line_readouts set line = 65.5 where forecast_id = %s", (f,), match="written once")


def test_prod_takes_an_unqualified_release_only_for_the_games_an_operator_approved(db):
    seed(db)
    db.execute("update meta.environment set name = 'prod'")
    authority = {"format_version": 1, "policy": "operator_selected_unqualified_live_v1",
                 "approval_id": "0192a6c4-1111-4222-8333-444455556666", "environment": "prod", "worker": "ml-live-prod",
                 "bundle_id": "tl-" + "a" * 64, "release_id": "tl-" + "b" * 64, "game_ids": [GAME],
                 "allowed_modes": ["pregame", "live"], "authorization_reference": "owner, 2026-10-12"}
    unqualified = encoded(document("f" * 64) | {"capabilities": {"production_qualified": False}})
    receipt = {"bundle_id": authority["bundle_id"], "worker": "ml-live-prod", "completion_receipt_sha256": "c" * 64}

    def receive(raw):
        with role(db, "tensorlens_engine"):
            return db.execute("select forecasting.receive_engine_completion(%s, %s::jsonb)",
                              (raw.decode(), json.dumps(receipt))).fetchone()[0]

    answer = receive(unqualified)
    assert (answer["status"], answer["reason"]) == ("refused", "operator_approval_required")
    assert receive(unqualified)["status"] == "refused"                 # refused again, never queued
    with role(db, "tensorlens_engine"):
        refused(db, "select forecasting.verify_operator_release(%s::jsonb)", (json.dumps(authority),),
                match="not approved")
        refused(db, "select forecasting.approve_operator_release(%s::jsonb)", (json.dumps(authority),))
    db.execute("select forecasting.approve_operator_release(%s::jsonb)", (json.dumps(authority),))
    with role(db, "tensorlens_engine"):
        assert db.execute("select forecasting.verify_operator_release(%s::jsonb, 'live')",
                          (json.dumps(authority),)).fetchone()[0] == authority
    assert receive(encoded(document("9" * 64) | {"capabilities": {"production_qualified": False}}))["status"] == \
        "received"
    db.execute("select forecasting.revoke_operator_release(%s, 'checkpoint withdrawn')", (authority["approval_id"],))
    with role(db, "tensorlens_engine"):
        refused(db, "select forecasting.verify_operator_release(%s::jsonb)", (json.dumps(authority),))
    assert receive(encoded(document("8" * 64) | {"capabilities": {"production_qualified": False}}))["status"] == \
        "refused"


# ---- engines are swappable (0014) ----

def hand_over(db, login, raw, receipt):
    with role(db, login):
        return db.execute("select forecasting.receive_engine_completion(%s, %s::jsonb)",
                          (raw.decode(), json.dumps(receipt))).fetchone()[0]


def engine_of_completion(db, completion_id):
    return db.execute("select engine from forecasting.engine_completions where completion_id = %s",
                      (completion_id,)).fetchone()[0]


def test_a_completion_names_the_engine_whose_login_handed_it_over(db):
    seed(db)
    receipt = {"bundle_id": "hv-1", "completion_receipt_sha256": "c" * 64}
    hv = hand_over(db, "hypervolume_engine", encoded(document("1" * 64)), receipt)
    tl = hand_over(db, "tensorlens_engine", encoded(document("2" * 64)), receipt | {"bundle_id": "tl-1"})
    assert (hv["status"], tl["status"]) == ("received", "received")
    assert engine_of_completion(db, hv["completion_id"]) == "hypervolume"
    assert engine_of_completion(db, tl["completion_id"]) == "tensorlens"


def test_an_engine_hands_over_only_its_own_forecasts(db):
    seed(db)
    receipt = {"bundle_id": "hv-1", "completion_receipt_sha256": "c" * 64, "engine": "tensorlens"}
    with role(db, "hypervolume_engine"):
        refused(db, "select forecasting.receive_engine_completion(%s, %s::jsonb)",
                (encoded(document("3" * 64)).decode(), json.dumps(receipt)), match="only its own")
    assert hand_over(db, "hypervolume_engine", encoded(document("3" * 64)),
                     receipt | {"engine": "hypervolume"})["status"] == "received"


def test_only_the_active_engines_forecast_becomes_current(db):
    seed(db)
    shown = add_forecast(db)                                  # TensorLens is active until the owner swaps
    db.execute("select forecasting.publish(%s)", (shown,))
    kept = add_forecast(db, engine="hypervolume", forecast_time="2026-10-11 13:00+00")
    refused(db, "select forecasting.publish(%s)", (kept,), match="not the active pregame engine")
    assert selection(db)[0] == shown and status(db, kept) == "computed"


def test_a_swap_shows_the_new_engines_newest_forecast_for_every_game_still_open(db):
    seed(db)
    shown = add_forecast(db)
    db.execute("select forecasting.publish(%s)", (shown,))
    older = add_forecast(db, engine="hypervolume", forecast_time="2026-10-11 09:00+00")
    newest = add_forecast(db, engine="hypervolume", forecast_time="2026-10-11 10:00+00")   # before TensorLens's cutoff
    with role(db, "forecast_worker"):
        refused(db, "select forecasting.activate_engine('hypervolume')")                  # the owner's alone
    assert db.execute("select forecasting.activate_engine('hypervolume', 'pregame')").fetchone()[0] == 1
    assert selection(db)[0] == newest
    assert (status(db, shown), status(db, older)) == ("superseded", "computed")
    assert db.execute("select kind, engine from api.active_engines order by kind").fetchall() == \
        [("pregame", "hypervolume"), ("live", "tensorlens")]
    assert db.execute("select engine from api.forecasts where current").fetchone()[0] == "hypervolume"
    back = add_forecast(db, forecast_time="2026-10-11 11:00+00")
    assert db.execute("select forecasting.activate_engine('tensorlens')").fetchone()[0] == 1
    assert selection(db)[0] == back


def test_a_swap_leaves_games_that_kicked_off_as_they_were(db):
    seed(db)
    shown = add_forecast(db)
    db.execute("select forecasting.publish(%s)", (shown,))
    add_forecast(db, engine="hypervolume", forecast_time="2026-10-11 13:00+00")
    kick_off(db)
    assert db.execute("select forecasting.activate_engine('hypervolume', 'pregame')").fetchone()[0] == 0
    assert selection(db)[0] == shown


def test_prod_approves_a_hypervolume_release_by_its_own_release_ids(db):
    seed(db)
    db.execute("update meta.environment set name = 'prod'")
    authority = {"format_version": 1, "policy": "operator_selected_hypervolume_v1", "engine": "hypervolume",
                 "approval_id": "0192a6c4-2222-4222-8333-444455556666", "environment": "prod", "worker": "hv-prod",
                 "bundle_id": "hv-" + "d" * 64, "game_ids": [GAME], "allowed_modes": ["pregame"],
                 "authorization_reference": "owner, 2026-10-13"}
    refused(db, "select forecasting.approve_operator_release(%s::jsonb)",
            (json.dumps(authority | {"bundle_id": "tl-" + "d" * 64}),), match="not a hypervolume release")
    db.execute("select forecasting.approve_operator_release(%s::jsonb)", (json.dumps(authority),))
    unqualified = encoded(document("4" * 64) | {"capabilities": {"production_qualified": False}})
    receipt = {"bundle_id": authority["bundle_id"], "worker": "hv-prod", "completion_receipt_sha256": "c" * 64}
    assert hand_over(db, "hypervolume_engine", unqualified, receipt)["status"] == "received"
    other = encoded(document("5" * 64) | {"capabilities": {"production_qualified": False}})
    answer = hand_over(db, "tensorlens_engine", other, receipt)        # the approval is the hypervolume model's
    assert (answer["status"], answer["reason"]) == ("refused", "operator_approval_required")
