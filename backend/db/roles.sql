-- The roles the backend's database needs, run as the superuser before every migration run (migrate.sh). Creating
-- is idempotent; a password from the environment (`\getenv`, so none is on a command line) turns a role's login on,
-- and a rotated one takes on the next run. A worker whose password is not set stays NOLOGIN.
--
--   anon, authenticated     PostgREST's request roles (the app's key is anon's); they read only the api schema
--   authenticator           PostgREST's login, which switches to the request's role
--   service_role, dashboard_user, supabase_realtime_admin, supabase_admin
--                           the names Supabase Realtime's own migrations grant to; supabase_admin is its login
--   <aggregate> writers     one login per worker (docs/backend/domain-model.md §8), each granted only its aggregates
\getenv authenticator_password AUTHENTICATOR_PASSWORD
\getenv supabase_admin_password SUPABASE_ADMIN_PASSWORD

do $$
declare r text;
begin
  foreach r in array array['anon', 'authenticated', 'service_role', 'dashboard_user', 'supabase_realtime_admin',
                           'reference_worker', 'live_worker', 'odds_worker', 'forecast_worker', 'insight_writer',
                           'outcome_worker', 'context_worker', 'account_service', 'ticket_reader',
                           'tensorlens_engine', 'hypervolume_engine', 'report_writer'] loop
    if not exists (select from pg_roles where rolname = r) then
      execute format('create role %I nologin noinherit', r);
    end if;
  end loop;
  if not exists (select from pg_roles where rolname = 'authenticator') then
    create role authenticator login noinherit;
  end if;
  if not exists (select from pg_roles where rolname = 'supabase_admin') then
    create role supabase_admin login superuser createdb createrole replication bypassrls;
  end if;
end $$;

alter role service_role bypassrls;
grant anon, authenticated, service_role to authenticator;
\if :{?authenticator_password}
alter role authenticator password :'authenticator_password';
\endif
\if :{?supabase_admin_password}
alter role supabase_admin password :'supabase_admin_password';
\endif

-- Each worker's login, when its password is set.
\getenv pw REFERENCE_WORKER_PASSWORD
\if :{?pw}
alter role reference_worker login password :'pw';
\unset pw
\endif
\getenv pw LIVE_WORKER_PASSWORD
\if :{?pw}
alter role live_worker login password :'pw';
\unset pw
\endif
\getenv pw ODDS_WORKER_PASSWORD
\if :{?pw}
alter role odds_worker login password :'pw';
\unset pw
\endif
\getenv pw FORECAST_WORKER_PASSWORD
\if :{?pw}
alter role forecast_worker login password :'pw';
\unset pw
\endif
\getenv pw INSIGHT_WRITER_PASSWORD
\if :{?pw}
alter role insight_writer login password :'pw';
\unset pw
\endif
\getenv pw OUTCOME_WORKER_PASSWORD
\if :{?pw}
alter role outcome_worker login password :'pw';
\unset pw
\endif
\getenv pw CONTEXT_WORKER_PASSWORD
\if :{?pw}
alter role context_worker login password :'pw';
\unset pw
\endif
\getenv pw ACCOUNT_SERVICE_PASSWORD
\if :{?pw}
alter role account_service login password :'pw';
\unset pw
\endif
\getenv pw TICKET_READER_PASSWORD
\if :{?pw}
alter role ticket_reader login password :'pw';
\unset pw
\endif
\getenv pw REPORT_WRITER_PASSWORD
\if :{?pw}
alter role report_writer login password :'pw';
\unset pw
\endif
\getenv pw TENSORLENS_ENGINE_PASSWORD
\if :{?pw}
alter role tensorlens_engine login password :'pw';
\unset pw
\endif
\getenv pw HYPERVOLUME_ENGINE_PASSWORD
\if :{?pw}
alter role hypervolume_engine login password :'pw';
\unset pw
\endif

-- A request waits at most this long on anything; a worker's write a little longer, and never long on a lock.
alter role authenticator set statement_timeout = '8s';
do $$
declare r text;
begin
  foreach r in array array['reference_worker', 'live_worker', 'odds_worker', 'forecast_worker', 'insight_writer',
                           'outcome_worker', 'context_worker', 'account_service', 'ticket_reader',
                           'tensorlens_engine', 'hypervolume_engine', 'report_writer'] loop
    execute format('alter role %I set statement_timeout = %L', r, '60s');
    execute format('alter role %I set lock_timeout = %L', r, '5s');
  end loop;
end $$;

-- Realtime keeps its tenants in _realtime and runs its migrations in realtime; both are its own.
create schema if not exists _realtime authorization supabase_admin;
create schema if not exists realtime authorization supabase_admin;

-- Which environment this database serves: a research request names it, the report writer refuses another, and the
-- engine's inbox holds prod to its operator approvals. Required, written on every migration, and kept in a table only
-- the owner writes (shared.environment() reads it), since any session could override a setting.
\getenv environment QUANTLAY_ENVIRONMENT
\if :{?environment}
select :'environment' in ('lab', 'prod') as environment_ok \gset
\else
\set environment_ok false
\endif
\if :environment_ok
create schema if not exists meta;
create table if not exists meta.environment (
  only_row boolean primary key default true check (only_row),
  name text not null check (name in ('lab', 'prod'))
);
insert into meta.environment (name) values (:'environment') on conflict (only_row) do update set name = excluded.name;
\else
do $$ begin raise exception 'QUANTLAY_ENVIRONMENT is lab or prod'; end $$;
\endif
