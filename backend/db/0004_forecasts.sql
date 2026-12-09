-- Forecasts (docs/backend/domain-model.md §3 Forecast, §4, §5.2, §11.2).
--
-- A forecast is the engine's marginal output for one game: a distribution per subject × target × horizon, about
-- 8,400 rows, written with it in one transaction and never changed (the stated size exception). Its graph stays in
-- its release (bundle_id, model_revision); forecast_entities maps the release's node ids to players and teams, so
-- no graph is copied here. What the pages need from the distributions, and that SQL would recompute on every read,
-- is stored once with the forecast: a summary per horizon and a readout per quoted line. The worker computes both
-- with the one Distribution implementation (the engine's quantile CDF), in Python.

create schema forecasting;
revoke all on schema forecasting from public;

-- ---- value objects ----

-- A chance as the engine's CDF reads it out: a point, or only bounds where the quantiles don't resolve the tail,
-- or unavailable with the reason. status is available (a point), bounded (bounds only) or why there is neither.
create type forecasting.chance_parts as (point double precision, lower double precision, upper double precision,
                                         status text, method text);
create function forecasting.chance_ok(c forecasting.chance_parts) returns boolean
language sql immutable strict parallel safe set search_path = '' as $$
  select coalesce(c.status ~ '^[a-z][a-z0-9_]*$'
                  and (c.method is null or c.method ~ '^[a-z][a-z0-9_]*$')
                  and (c.lower is null) = (c.upper is null)
                  and (c.lower is null or (0 <= c.lower and c.lower <= c.upper and c.upper <= 1))
                  and (c.point is null or (c.lower = c.point and c.upper = c.point))
                  and (c.status = 'available') = (c.point is not null)
                  and (c.status = 'bounded') = (c.point is null and c.lower is not null), false)
$$;
create domain forecasting.chance as forecasting.chance_parts check (forecasting.chance_ok(value));

-- A distribution's middle, likely (25th–75th) and range (10th–90th), floored at zero for counts and scores.
create type forecasting.range_parts as (middle double precision, likely_low double precision,
                                        likely_high double precision, low double precision, high double precision);
create function forecasting.range_ok(r forecasting.range_parts) returns boolean
language sql immutable strict parallel safe set search_path = '' as $$
  select coalesce(r.low <= r.likely_low and r.likely_low <= r.middle and r.middle <= r.likely_high
                  and r.likely_high <= r.high, false)
$$;
create domain forecasting.likely_range as forecasting.range_parts check (forecasting.range_ok(value));
-- Pure; a domain check runs as the writer.
grant execute on function forecasting.chance_ok(forecasting.chance_parts), forecasting.range_ok(forecasting.range_parts)
  to public;

-- ---- the forecast ----

create type forecasting.forecast_kind as enum ('pregame', 'live');
create type forecasting.forecast_status as enum ('computed', 'published', 'superseded', 'retracted');

create table forecasting.forecasts (
  forecast_id uuid primary key check (uuid_extract_version(forecast_id) = 7),
  game_id text not null references league.games,
  kind forecasting.forecast_kind not null,
  state_revision integer,                       -- a live forecast's game state; a pregame one has none
  status forecasting.forecast_status not null default 'computed',
  prediction_digest text not null unique check (prediction_digest ~ '^[a-f0-9]{64}$'),
  bundle_id text not null check (bundle_id ~ '\S'),           -- the release: its graph, weights and features
  model_revision text not null check (model_revision ~ '\S'),
  engine_revision text not null check (engine_revision ~ '\S'),
  native_sha256 text not null check (native_sha256 ~ '^[a-f0-9]{64}$'),       -- the engine's exact output
  completion_receipt_sha256 text not null check (completion_receipt_sha256 ~ '^[a-f0-9]{64}$'),
  forecast_time timestamptz,                    -- the query cutoff: what the engine could know
  source_availability text not null
    check (source_availability in ('unknown', 'verified_historical', 'retrospective_original_times_unverified')),
  calibrated boolean not null,
  production_qualified boolean not null,
  provenance jsonb not null default '{}' check (jsonb_typeof(provenance) = 'object'),   -- the engine's other ids
  computed_at timestamptz not null,
  published_at timestamptz,
  superseded_at timestamptz,
  retracted_at timestamptz,
  retraction_reason text,
  foreign key (game_id, state_revision) references league.game_states (game_id, revision),
  unique (forecast_id, game_id),
  unique (forecast_id, game_id, kind),
  check ((kind = 'live') = (state_revision is not null)),
  check (status = 'computed' or published_at is not null),
  check (status <> 'superseded' or superseded_at is not null),
  check (status <> 'retracted' or (retracted_at is not null and coalesce(retraction_reason ~ '\S', false)))
);
create index forecasts_game on forecasting.forecasts (game_id, kind, status);

-- §5.2: COMPUTED → PUBLISHED → SUPERSEDED | RETRACTED; an operator may also retract a superseded one. What the
-- engine said never changes. Entering a state stamps its time.
create function forecasting.guard_forecast() returns trigger
language plpgsql set search_path = '' as $$
declare lifecycle text[] := '{status,published_at,superseded_at,retracted_at,retraction_reason}';
begin
  if tg_op = 'INSERT' then
    if new.status <> 'computed' then
      raise exception 'a forecast starts computed' using errcode = 'check_violation';
    end if;
    return new;
  end if;
  if (to_jsonb(new) - lifecycle) is distinct from (to_jsonb(old) - lifecycle) then
    raise exception 'forecast % is written once', old.forecast_id using errcode = 'check_violation';
  end if;
  if new.status is distinct from old.status and not (old.status, new.status) in (
       ('computed'::forecasting.forecast_status, 'published'::forecasting.forecast_status),
       ('published', 'superseded'), ('published', 'retracted'), ('superseded', 'retracted')) then
    raise exception 'forecast % cannot go from % to %', old.forecast_id, old.status, new.status
      using errcode = 'check_violation';
  end if;
  case new.status
    when 'published' then new.published_at := coalesce(new.published_at, now());
    when 'superseded' then new.superseded_at := coalesce(new.superseded_at, now());
    when 'retracted' then new.retracted_at := coalesce(new.retracted_at, now());
    else null;
  end case;
  return new;
end $$;
create trigger guard before insert or update on forecasting.forecasts
  for each row execute function forecasting.guard_forecast();

-- The release's nodes, as each forecast publishes them: the only bridge from a node id (G:ATL:person:00-0039917)
-- to a player or team. Coaches and units have neither.
create table forecasting.forecast_entities (
  forecast_id uuid not null references forecasting.forecasts on delete cascade,
  node_id text not null check (node_id ~ '\S'),
  node_type text not null check (node_type ~ '^[a-z][a-z0-9_]*$'),
  family text,
  role text,
  player_id text references league.players,
  team_id text references league.teams,
  name text,
  primary key (forecast_id, node_id)
);
create unique index forecast_entities_player on forecasting.forecast_entities (forecast_id, player_id)
  where player_id is not null;
create trigger written_once before update on forecasting.forecast_entities
  for each row execute function shared.refuse_update();

-- One distribution per subject × target × horizon: seven increasing quantiles for a regression target, a
-- probability for a classification target, neither when unavailable (status says why). A live forecast also
-- carries each horizon's value so far, and whether the horizon is over.
create table forecasting.distributions (
  forecast_id uuid not null,
  node_id text not null,
  subject_kind league.subject_kind not null,
  player_id text references league.players,
  team_id text references league.teams,
  subject_key text generated always as (coalesce(player_id, team_id, 'game')) stored,
  target text not null,
  task league.target_task not null,
  horizon league.horizon not null,
  status text not null check (status ~ '^[a-z][a-z0-9_]*$'),
  training_support integer not null check (training_support >= 0),
  q05 double precision,
  q10 double precision,
  q25 double precision,
  q50 double precision,
  q75 double precision,
  q90 double precision,
  q95 double precision,
  probability double precision,
  observed_value double precision,
  scope_closed boolean not null default false,
  primary key (forecast_id, subject_key, target, horizon),
  foreign key (forecast_id, node_id) references forecasting.forecast_entities on delete cascade,
  foreign key (target, task) references league.targets (target, task),
  foreign key (target, subject_kind, horizon) references league.target_scopes,
  check (case subject_kind when 'player' then player_id is not null and team_id is null
                           when 'team' then team_id is not null and player_id is null
                           else player_id is null and team_id is null end),
  check (case when status <> 'available' then
                num_nonnulls(q05, q10, q25, q50, q75, q90, q95, probability) = 0
              when task = 'classification' then
                probability between 0 and 1 and num_nonnulls(q05, q10, q25, q50, q75, q90, q95) = 0
              else
                probability is null and num_nonnulls(q05, q10, q25, q50, q75, q90, q95) = 7
                and q05 <= q10 and q10 <= q25 and q25 <= q50 and q50 <= q75 and q75 <= q90 and q90 <= q95 end),
  check (not scope_closed or observed_value is not null)
);
create trigger written_once before update on forecasting.distributions
  for each row execute function shared.refuse_update();

-- ---- what pages read, derived once ----

-- Per horizon: who wins, the tie, overtime, who scores first, and the score and total ranges. The landing hero,
-- the week board and the header rotation read these for up to 16 games at once.
create table forecasting.forecast_summaries (
  forecast_id uuid not null references forecasting.forecasts on delete cascade,
  horizon league.horizon not null,
  home_win forecasting.chance not null,
  away_win forecasting.chance not null,
  tie forecasting.chance not null,
  overtime forecasting.chance not null,
  home_first_score forecasting.chance not null,
  away_first_score forecasting.chance not null,
  home_points forecasting.likely_range,
  away_points forecasting.likely_range,
  total_points forecasting.likely_range,
  home_touchdowns forecasting.likely_range,
  away_touchdowns forecasting.likely_range,
  primary key (forecast_id, horizon)
);
create trigger written_once before update on forecasting.forecast_summaries
  for each row execute function shared.refuse_update();

-- The chance at each quoted line of a market: yes (its question holds), no, and push. A line quoted after the
-- forecast was published gets its readout then; nothing is rewritten. The lean is the likelier of yes and no.
create table forecasting.line_readouts (
  forecast_id uuid not null,
  game_id text not null,
  market_id uuid not null,
  line numeric(6, 1) not null check (line * 2 = trunc(line * 2)),
  yes forecasting.chance not null,
  no forecasting.chance not null,
  push forecasting.chance not null,
  lean_side markets.quote_side generated always as (
    case when (yes).point is null or (no).point is null then null
         when (yes).point >= (no).point then 'yes'::markets.quote_side else 'no'::markets.quote_side end) stored,
  lean_per100 double precision generated always as (
    case when (yes).point is null or (no).point is null then null
         else 100 * greatest((yes).point, (no).point) end) stored,
  written_at timestamptz not null default now(),
  primary key (forecast_id, market_id, line),
  foreign key (forecast_id, game_id) references forecasting.forecasts (forecast_id, game_id) on delete cascade,
  foreign key (market_id, game_id) references markets.markets (market_id, game_id)
);
create index line_readouts_lean on forecasting.line_readouts (forecast_id, lean_per100 desc nulls last);
create index line_readouts_market on forecasting.line_readouts (market_id, line);
create trigger written_once before update on forecasting.line_readouts
  for each row execute function shared.refuse_update();

create function forecasting.announce_line_readouts() returns trigger
language plpgsql security definer set search_path = '' as $$
declare game text;
begin
  for game in select distinct game_id from written loop
    perform shared.broadcast('game:' || game, 'lines', jsonb_build_object('game_id', game));
  end loop;
  return null;
end $$;
create trigger announce after insert on forecasting.line_readouts referencing new table as written
  for each statement execute function forecasting.announce_line_readouts();

-- ---- which forecast is current ----

-- One tiny row per game and kind points at the current forecast. Publishing moves it in the same transaction
-- (the only cross-aggregate write). A retraction leaves it pointing at nothing until the next publish.
create table forecasting.forecast_selections (
  game_id text not null references league.games,
  kind forecasting.forecast_kind not null,
  forecast_id uuid,
  revision bigint not null check (revision >= 1),
  selected_at timestamptz not null,
  primary key (game_id, kind),
  foreign key (forecast_id, game_id, kind) references forecasting.forecasts (forecast_id, game_id, kind)
);

create function forecasting.announce_selection() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  hint jsonb := jsonb_build_object('game_id', new.game_id, 'kind', new.kind, 'revision', new.revision);
  g record;
begin
  select season, week into g from league.games where game_id = new.game_id;
  perform shared.broadcast('game:' || new.game_id, 'forecast', hint);
  perform shared.broadcast(format('week:%s_%s', g.season, lpad(g.week::text, 2, '0')), 'forecast', hint);
  return null;
end $$;
create trigger announce after insert or update on forecasting.forecast_selections
  for each row execute function forecasting.announce_selection();

-- Make a computed forecast the game's current one of its kind. Refused when it has no full-game summary, when a
-- pregame forecast comes after kickoff, when a live forecast comes before kickoff, and when it is older than the
-- current one (an earlier game state, or an earlier query cutoff), so a late answer never replaces a newer one.
-- Returns the selection's new revision.
create function forecasting.publish(p_forecast_id uuid) returns bigint
language plpgsql set search_path = '' as $$
declare
  f forecasting.forecasts;
  current forecasting.forecasts;
  game_status league.game_status;
  next_revision bigint;
begin
  select * into f from forecasting.forecasts where forecast_id = p_forecast_id for update;
  if not found then
    raise exception 'no forecast %', p_forecast_id using errcode = 'no_data_found';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('forecast_selection:' || f.game_id || ':' || f.kind, 0));
  if f.status <> 'computed' then
    raise exception 'forecast % is %: only a computed forecast is published', f.forecast_id, f.status
      using errcode = 'check_violation';
  end if;
  if not exists (select from forecasting.forecast_summaries where forecast_id = f.forecast_id and horizon = 'full_game') then
    raise exception 'forecast % has no full-game summary', f.forecast_id using errcode = 'check_violation';
  end if;
  select status into game_status from league.games where game_id = f.game_id;
  if f.kind = 'pregame' and game_status not in ('scheduled', 'postponed') then
    raise exception 'game % is %: a pregame forecast is too late', f.game_id, game_status using errcode = 'check_violation';
  end if;
  if f.kind = 'live' and game_status not in ('in_progress', 'final') then
    raise exception 'game % is %: a live forecast is too early', f.game_id, game_status using errcode = 'check_violation';
  end if;
  select c.* into current
    from forecasting.forecast_selections s join forecasting.forecasts c using (forecast_id)
   where s.game_id = f.game_id and s.kind = f.kind;
  if current.forecast_id is not null and (
       (f.kind = 'live' and f.state_revision < current.state_revision) or
       (f.kind = 'pregame' and coalesce(f.forecast_time, f.computed_at) < coalesce(current.forecast_time, current.computed_at))) then
    raise exception 'forecast % is older than the current %', f.forecast_id, current.forecast_id
      using errcode = 'check_violation';
  end if;
  update forecasting.forecasts set status = 'published' where forecast_id = f.forecast_id;
  update forecasting.forecasts set status = 'superseded' where forecast_id = current.forecast_id;
  insert into forecasting.forecast_selections as s (game_id, kind, forecast_id, revision, selected_at)
  values (f.game_id, f.kind, f.forecast_id, 1, now())
  on conflict (game_id, kind) do update
    set forecast_id = excluded.forecast_id, revision = s.revision + 1, selected_at = excluded.selected_at
  returning revision into next_revision;
  return next_revision;
end $$;

-- An operator's retraction: the forecast leaves every page, and if it was current, its game has none of that kind
-- until the next publish.
create function forecasting.retract(p_forecast_id uuid, p_reason text) returns void
language plpgsql set search_path = '' as $$
begin
  update forecasting.forecasts set status = 'retracted', retraction_reason = p_reason where forecast_id = p_forecast_id;
  if not found then
    raise exception 'no forecast %', p_forecast_id using errcode = 'no_data_found';
  end if;
  update forecasting.forecast_selections
     set forecast_id = null, revision = revision + 1, selected_at = now()
   where forecast_id = p_forecast_id;
end $$;

-- ---- who writes ----

grant usage on schema forecasting to forecast_worker, insight_writer;
grant select on all tables in schema forecasting to forecast_worker, insight_writer;
grant insert on forecasting.forecasts, forecasting.forecast_entities, forecasting.distributions,
  forecasting.forecast_summaries, forecasting.line_readouts to forecast_worker;
grant update (status, published_at, superseded_at, retracted_at, retraction_reason) on forecasting.forecasts
  to forecast_worker;
grant insert, update on forecasting.forecast_selections to forecast_worker;
grant execute on function forecasting.publish(uuid), forecasting.retract(uuid, text) to forecast_worker;
