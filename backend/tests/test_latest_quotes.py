"""markets.latest_quotes (0028): each book's newest quote on each line and side, kept by the writes, read by
markets.current_quotes. The view's answer must be exactly what 0003's definition (a sort of every quote) gave."""

import random
from datetime import UTC, datetime, timedelta

from conftest import DB, add_market, quote, seed, uuid7

# 0003's definition of markets.current_quotes, as the reference the table is held to.
ORIGINAL = """select distinct on (market_id, book_id, line, side)
                     quote_id, market_id, book_id, line, side, price, main, status, quoted_at, observed_at
                from markets.quotes
               order by market_id, book_id, line, side, observed_at desc, quote_id desc"""
COLUMNS = "quote_id, market_id, book_id, line, side, price, main, status, quoted_at, observed_at"
BOOKS = ("draftkings", "fanduel", "betmgm", "caesars", "espnbet")


def current(db):
    return sorted(db.execute(f"select {COLUMNS} from markets.current_quotes").fetchall())


def original(db):
    return sorted(db.execute(ORIGINAL).fetchall())


def write(db, rows):
    """One INSERT of [rows] (market, book, line, side, price, main, status, observed_at): one statement, as a batch is."""
    for book in {r[1] for r in rows}:
        db.execute("insert into markets.sportsbooks values (%s, %s) on conflict do nothing", (book, book.title()))
    values = ", ".join(["(%s, %s, %s, %s, %s, %s, %s, %s, now(), %s)"] * len(rows))
    params = [p for r in rows for p in (uuid7(), r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7])]
    db.execute(
        "insert into markets.quotes (quote_id, market_id, book_id, line, side, price, main, status, quoted_at, observed_at) "
        f"values {values}",
        params,
    )


def scatter(db, markets, count, seed_):
    """[count] quotes over [markets], out of order, with the same moment more than once, written in random batches."""
    rng = random.Random(seed_)
    t0 = datetime(2026, 11, 8, 12, 0, tzinfo=UTC)
    rows = [
        (
            rng.choice(markets), rng.choice(BOOKS), rng.choice((63.5, 64.5, 65.5, 66.5)), rng.choice(("yes", "no")),
            rng.choice((-130, -110, 100, 120)), rng.random() < 0.6, rng.choice(("active", "active", "withdrawn", "suspended")),
            t0 + timedelta(minutes=rng.randrange(0, 40)),     # 40 moments for hundreds of quotes: many ties
        )
        for _ in range(count)
    ]
    while rows:
        write(db, rows[: (n := rng.randint(1, 25))])
        rows = rows[n:]


def test_the_view_keeps_the_columns_it_had_and_is_read_from_the_table(db):
    columns = [c[0] for c in db.execute("select column_name from information_schema.columns "
                                        "where table_schema = 'markets' and table_name = 'current_quotes' "
                                        "order by ordinal_position").fetchall()]
    assert columns == [c.strip() for c in COLUMNS.split(",")]
    assert "latest_quotes" in db.execute("select pg_get_viewdef('markets.current_quotes'::regclass)").fetchone()[0]


def test_what_is_held_is_what_a_sort_of_every_quote_gave(db):
    seed(db)
    markets = [add_market(db, target=t) for t in ("rushing_yards", "receiving_yards", "passing_yards")]
    scatter(db, markets, 600, 20261108)
    assert db.execute("select count(*) from markets.quotes").fetchone()[0] == 600
    assert len(original(db)) < 600                                          # newer words did replace older ones
    assert current(db) == original(db)


def test_an_older_quote_written_later_does_not_replace_a_newer_one(db):
    seed(db)
    market = add_market(db)
    quote(db, market, "draftkings", 64.5, observed_at="now()")
    quote(db, market, "draftkings", 64.5, status="withdrawn", observed_at="now() - interval '1 hour'")   # late, and older
    held = db.execute("select status from markets.current_quotes where market_id = %s", (market,)).fetchall()
    assert held == [("active",)]
    assert current(db) == original(db)


def test_two_quotes_of_one_moment_keep_the_higher_quote_id_in_one_statement_or_two(db):
    seed(db)
    market = add_market(db)
    moment = datetime(2026, 11, 8, 12, 0, tzinfo=UTC)
    write(db, [(market, "fanduel", 64.5, "yes", -110, True, "active", moment),
               (market, "fanduel", 64.5, "yes", -120, True, "withdrawn", moment)])       # a tie inside one statement
    write(db, [(market, "fanduel", 64.5, "yes", -130, True, "suspended", moment)])        # and across statements
    assert current(db) == original(db)
    assert len(current(db)) == 1


def test_a_market_that_goes_takes_its_latest_quotes_with_it(db):
    seed(db)
    market = add_market(db)
    quote(db, market, "draftkings", 64.5)
    quote(db, market, "fanduel", 64.5)
    assert db.execute("select count(*) from markets.latest_quotes where market_id = %s", (market,)).fetchone()[0] == 2
    db.execute("delete from markets.markets where market_id = %s", (market,))
    assert db.execute("select count(*) from markets.latest_quotes where market_id = %s", (market,)).fetchone()[0] == 0


def test_the_migration_fills_the_table_from_the_quotes_already_written(db):
    """A database that has quotes when 0028 arrives (lab and prod have millions): back to 0003's state, write, apply it."""
    seed(db)
    db.execute("drop trigger keep_latest on markets.quotes")
    db.execute("create or replace view markets.current_quotes as select distinct on (market_id, book_id, line, side) * "
               "from markets.quotes order by market_id, book_id, line, side, observed_at desc, quote_id desc")
    db.execute("drop table markets.latest_quotes")
    db.execute("drop function markets.keep_latest_quotes()")
    markets = [add_market(db, target=t) for t in ("rushing_yards", "receiving_yards")]
    scatter(db, markets, 300, 7)
    before = original(db)

    db.execute((DB / "0028_latest_quotes.sql").read_text())

    assert current(db) == before == original(db)
    scatter(db, markets, 120, 8)                                           # and the trigger keeps it from here
    assert current(db) == original(db)


def test_the_main_line_rule_reads_the_same_through_the_table(db):
    """0009's markets.market_main_lines over the table, against the same rule written out over every quote."""
    seed(db)
    markets = [add_market(db, target=t) for t in ("rushing_yards", "receiving_yards", "passing_yards")]
    scatter(db, markets, 500, 99)
    rule = f"""with offered as (select market_id, line, book_id from ({ORIGINAL}) c where status = 'active' and main)
               select distinct on (per_line.market_id) per_line.market_id, per_line.line, per_line.books, per_market.books_of
                 from (select market_id, line, count(distinct book_id)::integer as books from offered group by market_id, line) per_line
                 join (select market_id, count(distinct book_id)::integer as books_of from offered group by market_id) per_market
                   using (market_id)
                order by per_line.market_id, per_line.books desc, per_line.line"""
    assert sorted(db.execute("select market_id, line, books, books_of from markets.market_main_lines").fetchall()) == \
        sorted(db.execute(rule).fetchall())
