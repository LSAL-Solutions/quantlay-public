-- Engines are swappable (owner 2026-10-13: "these engines need to be swappable"). Every forecasting engine hands its
-- completed forecasts to the one inbox (0011), as its own login, under the one contract (a completed per-game native
-- document); TensorLens (quantmodel src/__v2) and the hypervolume model (src/__v1) are its two today. Each completion
-- and forecast names the engine that made it, from the login that handed it over; prod's operator approvals name
-- theirs; and an active engine per kind decides which engine's forecasts the site shows. The others are kept, computed
-- and never selected, to compare and to swap to: forecasting.activate_engine (the owner's).

-- ---- the engines ----

create table forecasting.engines (
  engine text primary key check (engine ~ '^[a-z][a-z0-9_]{1,31}$'),
  login name not null unique,                         -- its one door: the inbox, as this login (roles.sql)
  release_pattern text not null check (release_pattern ~ '^\^'),   -- its release ids, as its approvals name them
  description text not null check (description ~ '\S')
);
insert into forecasting.engines (engine, login, release_pattern, description) values
  ('tensorlens', 'tensorlens_engine', '^tl-[a-f0-9]{64}$', 'TensorLens graph model (quantmodel src/__v2)'),
  ('hypervolume', 'hypervolume_engine', '^hv-[a-f0-9]{64}$', 'Hypervolume drive simulation (quantmodel src/__v1)');

do $$
begin
  if not exists (select from pg_roles where rolname = 'hypervolume_engine') then
    create role hypervolume_engine nologin noinherit;
  end if;
end $$;

-- The engine a caller hands over as: its own login, or the role it set (SET ROLE, as the tests and PostgREST do).
-- Null for any other caller.
create function forecasting.calling_engine() returns text
language sql stable set search_path = '' as $$
  select engine from forecasting.engines
   where login = case when current_setting('role') not in ('', 'none') then current_setting('role')::name
                      else session_user end
$$;
revoke all on function forecasting.calling_engine() from public;

-- ---- which engine made it ----

-- Existing rows are TensorLens's (the only engine until now); from here on each row names its engine explicitly.
alter table forecasting.engine_completions
  add column engine text not null default 'tensorlens' references forecasting.engines;
alter table forecasting.engine_completions alter column engine drop default;
alter table forecasting.forecasts add column engine text not null default 'tensorlens' references forecasting.engines;
alter table forecasting.forecasts alter column engine drop default;
create index forecasts_engine on forecasting.forecasts (game_id, kind, engine, status);

-- ---- prod's approvals name their engine ----

alter table forecasting.operator_approvals drop constraint operator_approvals_bundle_id_check;
alter table forecasting.operator_approvals add column engine text not null default 'tensorlens' references forecasting.engines;
alter table forecasting.operator_approvals alter column engine drop default;

create or replace function forecasting.approve_operator_release(p_authority jsonb) returns uuid
language plpgsql set search_path = '' as $$
declare
  games text[];
  modes text[];
  chosen forecasting.engines;
begin
  if shared.environment() is distinct from 'prod'
     or p_authority ->> 'environment' is distinct from 'prod' then
    raise exception 'operator approvals are prod''s, and this one must say so' using errcode = 'check_violation';
  end if;
  if coalesce(p_authority ->> 'approval_id', '') !~ '^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$'
     or coalesce(p_authority ->> 'policy', '') !~ '^[a-z0-9_]{1,128}$'
     or coalesce(p_authority ->> 'authorization_reference', '') !~ '\S'
     or jsonb_typeof(p_authority -> 'game_ids') is distinct from 'array'
     or jsonb_typeof(p_authority -> 'allowed_modes') is distinct from 'array' then
    raise exception 'an approval names its id, policy, authorization, games and modes' using errcode = 'check_violation';
  end if;
  -- An approval from before engines were named is TensorLens's.
  select * into chosen from forecasting.engines where engine = coalesce(p_authority ->> 'engine', 'tensorlens');
  if chosen.engine is null then
    raise exception 'no engine %', p_authority ->> 'engine' using errcode = 'check_violation';
  end if;
  if coalesce(p_authority ->> 'bundle_id', '') !~ chosen.release_pattern then
    raise exception 'bundle % is not a % release', p_authority ->> 'bundle_id', chosen.engine
      using errcode = 'check_violation';
  end if;
  select array_agg(g order by g) into games from jsonb_array_elements_text(p_authority -> 'game_ids') g;
  select array_agg(m) into modes from jsonb_array_elements_text(p_authority -> 'allowed_modes') m;
  if exists (select from unnest(games) g where g !~ '^\d{4}_\d{2}_[A-Z]{2,3}_[A-Z]{2,3}$') then
    raise exception 'an approval names games by id' using errcode = 'check_violation';
  end if;
  insert into forecasting.operator_approvals (approval_id, engine, bundle_id, worker, game_ids, modes, authority)
  values ((p_authority ->> 'approval_id')::uuid, chosen.engine, p_authority ->> 'bundle_id', p_authority ->> 'worker',
          games, modes, p_authority);
  return (p_authority ->> 'approval_id')::uuid;
end $$;

-- ---- the inbox knows who hands over ----

-- As 0011, and: the completion names the engine whose login handed it over. A receipt may name its engine; it must
-- be the caller's own. A caller that is no engine's login (the owner replaying a completion) names the engine in the
-- receipt (TensorLens when it doesn't, as before engines were named).
create or replace function forecasting.receive_engine_completion(native text, receipt jsonb, source jsonb default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  document jsonb;
  digest text := encode(sha256(convert_to(native, 'UTF8')), 'hex');
  mode text;
  received uuid;
  earlier forecasting.engine_completions;
  caller text := forecasting.calling_engine();
  claimed text := receipt ->> 'engine';
  made_by text;
begin
  if caller is not null and claimed is not null and claimed <> caller then
    raise exception 'an engine hands over only its own forecasts' using errcode = 'insufficient_privilege';
  end if;
  select engine into made_by from forecasting.engines where engine = coalesce(caller, claimed, 'tensorlens');
  if made_by is null then
    raise exception 'no engine %', claimed using errcode = 'check_violation';
  end if;
  if octet_length(native) > 64 * 1024 * 1024 then
    raise exception 'a completion is at most 64 MiB' using errcode = 'check_violation';
  end if;
  document := native::jsonb;
  if coalesce(document ->> 'prediction_id', '') !~ '^[a-f0-9]{64}$'
     or coalesce(document ->> 'game_id', '') !~ '^\d{4}_\d{2}_[A-Z]{2,3}_[A-Z]{2,3}$'
     or jsonb_typeof(document #> '{distribution,rows}') is distinct from 'array' then
    raise exception 'not a completed per-game forecast' using errcode = 'check_violation';
  end if;
  mode := case when document ->> 'execution_mode' = 'live' then 'live' else 'pregame' end;
  select * into earlier from forecasting.engine_completions where prediction_digest = document ->> 'prediction_id';
  if earlier.completion_id is not null then
    return jsonb_build_object('status', case when earlier.refusal is null then 'duplicate' else 'refused' end,
                              'completion_id', earlier.completion_id, 'native_sha256', digest,
                              'reason', case when earlier.refusal is not null then 'refused_by_backend' end);
  end if;
  if shared.environment() = 'prod'
     and document #> '{capabilities,production_qualified}' is distinct from 'true'::jsonb
     and not exists (select from forecasting.operator_approvals a
                      where a.revoked_at is null and a.engine = made_by and a.bundle_id = receipt ->> 'bundle_id'
                        and a.worker = receipt ->> 'worker' and document ->> 'game_id' = any(a.game_ids)
                        and mode = any(a.modes)) then
    insert into forecasting.engine_completions (game_id, prediction_digest, execution_mode, native_sha256, receipt,
                                               source, processed_at, refusal, engine)
    values (document ->> 'game_id', document ->> 'prediction_id', mode, digest, receipt, source, now(),
            'an unqualified release without an operator approval for this game', made_by)
    on conflict (prediction_digest) do nothing
    returning completion_id into received;
    return jsonb_build_object('status', 'refused', 'completion_id', received, 'native_sha256', digest,
                              'reason', 'operator_approval_required');
  end if;
  insert into forecasting.engine_completions (game_id, prediction_digest, execution_mode, native, native_sha256,
                                             receipt, source, engine)
  values (document ->> 'game_id', document ->> 'prediction_id', mode, native, digest, receipt, source, made_by)
  on conflict (prediction_digest) do nothing
  returning completion_id into received;
  if received is null then  -- the same digest, at the same moment
    select completion_id into received from forecasting.engine_completions
     where prediction_digest = document ->> 'prediction_id';
    return jsonb_build_object('status', 'duplicate', 'completion_id', received, 'native_sha256', digest);
  end if;
  perform pg_notify('engine_completions', jsonb_build_object('game_id', document ->> 'game_id')::text);
  return jsonb_build_object('status', 'received', 'completion_id', received, 'native_sha256', digest);
end $$;

-- ---- the active engine: whose forecasts the site shows ----

create table forecasting.active_engines (
  kind forecasting.forecast_kind primary key,
  engine text not null references forecasting.engines,
  activated_at timestamptz not null default now(),
  activated_by name not null default session_user
);
-- TensorLens, as before engines were named; the owner swaps with forecasting.activate_engine.
insert into forecasting.active_engines (kind, engine) values ('pregame', 'tensorlens'), ('live', 'tensorlens');

-- As 0004, and: only the active engine's forecast becomes current. A forecast is older than the current one only
-- against the same engine's (a swap selects the new engine's newest, however its cutoff compares).
create or replace function forecasting.publish(p_forecast_id uuid) returns bigint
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
  if not exists (select from forecasting.active_engines a where a.kind = f.kind and a.engine = f.engine) then
    raise exception 'forecast % is %''s, which is not the active % engine', f.forecast_id, f.engine, f.kind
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
  if current.forecast_id is not null and current.engine = f.engine and (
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

-- The owner's swap: p_engine becomes the active engine for p_kind (both kinds when null), and each game still open to
-- that kind (pregame: not kicked off; live: in progress) is given that engine's newest forecast not yet published.
-- A game that engine has none for keeps what it shows until the engine's next forecast, so no page goes blank.
-- Returns how many games' current forecasts changed.
create function forecasting.activate_engine(p_engine text, p_kind forecasting.forecast_kind default null)
returns integer language plpgsql set search_path = '' as $$
declare
  k forecasting.forecast_kind;
  newest uuid;
  game text;
  changed integer := 0;
begin
  if not exists (select from forecasting.engines where engine = p_engine) then
    raise exception 'no engine %', p_engine using errcode = 'no_data_found';
  end if;
  foreach k in array case when p_kind is null then enum_range(null::forecasting.forecast_kind) else array[p_kind] end loop
    update forecasting.active_engines set engine = p_engine, activated_at = now(), activated_by = session_user
     where kind = k;
    for game in select game_id from league.games
                 where (k = 'pregame' and status in ('scheduled', 'postponed')) or (k = 'live' and status = 'in_progress')
                 order by game_id loop
      select forecast_id into newest from forecasting.forecasts
       where game_id = game and kind = k and engine = p_engine and status = 'computed'
         and exists (select from forecasting.forecast_summaries s where s.forecast_id = forecasts.forecast_id
                      and s.horizon = 'full_game')
       order by state_revision desc nulls last, coalesce(forecast_time, computed_at) desc
       limit 1;
      if newest is not null then
        perform forecasting.publish(newest);
        changed := changed + 1;
      end if;
    end loop;
  end loop;
  return changed;
end $$;
revoke all on function forecasting.activate_engine(text, forecasting.forecast_kind) from public;

-- ---- who reads and writes it ----

grant usage on schema forecasting to hypervolume_engine;
grant execute on function forecasting.receive_engine_completion(text, jsonb, jsonb),
  forecasting.verify_operator_release(jsonb, text) to hypervolume_engine;
grant select on forecasting.engines, forecasting.active_engines to forecast_worker;

-- ---- what the app sees ----

create or replace view forecasting.visible_forecasts as
  select f.forecast_id, f.game_id, f.kind, f.state_revision, f.status, f.published_at, f.superseded_at,
         f.forecast_time, f.model_revision, f.bundle_id, f.calibrated, f.production_qualified,
         s.forecast_id is not null as current,
         f.prediction_digest, f.computed_at, f.engine_revision, f.engine
    from forecasting.forecasts f
    left join forecasting.forecast_selections s on s.forecast_id = f.forecast_id
   where f.status in ('published', 'superseded');

create or replace view api.forecasts as
  select * from forecasting.visible_forecasts;
comment on view api.forecasts is
  'Published forecasts; current marks each game''s pregame and live one; prediction_digest is the engine''s id; engine '
  'is the engine that made it.';

create view api.active_engines as
  select a.kind, a.engine, e.description, a.activated_at from forecasting.active_engines a join forecasting.engines e using (engine);
comment on view api.active_engines is 'Which engine''s forecasts the site shows, per kind.';
grant select on api.active_engines to anon, authenticated;
