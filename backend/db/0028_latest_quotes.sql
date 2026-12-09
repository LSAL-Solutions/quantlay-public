-- 0028: each book's newest word on each line and side, kept, not recomputed.
--
-- markets.current_quotes found it by sorting every quote ever written: 1.7 million rows after three weeks, and about
-- 80,000 more a day. Everything that asks what a book offers went through it, whichever game it was asking about: the
-- main-line rule, quoted_lines, the forecast board, the prop counts, the Props tab's books. A game page's "lean at each
-- main line" read took 1.0 s in lab and ran past the data API's 8 s statement timeout in prod (2026-11-08: HTTP 500,
-- `canceling statement due to statement timeout`, on every game), so no game page loaded ("This game has not arrived.")
-- and no props showed. The cost grew with the season; it was never going to stay under the limit.
--
-- latest_quotes holds one row per (market, book, line, side): the quote with the newest observed_at, a tie to the
-- highest quote_id (the order the view used). Writing quotes keeps it current, in the same transaction; quotes are still
-- written once and never updated, and a market that goes takes its rows with it. markets.current_quotes is now a view
-- over it with the same columns, so every view built on it is unchanged and reads about a fifth of the rows, the active
-- main-line ones from an index of their own (lab: the lean read 1,009 ms -> 73 ms, the rest to a few ms).

create table markets.latest_quotes (
  quote_id uuid not null,
  market_id uuid not null references markets.markets on delete cascade,
  book_id text not null,
  line numeric(6, 1) not null,
  side markets.quote_side not null,
  price integer not null,
  main boolean not null,
  status markets.quote_status not null,
  quoted_at timestamptz not null,
  observed_at timestamptz not null,
  primary key (market_id, book_id, line, side)
);
comment on table markets.latest_quotes is
  'Each book''s newest quote on each line and side of each market, kept by a trigger on markets.quotes; markets.current_quotes reads it.';
-- the main-line rule reads the active main quotes; quoted_lines reads the active ones
create index latest_quotes_main on markets.latest_quotes (market_id, line, book_id) where status = 'active' and main;
create index latest_quotes_active on markets.latest_quotes (market_id, line, book_id) include (main) where status = 'active';

-- A write's quotes: for each (market, book, line, side) the newest of them, kept when it is newer than what is held.
create function markets.keep_latest_quotes() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into markets.latest_quotes (quote_id, market_id, book_id, line, side, price, main, status, quoted_at, observed_at)
  select distinct on (market_id, book_id, line, side)
         quote_id, market_id, book_id, line, side, price, main, status, quoted_at, observed_at
    from written
   order by market_id, book_id, line, side, observed_at desc, quote_id desc
  on conflict (market_id, book_id, line, side) do update
     set quote_id = excluded.quote_id, price = excluded.price, main = excluded.main, status = excluded.status,
         quoted_at = excluded.quoted_at, observed_at = excluded.observed_at
   where (excluded.observed_at, excluded.quote_id) > (markets.latest_quotes.observed_at, markets.latest_quotes.quote_id);
  return null;
end $$;
revoke all on function markets.keep_latest_quotes() from public;
-- Taken before the quotes are read below, so a quote written while this migration runs is in one or the other.
create trigger keep_latest after insert on markets.quotes referencing new table as written
  for each statement execute function markets.keep_latest_quotes();

-- The quotes already written.
insert into markets.latest_quotes (quote_id, market_id, book_id, line, side, price, main, status, quoted_at, observed_at)
select distinct on (market_id, book_id, line, side)
       quote_id, market_id, book_id, line, side, price, main, status, quoted_at, observed_at
  from markets.quotes
 order by market_id, book_id, line, side, observed_at desc, quote_id desc;
analyze markets.latest_quotes;

-- Each book's newest word on each line and side (0003's definition, now read from the table).
create or replace view markets.current_quotes as
  select quote_id, market_id, book_id, line, side, price, main, status, quoted_at, observed_at
    from markets.latest_quotes;
