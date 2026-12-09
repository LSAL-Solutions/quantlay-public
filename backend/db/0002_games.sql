-- Games and their timelines (docs/backend/domain-model.md §3 Game, GameState; §5.1).
--
-- A game's status moves only along its state machine; the guard refuses anything else, so no writer sets a status
-- the machine doesn't allow. A game state is written once per observed play, and its revision only rises.

-- Sum of a period-score array, for the reconciliation column.
create function shared.total(points smallint[]) returns integer
language sql immutable parallel safe set search_path = '' as $$
  select coalesce(sum(p), 0)::integer from unnest(points) p
$$;
grant execute on function shared.total(smallint[]) to public;   -- pure; the generated column runs it as the writer

create type league.game_status as enum ('scheduled', 'in_progress', 'final', 'postponed', 'cancelled');

create table league.games (
  game_id text primary key check (game_id ~ '^\d{4}_\d{2}_[A-Z]{2,3}_[A-Z]{2,3}$'),   -- 2026_05_BAL_ATL
  season smallint generated always as (split_part(game_id, '_', 1)::smallint) stored,
  week smallint generated always as (split_part(game_id, '_', 2)::smallint) stored,
  away_team_id text generated always as (split_part(game_id, '_', 3)) stored references league.teams,
  home_team_id text generated always as (split_part(game_id, '_', 4)) stored references league.teams,
  venue_id text not null references league.venues,
  kickoff_at timestamptz not null,
  status league.game_status not null default 'scheduled',
  -- Score: running while in progress, final once final. Period points, overtime last.
  away_score smallint check (away_score >= 0),
  home_score smallint check (home_score >= 0),
  away_periods smallint[] not null default '{}' check (0 <= all (away_periods)),
  home_periods smallint[] not null default '{}' check (0 <= all (home_periods)),
  periods_reconciled boolean generated always as
    (shared.total(away_periods) = away_score and shared.total(home_periods) = home_score) stored,
  kicked_off_at timestamptz,
  finaled_at timestamptz,
  postponed_at timestamptz,
  cancelled_at timestamptz,
  updated_at timestamptz not null default now(),
  foreign key (season, week) references league.weeks,
  check (away_team_id <> home_team_id),
  check ((away_score is null) = (home_score is null)),
  check (cardinality(away_periods) = cardinality(home_periods)),
  check (status not in ('in_progress', 'final') or (home_score is not null and kicked_off_at is not null)),
  check (status <> 'scheduled' or home_score is null),
  check (status <> 'final' or finaled_at is not null),
  check (status <> 'postponed' or postponed_at is not null),
  check (status <> 'cancelled' or cancelled_at is not null)
);
create index games_week on league.games (season, week, kickoff_at);
create index games_status on league.games (status, kickoff_at);
create index games_away on league.games (away_team_id, season, week);
create index games_home on league.games (home_team_id, season, week);

-- A source's id for a game: an ESPN event id, an Odds API event id.
create table league.game_aliases (
  source text not null check (source ~ '^[a-z][a-z0-9_]*$'),
  external_id text not null check (external_id ~ '\S'),
  game_id text not null references league.games,
  primary key (source, external_id)
);
create index game_aliases_game on league.game_aliases (game_id);

-- §5.1: SCHEDULED → IN_PROGRESS → FINAL; SCHEDULED → POSTPONED → SCHEDULED (a new kickoff);
-- SCHEDULED | POSTPONED → CANCELLED. FINAL and CANCELLED are terminal. Entering a state stamps its time.
create function league.guard_game() returns trigger
language plpgsql set search_path = '' as $$
declare
  week_starts timestamptz;
  week_ends timestamptz;
begin
  if tg_op = 'UPDATE' then
    if old.status in ('final', 'cancelled') then
      raise exception 'game % is %: it no longer changes', old.game_id, old.status using errcode = 'check_violation';
    end if;
    if new.status is distinct from old.status and not (old.status, new.status) in (
         ('scheduled'::league.game_status, 'in_progress'::league.game_status), ('in_progress', 'final'),
         ('scheduled', 'postponed'), ('postponed', 'scheduled'), ('scheduled', 'cancelled'), ('postponed', 'cancelled')) then
      raise exception 'game % cannot go from % to %', old.game_id, old.status, new.status using errcode = 'check_violation';
    end if;
    if old.status = 'postponed' and new.status = 'scheduled' and new.kickoff_at = old.kickoff_at then
      raise exception 'game % is rescheduled with a new kickoff', old.game_id using errcode = 'check_violation';
    end if;
    new.updated_at := now();
  elsif new.status <> 'scheduled' then
    raise exception 'a game starts scheduled' using errcode = 'check_violation';
  end if;
  case new.status
    when 'in_progress' then new.kicked_off_at := coalesce(new.kicked_off_at, now());
    when 'final' then new.finaled_at := coalesce(new.finaled_at, now());
    when 'postponed' then new.postponed_at := coalesce(new.postponed_at, now());
    when 'cancelled' then new.cancelled_at := coalesce(new.cancelled_at, now());
    else null;
  end case;
  -- A kickoff lies inside its week, unless the game was moved out of it. (A BEFORE trigger sees no generated
  -- column yet, so the week comes from the id.)
  if new.postponed_at is null then
    select starts_at, ends_at into week_starts, week_ends from league.weeks
     where (season, week) = (split_part(new.game_id, '_', 1)::smallint, split_part(new.game_id, '_', 2)::smallint);
    if not (new.kickoff_at >= week_starts and new.kickoff_at < week_ends) then
      raise exception 'game % kicks off outside its week', new.game_id using errcode = 'check_violation';
    end if;
  end if;
  return new;
end $$;
create trigger guard before insert or update on league.games for each row execute function league.guard_game();

-- Its week's slate and the game itself hear about every change.
create function league.announce_game() returns trigger
language plpgsql security definer set search_path = '' as $$
declare hint jsonb := jsonb_build_object('game_id', new.game_id, 'status', new.status,
                                         'away_score', new.away_score, 'home_score', new.home_score);
begin
  perform shared.broadcast(format('week:%s_%s', new.season, lpad(new.week::text, 2, '0')), 'game', hint);
  perform shared.broadcast('game:' || new.game_id, 'game', hint);
  return null;
end $$;
create trigger announce after insert or update on league.games for each row execute function league.announce_game();

-- ---- the game's timeline ----

-- Halftime and the breaks are phases of a state, not game statuses.
create type league.game_phase as enum ('in_play', 'end_of_period', 'halftime', 'final');

create table league.game_states (
  game_id text not null references league.games on delete cascade,
  revision integer not null check (revision >= 0),        -- the live worker's: plays seen, bumped when that stalls
  observed_at timestamptz not null,
  phase league.game_phase not null,
  period smallint not null check (period >= 1),            -- 5 and up is overtime
  seconds_remaining smallint not null check (seconds_remaining between 0 and 900),
  away_score smallint not null check (away_score >= 0),
  home_score smallint not null check (home_score >= 0),
  possession text check (possession in ('away', 'home')),
  down smallint check (down between 1 and 4),
  to_go smallint check (to_go between 0 and 99),
  yardline_100 smallint check (yardline_100 between 0 and 100),   -- yards to the end zone
  last_play text,
  primary key (game_id, revision),
  check ((down is null) = (to_go is null)),
  check (down is null or possession is not null)
);

-- A state belongs to a game that has kicked off, and comes after the last one. The game's row lock serializes a
-- game's states.
create function league.guard_game_state() returns trigger
language plpgsql set search_path = '' as $$
declare
  game_status league.game_status;
  last_revision integer;
begin
  select status into game_status from league.games where game_id = new.game_id for no key update;
  if game_status not in ('in_progress', 'final') then
    raise exception 'game % has no states while %', new.game_id, game_status using errcode = 'check_violation';
  end if;
  select max(revision) into last_revision from league.game_states where game_id = new.game_id;
  if new.revision <= last_revision then
    raise exception 'game % is at revision %; % is not after it', new.game_id, last_revision, new.revision
      using errcode = 'check_violation';
  end if;
  return new;
end $$;
create trigger guard before insert on league.game_states for each row execute function league.guard_game_state();
create trigger written_once before update on league.game_states for each row execute function shared.refuse_update();

create function league.announce_game_state() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform shared.broadcast('game:' || new.game_id, 'state', jsonb_build_object('game_id', new.game_id, 'revision', new.revision));
  return null;
end $$;
create trigger announce after insert on league.game_states for each row execute function league.announce_game_state();

-- The current state is the highest revision: no pointer to keep consistent.
create view league.game_states_current as
  select distinct on (game_id) * from league.game_states order by game_id, revision desc;

-- ---- who writes ----

grant insert, update on league.games to reference_worker, live_worker;   -- schedule; kickoff, score, final
grant insert on league.game_states to live_worker;
grant insert on league.game_aliases to reference_worker, live_worker, odds_worker;
