-- The analytical sections' slots (docs/backend/domain-model.md §11.2a). The ML team derives each section from the
-- forecast's distributions; the backend keeps a typed place for it, shaped as the UI reads it today, so no
-- feature regresses. A slot is a child of its forecast, written once in the producer's own transaction after the
-- forecast; until it is written, its section shows its existing waiting state. Each write is a hint on the game's
-- topic (event "insight", with the slot's name).
--
-- Chances here are whole numbers per 100, as the UI shows them. Team evidence is the one section stored as a
-- document: its nested call, coach and flag blocks are the UI's TeamEvidence (lib/features/reading/team_evidence.dart).

create function forecasting.announce_insight() returns trigger
language plpgsql security definer set search_path = '' as $$
declare game text;
begin
  for game in select distinct f.game_id from written w join forecasting.forecasts f using (forecast_id) loop
    perform shared.broadcast('game:' || game, 'insight', jsonb_build_object('game_id', game, 'slot', tg_table_name));
  end loop;
  return null;
end $$;

create domain forecasting.per100 as smallint check (value between 0 and 100);
create domain forecasting.team_side as text check (value ~ '^[A-Z]{2,3}$' or value in ('even', 'none', 'waiting'));

-- Where the edge is, also in the model: one row per layer.
create table forecasting.insight_edges (
  forecast_id uuid not null references forecasting.forecasts on delete cascade,
  edge_key text not null check (edge_key ~ '^[a-z][a-z0-9_]*$'),
  ordinal smallint not null check (ordinal >= 0),
  name text not null check (name ~ '\S'),
  side forecasting.team_side not null,              -- the team it leans to, or even, none, waiting
  strength real not null check (strength between 0 and 1),
  text text not null check (text ~ '\S'),
  matters text not null check (matters ~ '\S'),     -- how much the layer counts: A lot, Some, A little, …
  rho real,
  primary key (forecast_id, edge_key)
);

-- Where the points come from: each offence against the other defence, its four rings, and each ring's measures.
create table forecasting.insight_matchups (
  forecast_id uuid primary key references forecasting.forecasts on delete cascade,
  as_of timestamptz,
  through_season smallint,
  through_weeks smallint[] not null default '{}',
  provisional boolean not null default false,
  note text,
  summary text[] not null default '{}'
);

create table forecasting.insight_matchup_directions (
  forecast_id uuid not null references forecasting.insight_matchups on delete cascade,
  offence_team_id text not null references league.teams,
  defence_team_id text not null references league.teams,
  total_pts real not null,
  lines text[] not null default '{}',
  primary key (forecast_id, offence_team_id),
  check (offence_team_id <> defence_team_id)
);

create table forecasting.insight_matchup_rings (
  forecast_id uuid not null,
  offence_team_id text not null,
  ring text not null check (ring in ('line', 'run', 'pocket', 'coverage')),
  label text not null check (label ~ '\S'),
  offence_unit text,
  defence_unit text,
  offence_pts real not null,
  defence_pts real not null,
  carried_pts real not null default 0,
  pts real not null,
  untracked real not null default 0 check (untracked between 0 and 1),
  primary key (forecast_id, offence_team_id, ring),
  foreign key (forecast_id, offence_team_id) references forecasting.insight_matchup_directions on delete cascade,
  check (abs(offence_pts + defence_pts + carried_pts - pts) <= 0.051)   -- the UI's slack: the parts add up
);

create table forecasting.insight_matchup_measures (
  forecast_id uuid not null,
  offence_team_id text not null,
  ring text not null,
  measure_key text not null check (measure_key ~ '\S'),
  ordinal smallint not null check (ordinal >= 0),
  label text not null check (label ~ '\S'),
  unit text not null check (unit in ('pct', 'yds', 'sec', 'number')),
  offence real,
  defence real,
  matchup real,
  league real,
  offence_wants_higher boolean,
  primary key (forecast_id, offence_team_id, ring, measure_key),
  foreign key (forecast_id, offence_team_id, ring) references forecasting.insight_matchup_rings on delete cascade
);

-- Tipping points: a moment that swings the game, how often it happens, and who wins when it does.
create table forecasting.insight_tipping_points (
  forecast_id uuid not null references forecasting.forecasts on delete cascade,
  tipping_key text not null check (tipping_key ~ '^[a-z][a-z0-9_]*$'),
  ordinal smallint not null check (ordinal >= 0),
  label text not null check (label ~ '\S'),
  share forecasting.per100 not null,
  home_win forecasting.per100 not null,
  away_win forecasting.per100 not null,
  primary key (forecast_id, tipping_key)
);

-- How it might go: halftime scripts, who wins from each, the final score, and each prop's over given the script.
create table forecasting.insight_scripts (
  forecast_id uuid not null references forecasting.forecasts on delete cascade,
  script_key text not null check (script_key ~ '^[a-z][a-z0-9_]*$'),
  ordinal smallint not null check (ordinal >= 0),
  name text not null check (name ~ '\S'),
  share forecasting.per100 not null,
  home_win forecasting.per100 not null,
  away_win forecasting.per100 not null,
  home_final real not null,
  away_final real not null,
  primary key (forecast_id, script_key)
);

create table forecasting.insight_script_props (
  forecast_id uuid not null,
  script_key text not null,
  player_id text not null references league.players,
  target text not null references league.targets,
  over forecasting.per100 not null,
  primary key (forecast_id, script_key, player_id, target),
  foreign key (forecast_id, script_key) references forecasting.insight_scripts on delete cascade
);

-- Teams tab, tonight: each team's volumes, its quarterback, staff and the opponent's defence, and its rates
-- against the league's.
create table forecasting.insight_team_volumes (
  forecast_id uuid not null references forecasting.forecasts on delete cascade,
  team_id text not null references league.teams,
  plays real not null check (plays >= 0),
  pass_per100 forecasting.per100 not null,
  carries real not null check (carries >= 0),
  targets real not null check (targets >= 0),
  qb_starter text,
  qb_td_rate real,
  head_coach text,
  offensive_coordinator text,
  defensive_coordinator text,
  opponent_defense_games smallint check (opponent_defense_games >= 0),
  opponent_rush_allowed real,
  opponent_rush_rank smallint check (opponent_rush_rank between 1 and 32),
  opponent_pass_allowed real,
  opponent_pass_rank smallint check (opponent_pass_rank between 1 and 32),
  primary key (forecast_id, team_id),
  check ((qb_starter is null) = (qb_td_rate is null)),
  check (num_nulls(opponent_defense_games, opponent_rush_allowed, opponent_rush_rank, opponent_pass_allowed,
                   opponent_pass_rank) in (0, 5))
);

create table forecasting.insight_team_rates (
  forecast_id uuid not null references forecasting.forecasts on delete cascade,
  team_id text not null references league.teams,
  rate_key text not null check (rate_key ~ '\S'),
  tonight real not null,
  league real not null,
  primary key (forecast_id, team_id, rate_key)
);

-- Teams tab, offense, defense, coach and flags: one document per team and section.
create table forecasting.insight_team_evidence (
  forecast_id uuid not null references forecasting.forecasts on delete cascade,
  team_id text not null references league.teams,
  section text not null check (section in ('offense', 'defense', 'coach', 'flags')),
  document jsonb not null check (jsonb_typeof(document) = 'object'),
  primary key (forecast_id, team_id, section)
);

-- Watch list: a threshold the model watches, tonight's value, and whether it is past it.
create table forecasting.insight_watch_items (
  forecast_id uuid not null references forecasting.forecasts on delete cascade,
  team_id text not null references league.teams,
  item_key text not null check (item_key ~ '\S'),
  ordinal smallint not null check (ordinal >= 0),
  name text not null check (name ~ '\S'),
  unit text not null check (unit ~ '\S'),
  threshold real not null,
  value real not null,
  past boolean not null,
  primary key (forecast_id, team_id, item_key)
);

-- Player sheet, why: the reasons a prop leans, each naming its layer and how far it swings the chance; and the
-- prop's tag.
create table forecasting.insight_player_reasons (
  forecast_id uuid not null references forecasting.forecasts on delete cascade,
  player_id text not null references league.players,
  target text not null references league.targets,
  ordinal smallint not null check (ordinal >= 0),
  layer text not null check (layer in ('workload', 'matchup', 'game_flow', 'line')),
  direction text not null check (direction in ('over', 'under', 'none')),
  text text not null check (text ~ '\S'),
  swing_from forecasting.per100,
  swing_to forecasting.per100,
  primary key (forecast_id, player_id, target, ordinal),
  check ((swing_from is null) = (swing_to is null))
);

create table forecasting.insight_player_tags (
  forecast_id uuid not null references forecasting.forecasts on delete cascade,
  player_id text not null references league.players,
  target text not null references league.targets,
  tag text not null check (tag ~ '\S'),
  primary key (forecast_id, player_id, target)
);

-- Together: a leg that moves with this one; both per 100, and what both would be if they were unrelated.
create table forecasting.insight_together (
  forecast_id uuid not null references forecasting.forecasts on delete cascade,
  player_id text not null references league.players,
  target text not null references league.targets,
  with_subject_key text not null check (with_subject_key ~ '\S'),   -- a player id, a team code, or game
  with_target text not null references league.targets,
  with_label text not null check (with_label ~ '\S'),
  both_per100 forecasting.per100 not null,
  unrelated_per100 forecasting.per100 not null,
  primary key (forecast_id, player_id, target, with_subject_key, with_target)
);

-- What if…: a scene, how often it happens, and a prop's over in it.
create table forecasting.insight_scenes (
  forecast_id uuid not null references forecasting.forecasts on delete cascade,
  player_id text not null references league.players,
  target text not null references league.targets,
  scene text not null check (scene ~ '\S'),
  share forecasting.per100 not null,
  over forecasting.per100 not null,
  primary key (forecast_id, player_id, target, scene)
);

-- Written once, and heard on the game's topic. The children of a slot announce with their parent.
do $$
declare slot text;
begin
  foreach slot in array array['insight_edges', 'insight_matchups', 'insight_matchup_directions', 'insight_matchup_rings',
                              'insight_matchup_measures', 'insight_tipping_points', 'insight_scripts',
                              'insight_script_props', 'insight_team_volumes', 'insight_team_rates',
                              'insight_team_evidence', 'insight_watch_items', 'insight_player_reasons',
                              'insight_player_tags', 'insight_together', 'insight_scenes'] loop
    execute format('create trigger written_once before update on forecasting.%I for each row execute function shared.refuse_update()', slot);
    execute format('grant insert on forecasting.%I to insight_writer', slot);
    execute format('grant select on forecasting.%I to insight_writer, forecast_worker', slot);
  end loop;
  foreach slot in array array['insight_edges', 'insight_matchups', 'insight_tipping_points', 'insight_scripts',
                              'insight_team_volumes', 'insight_team_rates', 'insight_team_evidence',
                              'insight_watch_items', 'insight_player_reasons', 'insight_player_tags',
                              'insight_together', 'insight_scenes'] loop
    execute format('create trigger announce after insert on forecasting.%I referencing new table as written '
                   'for each statement execute function forecasting.announce_insight()', slot);
  end loop;
end $$;
