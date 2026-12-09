-- Accounts, Season Passes and free questions (docs/backend/domain-model.md §3 Account / SeasonPass; §5.6; §9.1).
--
-- Accounts exist only for subscriptions (owner rule): an account is its Auth0 subject and when it first signed in,
-- nothing else. Picks stay on the device. Free questions are counted here for signed-in accounts only; anonymous
-- visitors are counted in the account service's memory, so no visitor id is ever stored. PostgREST verifies the
-- Auth0 token; row-level security shows a caller only their own rows, keyed by the token's sub. The account
-- service (Auth0 sign-in, the Stripe webhook) is the only writer.

create schema accounts;
revoke all on schema accounts from public;

-- The caller's Auth0 subject, from the token PostgREST verified; null for an anonymous request.
create function accounts.caller_subject() returns text
language sql stable set search_path = '' as $$
  select nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub'
$$;

create table accounts.accounts (
  account_id uuid primary key check (uuid_extract_version(account_id) = 7),
  auth_subject text not null unique check (auth_subject ~ '^[A-Za-z0-9_-]+\|\S+$'),   -- auth0|…, google-oauth2|…
  created_at timestamptz not null default now()
);

create type accounts.pass_status as enum ('pending', 'active', 'expired');

create table accounts.season_passes (
  pass_id uuid primary key check (uuid_extract_version(pass_id) = 7),
  account_id uuid not null references accounts.accounts on delete cascade,
  season smallint not null check (season between 1999 and 2100),
  status accounts.pass_status not null default 'pending',
  valid_until timestamptz not null,
  checkout_ref text not null unique check (checkout_ref ~ '\S'),   -- the Stripe Checkout session
  payment_ref text unique check (payment_ref ~ '\S'),              -- its payment, once confirmed
  created_at timestamptz not null default now(),
  activated_at timestamptz,
  expired_at timestamptz,
  unique (account_id, season),
  check (status = 'pending' or (payment_ref is not null and activated_at is not null)),
  check (status <> 'expired' or expired_at is not null)
);

-- §5.6: PENDING (checkout started; a new checkout replaces its reference) → ACTIVE (payment confirmed) → EXPIRED
-- (past valid_until). Entering a state stamps its time.
create function accounts.guard_season_pass() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    if new.status <> 'pending' then
      raise exception 'a season pass starts pending' using errcode = 'check_violation';
    end if;
    return new;
  end if;
  if (new.pass_id, new.account_id, new.season) is distinct from (old.pass_id, old.account_id, old.season) then
    raise exception 'a season pass''s holder and season do not change' using errcode = 'check_violation';
  end if;
  if new.status is distinct from old.status and not (old.status, new.status) in (
       ('pending'::accounts.pass_status, 'active'::accounts.pass_status), ('active', 'expired')) then
    raise exception 'season pass % cannot go from % to %', old.pass_id, old.status, new.status
      using errcode = 'check_violation';
  end if;
  if old.status <> 'pending' and new.checkout_ref is distinct from old.checkout_ref then
    raise exception 'season pass % is paid: its checkout does not change', old.pass_id using errcode = 'check_violation';
  end if;
  case new.status
    when 'active' then new.activated_at := coalesce(new.activated_at, now());
    when 'expired' then new.expired_at := coalesce(new.expired_at, now());
    else null;
  end case;
  return new;
end $$;
create trigger guard before insert or update on accounts.season_passes
  for each row execute function accounts.guard_season_pass();

-- A signed-in account's free questions in one window (a day or a week, as the offer says).
create table accounts.question_allowances (
  account_id uuid not null references accounts.accounts on delete cascade,
  window_start timestamptz not null,
  window_kind text not null check (window_kind in ('day', 'week')),
  allowed smallint not null check (allowed >= 0),
  used smallint not null default 0 check (used >= 0),
  primary key (account_id, window_start),
  check (used <= allowed)
);

-- Spend one free question; returns how many are left, or null when none were.
create function accounts.spend_question(p_account_id uuid, p_window_start timestamptz, p_window_kind text,
                                        p_allowed smallint) returns smallint
language plpgsql set search_path = '' as $$
declare left_over smallint;
begin
  insert into accounts.question_allowances as a (account_id, window_start, window_kind, allowed, used)
  values (p_account_id, p_window_start, p_window_kind, p_allowed, 0)
  on conflict (account_id, window_start) do nothing;
  update accounts.question_allowances
     set used = used + 1
   where account_id = p_account_id and window_start = p_window_start and used < allowed
  returning allowed - used into left_over;
  return left_over;
end $$;

-- ---- who sees what ----

alter table accounts.accounts enable row level security;
alter table accounts.season_passes enable row level security;
alter table accounts.question_allowances enable row level security;

-- PostgREST runs an Auth0 token without a role claim as anon, so both request roles get the caller's rows.
create policy own on accounts.accounts for select to anon, authenticated
  using (auth_subject = accounts.caller_subject());
create policy own on accounts.season_passes for select to anon, authenticated
  using (account_id in (select account_id from accounts.accounts where auth_subject = accounts.caller_subject()));
create policy own on accounts.question_allowances for select to anon, authenticated
  using (account_id in (select account_id from accounts.accounts where auth_subject = accounts.caller_subject()));
create policy service on accounts.accounts for all to account_service using (true) with check (true);
create policy service on accounts.season_passes for all to account_service using (true) with check (true);
create policy service on accounts.question_allowances for all to account_service using (true) with check (true);

grant usage on schema accounts to anon, authenticated, account_service;
grant select on accounts.accounts, accounts.season_passes, accounts.question_allowances to anon, authenticated;
grant execute on function accounts.caller_subject() to anon, authenticated, account_service;
grant select, insert, delete on accounts.accounts to account_service;   -- delete: the holder asks to leave
grant select, insert, update on accounts.season_passes, accounts.question_allowances to account_service;
grant execute on function accounts.spend_question(uuid, timestamptz, text, smallint) to account_service;
