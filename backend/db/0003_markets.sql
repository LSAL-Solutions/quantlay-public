-- Markets and their quotes (docs/backend/domain-model.md §3 Market; §5.3, §5.5).
--
-- A market is one book-independent question about a subject: Bijan Robinson, rushing yards, full game, over. The
-- line belongs to each quote, so a ladder of lines shares one market. The Odds API's market keys map to (target,
-- horizon) once, at ingest, and a spread is stored as a margin threshold (team_margin > line) for its subject team.
-- A quote is written once; a book's change is a new row, and its newest row is its current status.

create schema markets;
revoke all on schema markets from public;

create type markets.comparator as enum ('over', 'under', 'at_least', 'at_most', 'equals', 'wins');
create type markets.settlement_rule as enum ('boolean_question', 'push_at_line', 'tie_push');
create type markets.market_status as enum ('open', 'closed', 'settled', 'void');
create type markets.quote_side as enum ('yes', 'no');
create type markets.quote_status as enum ('active', 'suspended', 'withdrawn');

create table markets.sportsbooks (
  book_id text primary key check (book_id ~ '^[a-z0-9_]+$'),   -- the Odds API's key: draftkings, williamhill_us
  name text not null check (name ~ '\S')
);

create table markets.markets (
  market_id uuid primary key check (uuid_extract_version(market_id) = 7),
  game_id text not null references league.games,
  -- Subject: a player, a team, or the game itself.
  subject_kind league.subject_kind not null,
  player_id text references league.players,
  team_id text references league.teams,
  subject_key text generated always as (coalesce(player_id, team_id, 'game')) stored,
  target text not null,
  horizon league.horizon not null,
  comparator markets.comparator not null,
  settlement markets.settlement_rule not null,
  status markets.market_status not null default 'open',
  opened_at timestamptz not null default now(),
  closed_at timestamptz,
  settled_at timestamptz,
  voided_at timestamptz,
  void_reason text,
  foreign key (target, subject_kind, horizon) references league.target_scopes,
  unique (game_id, subject_key, target, horizon, comparator, settlement),
  unique (market_id, game_id),
  check (case subject_kind when 'player' then player_id is not null and team_id is null
                           when 'team' then team_id is not null and player_id is null
                           else player_id is null and team_id is null end),
  check (settlement <> 'tie_push' or comparator = 'wins'),
  check (settlement <> 'push_at_line' or comparator in ('over', 'under')),
  check (status <> 'void' or (voided_at is not null and coalesce(void_reason ~ '\S', false)))
);
create index markets_game on markets.markets (game_id, horizon, target);
create index markets_player on markets.markets (player_id, target) where player_id is not null;

-- §5.3: OPEN → CLOSED (kickoff) → SETTLED (its outcomes are official); OPEN | CLOSED → VOID (a cancelled game, a
-- player who did not play). The definition never changes (subject_key is generated, so a BEFORE trigger can't
-- see it). Entering a state stamps its time.
create function markets.guard_market() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    if new.status <> 'open' then
      raise exception 'a market opens open' using errcode = 'check_violation';
    end if;
    return new;
  end if;
  if (to_jsonb(new) - '{status,closed_at,settled_at,voided_at,void_reason,subject_key}'::text[])
     is distinct from (to_jsonb(old) - '{status,closed_at,settled_at,voided_at,void_reason,subject_key}'::text[]) then
    raise exception 'market %''s definition does not change', old.market_id using errcode = 'check_violation';
  end if;
  if new.status is distinct from old.status and not (old.status, new.status) in (
       ('open'::markets.market_status, 'closed'::markets.market_status), ('closed', 'settled'),
       ('open', 'void'), ('closed', 'void')) then
    raise exception 'market % cannot go from % to %', old.market_id, old.status, new.status using errcode = 'check_violation';
  end if;
  case new.status
    when 'closed' then new.closed_at := coalesce(new.closed_at, now());
    when 'settled' then new.settled_at := coalesce(new.settled_at, now());
    when 'void' then new.voided_at := coalesce(new.voided_at, now());
    else null;
  end case;
  return new;
end $$;
create trigger guard before insert or update on markets.markets for each row execute function markets.guard_market();

create table markets.quotes (
  quote_id uuid primary key check (uuid_extract_version(quote_id) = 7),
  market_id uuid not null references markets.markets on delete cascade,
  book_id text not null references markets.sportsbooks,
  line numeric(6, 1) not null check (line * 2 = trunc(line * 2)),   -- the half-point lattice; sacks too
  side markets.quote_side not null,            -- yes: the market's question holds at this line; no: it doesn't
  price integer not null check (abs(price) >= 100),   -- American odds; stored, never served (win-only)
  main boolean not null,                       -- the book offers this line as its main line
  status markets.quote_status not null,
  quoted_at timestamptz not null,              -- the book's own time for it
  observed_at timestamptz not null default now()
);
create index quotes_current on markets.quotes (market_id, book_id, line, side, observed_at desc, quote_id desc);

-- Quotes are taken while the market is open: none after kickoff for the pregame read.
create function markets.guard_quote() returns trigger
language plpgsql set search_path = '' as $$
declare market_status markets.market_status;
begin
  select status into market_status from markets.markets where market_id = new.market_id for share;
  if market_status <> 'open' then
    raise exception 'market % is %: no more quotes', new.market_id, market_status using errcode = 'check_violation';
  end if;
  return new;
end $$;
create trigger guard before insert on markets.quotes for each row execute function markets.guard_quote();
create trigger written_once before update on markets.quotes for each row execute function shared.refuse_update();

-- Each book's newest word on each line and side.
create view markets.current_quotes as
  select distinct on (market_id, book_id, line, side) *
    from markets.quotes
   order by market_id, book_id, line, side, observed_at desc, quote_id desc;

-- The one main-line rule (owner, 2026-10-12): the line the most distinct books offer as their main line with an
-- active quote; on a tie, the lower line. books_of counts the books with any active main line on the market.
create view markets.market_main_lines as
  with offered as (
    select market_id, line, book_id from markets.current_quotes where status = 'active' and main
  )
  select distinct on (per_line.market_id) per_line.market_id, per_line.line, per_line.books, per_market.books_of
    from (select market_id, line, count(distinct book_id)::integer as books from offered group by market_id, line) per_line
    join (select market_id, count(distinct book_id)::integer as books_of from offered group by market_id) per_market
      using (market_id)
   order by per_line.market_id, per_line.books desc, per_line.line;

-- ---- who writes ----

grant usage on schema markets to odds_worker, forecast_worker, insight_writer, outcome_worker;
grant select on all tables in schema markets to odds_worker, forecast_worker, insight_writer, outcome_worker;
grant insert, update on markets.sportsbooks to odds_worker;
grant insert, update on markets.markets to odds_worker;      -- open, close at kickoff, void a cancelled game
grant update on markets.markets to outcome_worker;           -- settle; void a player who did not play
grant insert on markets.quotes to odds_worker;
