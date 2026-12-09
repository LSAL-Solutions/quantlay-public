-- Outcomes and settlement (docs/backend/domain-model.md §3 Outcome, §5.4).
--
-- One observed value per game × subject × target × horizon: provisional from ESPN's box score at the final,
-- official from nflverse play-by-play within days. A player who did not play has none, and the outcome worker
-- voids their markets. A line's settlement (yes, no, push, void) is a view over market, quote line and outcome,
-- never stored twice.

create type league.outcome_status as enum ('provisional', 'official');

create table league.outcomes (
  game_id text not null references league.games,
  subject_kind league.subject_kind not null,
  player_id text references league.players,
  team_id text references league.teams,
  subject_key text generated always as (coalesce(player_id, team_id, 'game')) stored,
  target text not null,
  task league.target_task not null,
  horizon league.horizon not null,
  value double precision not null,
  status league.outcome_status not null,
  revision smallint not null default 1 check (revision >= 1),   -- an official correction is the next revision
  source text not null check (source ~ '^[a-z][a-z0-9_]*$'),     -- espn_box_score, nflverse_pbp
  observed_at timestamptz not null,
  primary key (game_id, subject_key, target, horizon),
  foreign key (target, task) references league.targets (target, task),
  foreign key (target, subject_kind, horizon) references league.target_scopes,
  check (case subject_kind when 'player' then player_id is not null and team_id is null
                           when 'team' then team_id is not null and player_id is null
                           else player_id is null and team_id is null end),
  check (task <> 'classification' or value in (0, 1))
);
-- A player's history: game ids sort by season and week.
create index outcomes_player on league.outcomes (player_id, target, horizon, game_id desc) where player_id is not null;

-- §5.4: PROVISIONAL → OFFICIAL, never back. An official value changes only as the next revision, with its source.
create function league.guard_outcome() returns trigger
language plpgsql set search_path = '' as $$
begin
  if (new.game_id, new.subject_kind, new.player_id, new.team_id, new.target, new.horizon)
     is distinct from (old.game_id, old.subject_kind, old.player_id, old.team_id, old.target, old.horizon) then
    raise exception 'an outcome''s subject does not change' using errcode = 'check_violation';
  end if;
  if old.status = 'official' and new.status <> 'official' then
    raise exception 'an official outcome stays official' using errcode = 'check_violation';
  end if;
  if old.status = 'official' and new.revision <> old.revision + 1 then
    raise exception 'an official outcome changes only as revision %', old.revision + 1 using errcode = 'check_violation';
  end if;
  return new;
end $$;
create trigger guard before update on league.outcomes for each row execute function league.guard_outcome();

create function league.announce_outcomes() returns trigger
language plpgsql security definer set search_path = '' as $$
declare game text;
begin
  for game in select distinct game_id from written loop
    perform shared.broadcast('game:' || game, 'outcome', jsonb_build_object('game_id', game));
  end loop;
  return null;
end $$;
create trigger announce_insert after insert on league.outcomes referencing new table as written
  for each statement execute function league.announce_outcomes();
create trigger announce_update after update on league.outcomes referencing new table as written
  for each statement execute function league.announce_outcomes();

-- ---- settlement ----

create type markets.line_result as enum ('yes', 'no', 'push', 'void');

-- Every quoted line of every market, settled by its outcome: null until there is one. A push needs a rule that
-- allows it (push_at_line, or tie_push for a win question); otherwise a value at the line answers no.
create view markets.line_settlements as
  select m.market_id, l.line, m.game_id, o.status as outcome_status, o.value,
         case
           when m.status = 'void' then 'void'
           when o.value is null then null
           when m.comparator = 'over' then
             case when o.value > l.line then 'yes' when o.value < l.line then 'no'
                  when m.settlement = 'push_at_line' then 'push' else 'no' end
           when m.comparator = 'under' then
             case when o.value < l.line then 'yes' when o.value > l.line then 'no'
                  when m.settlement = 'push_at_line' then 'push' else 'no' end
           when m.comparator = 'at_least' then case when o.value >= l.line then 'yes' else 'no' end
           when m.comparator = 'at_most' then case when o.value <= l.line then 'yes' else 'no' end
           when m.comparator = 'equals' then case when o.value = l.line then 'yes' else 'no' end
           else   -- wins
             case when o.value > l.line then 'yes' when o.value < l.line then 'no'
                  when m.settlement = 'tie_push' then 'push' else 'no' end
         end::markets.line_result as result
    from (select distinct market_id, line from markets.quotes) l
    join markets.markets m using (market_id)
    left join league.outcomes o
      on (o.game_id, o.subject_key, o.target, o.horizon) = (m.game_id, m.subject_key, m.target, m.horizon);

-- ---- who writes ----

grant insert, update on league.outcomes to outcome_worker;
grant select on markets.line_settlements to outcome_worker, forecast_worker;
