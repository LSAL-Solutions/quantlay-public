"""Reference data, games' state machine, and the game timeline (docs/backend/domain-model.md §1, §3, §5.1)."""

from conftest import DB, GAME, add_state, kick_off, refused, seed


def test_migrations_rerun_as_a_no_op(migrated):
    migrations = sorted(p.stem for p in DB.glob("[0-9]*.sql"))
    assert [line.removeprefix("applied ") for line in migrated["first_run"].splitlines() if line.startswith("applied ")] == migrations
    again = migrated["migrate"]()
    assert "applied" not in again and "the database is up to date" in again


def test_sql_uuid_v7_is_version_7(db):
    version, = db.execute("select uuid_extract_version(shared.uuid_v7())").fetchone()
    assert version == 7


def test_target_registry_matches_the_engine(db):
    targets, scopes = db.execute("select (select count(*) from league.targets), (select count(*) from league.target_scopes)").fetchone()
    assert targets == 46
    # overtime is a full-game question about the game only; touchdowns are player, team and game, every horizon
    assert db.execute("select array_agg(horizon::text) from league.target_scopes where target = 'overtime'").fetchone()[0] == ["full_game"]
    assert db.execute("select count(*) from league.target_scopes where target = 'touchdowns'").fetchone()[0] == 21
    # 40 single-subject targets × 7 horizons, 3 of player/team/game × 7, 2 of team/game × 7, and overtime's 1
    assert scopes == 40 * 7 + 3 * 21 + 2 * 14 + 1


def test_a_game_id_is_its_teams_and_week(db):
    seed(db)
    season, week, away, home = db.execute(
        "select season, week, away_team_id, home_team_id from league.games where game_id = %s", (GAME,)).fetchone()
    assert (season, week, away, home) == (2026, 5, "BAL", "ATL")
    refused(db, "insert into league.games (game_id, venue_id, kickoff_at) values ('2026_05_ATL_ATL', 'mercedes-benz-stadium', '2026-10-11 17:00+00')",
            match="games_check")
    refused(db, "insert into league.games (game_id, venue_id, kickoff_at) values ('2026_05_XYZ_ATL', 'mercedes-benz-stadium', '2026-10-11 17:00+00')",
            match="foreign key")


def test_a_kickoff_lies_inside_its_week(db):
    seed(db)
    refused(db, "insert into league.games (game_id, venue_id, kickoff_at) values ('2026_04_ATL_BAL', 'mercedes-benz-stadium', '2026-10-11 17:00+00')",
            match="outside its week")


def test_the_game_state_machine(db):
    seed(db)
    refused(db, "update league.games set status = 'final', away_score = 0, home_score = 0 where game_id = %s", (GAME,),
            match="cannot go from scheduled to final")
    refused(db, "update league.games set status = 'in_progress' where game_id = %s", (GAME,), match="games_check")
    kick_off(db)
    kicked_off_at, = db.execute("select kicked_off_at from league.games where game_id = %s", (GAME,)).fetchone()
    assert kicked_off_at is not None
    refused(db, "update league.games set status = 'scheduled', away_score = null, home_score = null where game_id = %s",
            (GAME,), match="cannot go from in_progress to scheduled")
    db.execute("""update league.games set status = 'final', away_score = 24, home_score = 27,
                    away_periods = '{7,3,7,7}', home_periods = '{10,7,3,7}' where game_id = %s""", (GAME,))
    reconciled, = db.execute("select periods_reconciled from league.games where game_id = %s", (GAME,)).fetchone()
    assert reconciled
    refused(db, "update league.games set home_score = 28 where game_id = %s", (GAME,), match="no longer changes")


def test_a_postponed_game_returns_with_a_new_kickoff(db):
    seed(db)
    db.execute("update league.games set status = 'postponed' where game_id = %s", (GAME,))
    refused(db, "update league.games set status = 'scheduled' where game_id = %s", (GAME,), match="new kickoff")
    db.execute("update league.games set status = 'scheduled', kickoff_at = '2026-10-14 00:15+00' where game_id = %s", (GAME,))
    assert db.execute("select status from league.games where game_id = %s", (GAME,)).fetchone()[0] == "scheduled"


def test_game_states_need_a_kickoff_rise_and_never_change(db):
    seed(db)
    refused(db, "insert into league.game_states (game_id, revision, observed_at, phase, period, seconds_remaining, away_score, home_score) values (%s, 1, now(), 'in_play', 1, 900, 0, 0)",
            (GAME,), match="no states while scheduled")
    kick_off(db)
    add_state(db, 3)
    add_state(db, 4)
    error = refused(db, "insert into league.game_states (game_id, revision, observed_at, phase, period, seconds_remaining, away_score, home_score) values (%s, 2, now(), 'in_play', 1, 900, 0, 0)",
                    (GAME,))
    assert "revision 4" in error
    refused(db, "update league.game_states set home_score = 14 where game_id = %s", (GAME,), match="written once")
    assert db.execute("select revision from league.game_states_current where game_id = %s", (GAME,)).fetchone()[0] == 4


def test_aliases_hold_one_meaning_per_spelling(db):
    seed(db)
    db.execute("insert into league.team_aliases values ('odds_api', 'Baltimore Ravens', 'BAL')")
    refused(db, "insert into league.team_aliases values ('odds_api', 'Baltimore Ravens', 'ATL')", match="team_aliases_pkey")
