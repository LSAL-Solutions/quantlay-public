"""Markets, the one main-line rule, outcomes and settlement (§3 Market, Outcome; §5.3–5.5)."""

from conftest import CHANCE, GAME, add_forecast, add_market, chance, kick_off, quote, refused, seed


def main_line(db, market):
    return db.execute("select line, books, books_of from markets.market_main_lines where market_id = %s",
                      (market,)).fetchone()


def test_the_main_line_is_the_most_books_main_line(db):
    seed(db)
    market = add_market(db)
    for book in ("draftkings", "fanduel", "betmgm"):
        quote(db, market, book, 64.5)
    for book in ("caesars", "espnbet"):
        quote(db, market, book, 65.5)
    quote(db, market, "pointsbet", 70.5, main=False)          # an alternate never counts
    assert main_line(db, market) == (64.5, 3, 5)


def test_a_tie_takes_the_lower_line(db):
    seed(db)
    market = add_market(db)
    quote(db, market, "draftkings", 65.5)
    quote(db, market, "fanduel", 64.5)
    assert main_line(db, market)[0] == 64.5


def test_only_a_books_newest_active_quote_counts(db):
    seed(db)
    market = add_market(db)
    quote(db, market, "draftkings", 64.5, observed_at="now() - interval '1 hour'")
    quote(db, market, "fanduel", 64.5, observed_at="now() - interval '1 hour'")
    quote(db, market, "betmgm", 65.5)
    quote(db, market, "draftkings", 64.5, status="withdrawn")   # newer word: gone
    quote(db, market, "fanduel", 64.5, status="suspended")
    assert main_line(db, market) == (65.5, 1, 1)


def test_a_market_closes_and_takes_no_more_quotes(db):
    seed(db)
    market = add_market(db)
    quote(db, market, "draftkings", 64.5)
    db.execute("update markets.markets set status = 'closed' where market_id = %s", (market,))
    refused(db, "insert into markets.quotes (quote_id, market_id, book_id, line, side, price, main, status, quoted_at) "
                "values (shared.uuid_v7(), %s, 'draftkings', 64.5, 'yes', -110, true, 'active', now())", (market,),
            match="no more quotes")
    refused(db, "update markets.markets set status = 'open' where market_id = %s", (market,),
            match="cannot go from closed to open")
    refused(db, "update markets.markets set target = 'receptions' where market_id = %s", (market,),
            match="definition does not change")
    refused(db, "update markets.quotes set price = -120 where market_id = %s", (market,), match="written once")


def test_a_market_definition_is_legal_and_unique(db):
    seed(db)
    add_market(db)
    refused(db, "insert into markets.markets (market_id, game_id, subject_kind, player_id, target, horizon, comparator, "
                "settlement) values (shared.uuid_v7(), %s, 'player', '00-0039917', 'rushing_yards', 'full_game', 'over', "
                "'push_at_line')", (GAME,), match="markets_game_id_subject_key")
    refused(db, "insert into markets.markets (market_id, game_id, subject_kind, player_id, target, horizon, comparator, "
                "settlement) values (shared.uuid_v7(), %s, 'player', '00-0039917', 'rushing_yards', 'full_game', 'over', "
                "'tie_push')", (GAME,), match="markets_check")
    refused(db, "insert into markets.markets (market_id, game_id, subject_kind, target, horizon, comparator, settlement) "
                "values (shared.uuid_v7(), %s, 'game', 'team_margin', 'full_game', 'wins', 'tie_push')", (GAME,),
            match="target_scopes")                      # team_margin is a team's question


def outcome(db, value, *, target="rushing_yards", player="00-0039917", team=None, task="regression", status="provisional"):
    kind = "player" if player else "team"
    db.execute("""insert into league.outcomes (game_id, subject_kind, player_id, team_id, target, task, horizon, value,
                                               status, source, observed_at)
                  values (%s, %s, %s, %s, %s, %s, 'full_game', %s, %s, 'espn_box_score', now())""",
               (GAME, kind, player, team, target, task, value, status))


def settled(db, market):
    return dict(db.execute("select line, result::text from markets.line_settlements where market_id = %s", (market,)).fetchall())


def test_lines_settle_by_their_outcome_and_rule(db):
    seed(db)
    over = add_market(db)
    for line in (64.5, 72, 80.5):
        quote(db, over, "draftkings", line, main=False)
    win = add_market(db, target="team_margin", player=None, team="ATL", comparator="wins", settlement="tie_push")
    quote(db, win, "draftkings", 0)
    assert settled(db, over) == {64.5: None, 72: None, 80.5: None}     # pending until there is an outcome
    outcome(db, 72)
    outcome(db, 0, target="team_margin", player=None, team="ATL")
    assert settled(db, over) == {64.5: "yes", 72: "push", 80.5: "no"}
    assert settled(db, win) == {0: "push"}


def test_an_official_outcome_never_goes_back(db):
    seed(db)
    outcome(db, 72)
    db.execute("update league.outcomes set value = 74, status = 'official', source = 'nflverse_pbp' where game_id = %s", (GAME,))
    refused(db, "update league.outcomes set status = 'provisional' where game_id = %s", (GAME,), match="stays official")
    refused(db, "update league.outcomes set value = 75 where game_id = %s", (GAME,), match="revision 2")
    db.execute("update league.outcomes set value = 75, revision = 2 where game_id = %s", (GAME,))
    refused(db, "insert into league.outcomes (game_id, subject_kind, player_id, target, task, horizon, value, status, "
                "source, observed_at) values (%s, 'player', '00-0039917', 'anytime_touchdown', 'classification', "
                "'full_game', 2, 'provisional', 'espn_box_score', now())", (GAME,), match="outcomes_check")


def test_a_void_market_settles_void(db):
    seed(db)
    market = add_market(db)
    quote(db, market, "draftkings", 64.5)
    kick_off(db)
    db.execute("update markets.markets set status = 'closed' where market_id = %s", (market,))
    refused(db, "update markets.markets set status = 'void' where market_id = %s", (market,), match="markets_check")
    db.execute("update markets.markets set status = 'void', void_reason = 'did not play' where market_id = %s", (market,))
    assert settled(db, market) == {64.5: "void"}


def test_a_games_markets_are_the_open_ones_a_book_quotes_now(db):
    """api.game_markets (0016): what the engines read before they forecast; a market no book quotes now, or a closed
    one, is not there."""
    seed(db)
    quoted, withdrawn, closed = add_market(db), add_market(db, target="receptions"), add_market(db, target="rushing_attempts")
    quote(db, quoted, "draftkings", 64.5)
    quote(db, withdrawn, "draftkings", 4.5, observed_at="now() - interval '1 hour'")
    quote(db, withdrawn, "draftkings", 4.5, status="withdrawn")
    quote(db, closed, "draftkings", 15.5)
    db.execute("update markets.markets set status = 'closed' where market_id = %s", (closed,))
    rows = db.execute("select market_id, subject_kind::text, player_id, target, horizon::text, main_line "
                      "from api.game_markets where game_id = %s", (GAME,)).fetchall()
    assert rows == [(quoted, "player", "00-0039917", "rushing_yards", "full_game", 64.5)]   # with the books' main line


def test_the_board_counts_each_books_lines_and_the_ones_a_forecast_answers(db):
    """api.forecast_board (0021): the old reading's coverage. A book line is one book's active line on one market (both
    sides count once); a withdrawn quote is off the board; a line is answered when the forecast reads it."""
    seed(db)
    forecast = add_forecast(db)
    rushing, receptions = add_market(db), add_market(db, target="receptions")
    quote(db, rushing, "draftkings", 64.5)
    quote(db, rushing, "draftkings", 64.5, side="no")
    quote(db, rushing, "fanduel", 65.5)
    quote(db, rushing, "fanduel", 64.5, main=False)
    quote(db, receptions, "betmgm", 4.5, observed_at="now() - interval '1 hour'")
    quote(db, receptions, "betmgm", 4.5, status="withdrawn")
    db.execute(f"""insert into forecasting.line_readouts (forecast_id, game_id, market_id, line, yes, no, push)
                   values (%s, %s, %s, 64.5, {CHANCE}, {CHANCE}, {CHANCE})""",
               (forecast, GAME, rushing, *chance(0.57), *chance(0.43), *chance(0.0)))
    db.execute("select forecasting.publish(%s)", (forecast,))
    board = db.execute("select books, lines, answered from api.forecast_board where forecast_id = %s",
                       (forecast,)).fetchone()
    assert board == (2, 3, [{"target": "rushing_yards", "horizon": "full_game", "lines": 2}])
