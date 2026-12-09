-- The engine's completions inbox, and the events workers act on (backend/README.md: workers).
--
-- The forecast worker is the one publisher of forecasts (domain model §8). The engine (TensorLens) hands each
-- completed native forecast to this inbox through one function, as its own login, which can do nothing else; the
-- worker turns it into a forecast (quantlay.forecasts) and publishes it. A completion's exact bytes are kept only
-- until then: its digest stays, its bytes go.
--
-- Nothing runs on a timer. Workers wake on these notices (pg_notify), sent as their transactions commit:
--   engine_completions  a completion arrived                     → the forecast worker
--   games               a game's status changed (kickoff, final) → the odds, outcome and forecast workers
--   readout_lines       a line to read out appeared (0010)       → the forecast worker

-- The engine's login (its password from the environment, roles.sql).
do $$
begin
  if not exists (select from pg_roles where rolname = 'tensorlens_engine') then
    create role tensorlens_engine nologin noinherit;
  end if;
end $$;

create table forecasting.engine_completions (
  completion_id uuid primary key default shared.uuid_v7(),
  game_id text not null references league.games,
  prediction_digest text not null unique check (prediction_digest ~ '^[a-f0-9]{64}$'),
  execution_mode text not null check (execution_mode in ('pregame', 'live')),
  native text,                                   -- the exact document, until a forecast is made of it
  native_sha256 text not null check (native_sha256 ~ '^[a-f0-9]{64}$'),
  receipt jsonb not null check (jsonb_typeof(receipt) = 'object'),
  source jsonb check (source is null or jsonb_typeof(source) = 'object'),   -- live: the observed state it read
  received_at timestamptz not null default now(),
  processed_at timestamptz,
  attempts integer not null default 0 check (attempts >= 0),   -- tries the forecast worker made of it
  forecast_id uuid references forecasting.forecasts,
  refusal text,
  check (processed_at is not null or native is not null),      -- a pending completion has its bytes
  check (forecast_id is null or native is null),               -- a forecast made of it keeps only its digest
  check (processed_at is null or (forecast_id is null) <> (refusal is null))
);
create index engine_completions_pending on forecasting.engine_completions (received_at) where processed_at is null;

-- ---- which environment this is ----

-- The database's environment (roles.sql writes it from QUANTLAY_ENVIRONMENT on every migration; only the owner can
-- change it, unlike a setting any session could override).
create function shared.environment() returns text
language sql stable security definer set search_path = '' as $$ select name from meta.environment $$;
grant execute on function shared.environment() to public;

-- ---- prod's operator approvals ----

-- A release that isn't production-qualified forecasts for prod only the games an operator approved, by the exact
-- authority document its bundle pins (the engine's operator-activation.json; any policy it names). The engine checks
-- its approval before it serves, and the inbox refuses an unqualified prod completion that none covers. Approving and
-- revoking are the owner's (no grant): an approval says who authorized it, and a revocation why.
create table forecasting.operator_approvals (
  approval_id uuid primary key,
  bundle_id text not null check (bundle_id ~ '^tl-[a-f0-9]{64}$'),
  worker text not null check (worker ~ '^[A-Za-z0-9_-]{1,128}$'),
  game_ids text[] not null check (cardinality(game_ids) between 1 and 512),
  modes text[] not null check (cardinality(modes) >= 1 and modes <@ array['pregame', 'live']),
  authority jsonb not null check (jsonb_typeof(authority) = 'object'),
  approved_at timestamptz not null default now(),
  revoked_at timestamptz,
  revocation_reason text,
  check ((revoked_at is null) = (revocation_reason is null))
);

create function forecasting.approve_operator_release(p_authority jsonb) returns uuid
language plpgsql set search_path = '' as $$
declare
  games text[];
  modes text[];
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
  select array_agg(g order by g) into games from jsonb_array_elements_text(p_authority -> 'game_ids') g;
  select array_agg(m) into modes from jsonb_array_elements_text(p_authority -> 'allowed_modes') m;
  if exists (select from unnest(games) g where g !~ '^\d{4}_\d{2}_[A-Z]{2,3}_[A-Z]{2,3}$') then
    raise exception 'an approval names games by id' using errcode = 'check_violation';
  end if;
  insert into forecasting.operator_approvals (approval_id, bundle_id, worker, game_ids, modes, authority)
  values ((p_authority ->> 'approval_id')::uuid, p_authority ->> 'bundle_id', p_authority ->> 'worker', games, modes,
          p_authority);
  return (p_authority ->> 'approval_id')::uuid;
end $$;

create function forecasting.revoke_operator_release(p_approval_id uuid, p_reason text) returns void
language plpgsql set search_path = '' as $$
begin
  update forecasting.operator_approvals set revoked_at = now(), revocation_reason = p_reason
   where approval_id = p_approval_id and revoked_at is null;
  if not found then
    raise exception 'no standing approval %', p_approval_id using errcode = 'no_data_found';
  end if;
end $$;

-- The engine's check before it serves: this exact document is approved and stands, for this mode. Returns it.
create function forecasting.verify_operator_release(p_authority jsonb, p_mode text default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  approval forecasting.operator_approvals;
begin
  if coalesce(p_authority ->> 'approval_id', '') !~ '^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$' then
    raise exception 'not an operator authority' using errcode = 'check_violation';
  end if;
  select * into approval from forecasting.operator_approvals where approval_id = (p_authority ->> 'approval_id')::uuid;
  if approval.approval_id is null or approval.authority is distinct from p_authority or approval.revoked_at is not null
     or shared.environment() is distinct from 'prod'
     or (p_mode is not null and not p_mode = any(approval.modes)) then
    raise exception 'this exact operator activation is not approved here' using errcode = 'insufficient_privilege';
  end if;
  return approval.authority;
end $$;

-- ---- the engine's one door ----

-- A completed native forecast for one game, its completion receipt (the release, the worker, the query cutoff) and
-- (live) its observed source. A digest received before is a duplicate, never a second forecast; one refused before is
-- refused again. In prod an unqualified release's completion is refused unless an operator approval covers its game.
-- A refusal is an answer, not an error, so the engine records it and moves on.
create function forecasting.receive_engine_completion(native text, receipt jsonb, source jsonb default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  document jsonb;
  digest text := encode(sha256(convert_to(native, 'UTF8')), 'hex');
  mode text;
  received uuid;
  earlier forecasting.engine_completions;
begin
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
                      where a.revoked_at is null and a.bundle_id = receipt ->> 'bundle_id'
                        and a.worker = receipt ->> 'worker' and document ->> 'game_id' = any(a.game_ids)
                        and mode = any(a.modes)) then
    insert into forecasting.engine_completions (game_id, prediction_digest, execution_mode, native_sha256, receipt,
                                               source, processed_at, refusal)
    values (document ->> 'game_id', document ->> 'prediction_id', mode, digest, receipt, source, now(),
            'an unqualified release without an operator approval for this game')
    on conflict (prediction_digest) do nothing
    returning completion_id into received;
    return jsonb_build_object('status', 'refused', 'completion_id', received, 'native_sha256', digest,
                              'reason', 'operator_approval_required');
  end if;
  insert into forecasting.engine_completions (game_id, prediction_digest, execution_mode, native, native_sha256,
                                             receipt, source)
  values (document ->> 'game_id', document ->> 'prediction_id', mode, native, digest, receipt, source)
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

-- An operator's second try of a completion set aside with its bytes (the forecast worker gave up on it).
create function forecasting.retry_completion(p_completion_id uuid) returns void
language plpgsql set search_path = '' as $$
begin
  update forecasting.engine_completions set processed_at = null, refusal = null, attempts = 0
   where completion_id = p_completion_id and native is not null and forecast_id is null;
  if not found then
    raise exception 'completion % has no bytes to try again', p_completion_id using errcode = 'no_data_found';
  end if;
  perform pg_notify('engine_completions', '{}');
end $$;

revoke all on function forecasting.receive_engine_completion(text, jsonb, jsonb),
  forecasting.verify_operator_release(jsonb, text), forecasting.approve_operator_release(jsonb),
  forecasting.revoke_operator_release(uuid, text), forecasting.retry_completion(uuid) from public;
grant usage on schema forecasting to tensorlens_engine;
grant execute on function forecasting.receive_engine_completion(text, jsonb, jsonb),
  forecasting.verify_operator_release(jsonb, text) to tensorlens_engine;
grant select, update on forecasting.engine_completions to forecast_worker;

-- ---- a game's status is an event ----

create function league.notify_game_status() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform pg_notify('games', jsonb_build_object('game_id', new.game_id, 'status', new.status,
                                                'previous', old.status)::text);
  return null;
end $$;
create trigger notify_status after update of status on league.games
  for each row when (old.status is distinct from new.status) execute function league.notify_game_status();

-- ---- what the forecast worker adds ----

-- A player the engine's graph names that no roster has carried yet: its GSIS id and name, from the node.
grant insert on league.players to forecast_worker;

-- ---- what the live tab shows of a state ----

-- The rest of a state as the live worker reads it from ESPN (quantlay.live), so the live tab keeps everything it
-- shows: what moved since the last state, a pending kickoff, timeouts, who receives the second half, the drive, and
-- the digest of the exact state document the engine was given.
alter table league.game_states
  add column event text check (event in ('play', 'timeout', 'two_minute', 'possession', 'score', 'quarter', 'halftime',
                                         'final')),
  add column pending text check (pending in ('kickoff', 'safety_kick')),
  add column away_timeouts smallint check (away_timeouts between 0 and 3),
  add column home_timeouts smallint check (home_timeouts between 0 and 3),
  add column second_half_receiver text check (second_half_receiver in ('away', 'home')),
  add column drive_number smallint check (drive_number >= 1),
  add column drive_plays smallint check (drive_plays >= 0),
  add column drive_yards smallint,
  add column state_sha256 text check (state_sha256 ~ '^[a-f0-9]{64}$');

create or replace view league.game_states_current as
  select distinct on (game_id) * from league.game_states order by game_id, revision desc;

create or replace view api.game_states as
  select game_id, revision, observed_at, phase, period, seconds_remaining, away_score, home_score,
         possession, down, to_go, yardline_100, last_play, event, pending, away_timeouts, home_timeouts,
         second_half_receiver, drive_number, drive_plays, drive_yards
    from league.game_states;

create or replace view api.game_states_current as
  select game_id, revision, observed_at, phase, period, seconds_remaining, away_score, home_score,
         possession, down, to_go, yardline_100, last_play, event, pending, away_timeouts, home_timeouts,
         second_half_receiver, drive_number, drive_plays, drive_yards
    from league.game_states_current;
