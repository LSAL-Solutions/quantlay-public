-- Reference data: the league's teams, venues, players and weeks, every other source's spelling of them, and the
-- engine's target registry (docs/backend/domain-model.md §1, §2, §7).
--
-- shared   helpers every aggregate uses: UUID v7, the Realtime hint, the append-only guard
-- league   the league's entities; private: the app reads them through api views (0009)

create schema shared;
create schema league;
create schema api;
revoke all on schema shared, league from public;
alter default privileges revoke execute on functions from public;

-- ---- shared helpers ----

-- UUID v7 for the rare SQL-side insert; the Python workers generate their own. PostgreSQL 17 has no uuidv7().
create function shared.uuid_v7() returns uuid
language sql volatile set search_path = '' as $$
  select encode(set_bit(set_bit(overlay(uuid_send(gen_random_uuid())
           placing substring(int8send(floor(extract(epoch from clock_timestamp()) * 1000)::bigint) from 3)
           from 1 for 6), 52, 1), 53, 1), 'hex')::uuid
$$;

-- One Realtime hint (docs/backend/domain-model.md §8): the app re-reads on it, and on every rejoin. A database
-- without Realtime's schema yet (its first start) still writes; realtime.send itself never fails the write.
create function shared.broadcast(topic text, event text, payload jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if to_regprocedure('realtime.send(jsonb, text, text, boolean)') is not null then
    perform realtime.send(payload, event, topic, false);
  end if;
end $$;

-- Rows that are written once: an update is refused whoever asks.
create function shared.refuse_update() returns trigger
language plpgsql set search_path = '' as $$
begin
  raise exception '% rows are written once', tg_table_name using errcode = 'check_violation';
end $$;

-- ---- the engine's vocabulary ----

create type league.subject_kind as enum ('player', 'team', 'game');
create type league.horizon as enum ('full_game', 'first_half', 'second_half', 'q1', 'q2', 'q3', 'q4');
create type league.target_task as enum ('regression', 'classification');
create type league.target_units as enum ('yards', 'count', 'points', 'indicator');

-- What a forecast, market or outcome measures. The engine's registry (quantmodel src/__v2/market_targets.py
-- TARGET_SPECS) is the source; a change there is a new migration here.
create table league.targets (
  target text primary key check (target ~ '^[a-z][a-z0-9_]*$'),
  task league.target_task not null,
  units league.target_units not null,
  unique (target, task),
  check ((task = 'classification') = (units = 'indicator'))
);

-- Which subjects and horizons a target is legal for. Forecasts, markets and outcomes reference this, so an
-- illegal (target, subject, horizon) can't be stored.
create table league.target_scopes (
  target text not null references league.targets,
  subject_kind league.subject_kind not null,
  horizon league.horizon not null,
  primary key (target, subject_kind, horizon)
);

create temporary table registry (target text, task text, units text, levels text[], horizons text[]) on commit drop;
insert into registry values
  ('passing_yards', 'regression', 'yards', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('rushing_yards', 'regression', 'yards', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('receiving_yards', 'regression', 'yards', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('receptions', 'regression', 'count', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('passing_attempts', 'regression', 'count', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('completions', 'regression', 'count', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('passing_touchdowns', 'regression', 'count', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('interceptions_thrown', 'regression', 'count', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('defensive_interceptions', 'regression', 'count', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('rushing_attempts', 'regression', 'count', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('longest_completion', 'regression', 'yards', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('longest_rush', 'regression', 'yards', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('longest_reception', 'regression', 'yards', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('pass_rush_yards', 'regression', 'yards', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('rush_receiving_yards', 'regression', 'yards', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('pass_rush_receiving_yards', 'regression', 'yards', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('touchdowns', 'regression', 'count', '{player,team,game}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('anytime_touchdown', 'classification', 'indicator', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('first_touchdown', 'classification', 'indicator', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('last_touchdown', 'classification', 'indicator', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('sacks', 'regression', 'count', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('field_goals_made', 'regression', 'count', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('extra_points_made', 'regression', 'count', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('kicking_points', 'regression', 'points', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('team_points', 'regression', 'points', '{team}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('team_margin', 'regression', 'points', '{team}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('total_points', 'regression', 'points', '{game}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('home_points', 'regression', 'points', '{game}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('away_points', 'regression', 'points', '{game}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('home_margin', 'regression', 'points', '{game}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('total_odd', 'classification', 'indicator', '{game}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('both_score', 'classification', 'indicator', '{game}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('overtime', 'classification', 'indicator', '{game}', '{full_game}'),
  ('first_score', 'classification', 'indicator', '{team}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('last_score', 'classification', 'indicator', '{team}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('touchdown_yards', 'regression', 'yards', '{player,team,game}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('longest_touchdown', 'regression', 'yards', '{player,team,game}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('field_goal_attempts', 'regression', 'count', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('extra_point_attempts', 'regression', 'count', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('punts', 'regression', 'count', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('kickoffs', 'regression', 'count', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('punt_return_yards', 'regression', 'yards', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('kickoff_return_yards', 'regression', 'yards', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('return_touchdowns', 'regression', 'count', '{player}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('block_attempts', 'regression', 'count', '{team,game}', '{full_game,first_half,second_half,q1,q2,q3,q4}'),
  ('successful_blocks', 'regression', 'count', '{team,game}', '{full_game,first_half,second_half,q1,q2,q3,q4}')
;
insert into league.targets (target, task, units)
select target, task::league.target_task, units::league.target_units from registry;
insert into league.target_scopes (target, subject_kind, horizon)
select r.target, l::league.subject_kind, h::league.horizon from registry r, unnest(r.levels) l, unnest(r.horizons) h;

-- ---- teams, venues, players ----

create table league.teams (
  team_id text primary key check (team_id ~ '^[A-Z]{2,3}$'),   -- nflverse code: LA is the Rams
  name text not null check (name ~ '\S'),                      -- Atlanta Falcons
  nickname text not null check (nickname ~ '\S'),              -- Falcons
  conference text not null check (conference in ('AFC', 'NFC')),
  division text not null check (division in ('North', 'South', 'East', 'West'))
);

create table league.venues (
  venue_id text primary key check (venue_id ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),   -- mercedes-benz-stadium
  name text not null check (name ~ '\S'),
  city text not null check (city ~ '\S'),
  roof text not null check (roof in ('outdoors', 'dome', 'open', 'closed')),
  surface text,
  latitude double precision not null check (latitude between -90 and 90),
  longitude double precision not null check (longitude between -180 and 180),
  timezone text not null check (timezone ~ '^[A-Za-z_]+/[A-Za-z_/]+$')
);

create table league.players (
  player_id text primary key check (player_id ~ '^00-\d{7}$'),   -- GSIS id
  name text not null check (name ~ '\S'),
  position text check (position ~ '^[A-Z]{1,4}$'),
  updated_at timestamptz not null default now()
);
create extension if not exists pg_trgm with schema shared;
create index players_name on league.players using gin (name shared.gin_trgm_ops);

-- ---- every other source's spelling (owner: a translation table, not a metadata column) ----

-- One meaning per spelling per source: an ambiguous mapping can't be inserted, so a worker refuses rather than
-- guesses. ESPN LAR → LA, WSH → WAS; the Odds API's full names; TensorLens node codes.
create table league.team_aliases (
  source text not null check (source ~ '^[a-z][a-z0-9_]*$'),
  alias text not null check (alias ~ '\S'),
  team_id text not null references league.teams,
  primary key (source, alias)
);

create table league.player_aliases (
  source text not null check (source ~ '^[a-z][a-z0-9_]*$'),
  external_id text not null check (external_id ~ '\S'),       -- an ESPN athlete id, an Odds API name, …
  player_id text not null references league.players,
  primary key (source, external_id)
);
create index player_aliases_player on league.player_aliases (player_id);

-- ---- weeks and rosters ----

-- A week's state (upcoming, in play, settled) is derived from its games (api.weeks), never stored.
create table league.weeks (
  season smallint not null check (season between 1999 and 2100),
  week smallint not null check (week between 1 and 22),
  season_type text not null check (season_type in ('REG', 'POST')),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  primary key (season, week),
  check (starts_at < ends_at),
  check (season < 2021 or (season_type = 'POST') = (week > 18))   -- 18-week seasons since 2021
);

-- Who is on a team for a week (nflverse weekly rosters): answers "who plays in this game".
create table league.roster_entries (
  season smallint not null,
  week smallint not null,
  team_id text not null references league.teams,
  player_id text not null references league.players,
  status text not null check (status ~ '^[A-Z0-9]{2,4}$'),     -- ACT, RES, INA, DEV, …
  position text check (position ~ '^[A-Z]{1,4}$'),
  primary key (season, week, team_id, player_id),
  foreign key (season, week) references league.weeks
);
create index roster_entries_player on league.roster_entries (player_id, season, week);

-- ---- who writes ----

grant usage on schema shared, league to reference_worker, live_worker, odds_worker, forecast_worker,
  insight_writer, outcome_worker, context_worker;
-- Every worker resolves ids against the league's tables, these and the later migrations' alike.
grant select on all tables in schema league to reference_worker, live_worker, odds_worker, forecast_worker,
  insight_writer, outcome_worker, context_worker;
alter default privileges in schema league grant select on tables to reference_worker, live_worker, odds_worker,
  forecast_worker, insight_writer, outcome_worker, context_worker;
grant insert, update on league.teams, league.venues, league.players, league.team_aliases, league.player_aliases,
  league.weeks to reference_worker;
grant insert, update, delete on league.roster_entries to reference_worker;
grant insert on league.player_aliases to odds_worker, live_worker;   -- a name or athlete id first seen at ingest
grant execute on function shared.uuid_v7() to reference_worker, live_worker, odds_worker, forecast_worker,
  insight_writer, outcome_worker, context_worker, account_service;
