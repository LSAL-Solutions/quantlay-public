-- 0021: where each game is on (owner 2026-10-15: "when the schedule cuts over pull the stations from ESPN").
--
-- The national broadcasts ESPN's scoreboard lists for a game (its competition's broadcasts, the national market's
-- names in ESPN's order: "Prime Video"; "ESPN", "ABC"). The reference worker reads the scoreboard of the week the
-- schedule is on each time it loads the league: at its start, and when a week's last game goes final (the cutover).
-- It writes a game's row only when its networks changed. api.games carries them beside the kickoff.

create table league.game_broadcasts (
  game_id text primary key references league.games on delete cascade,
  networks text[] not null check (cardinality(networks) > 0 and array_position(networks, null) is null
                                  and '' <> all (networks)),
  observed_at timestamptz not null default now()
);
comment on table league.game_broadcasts is 'Each game''s national broadcasts as ESPN lists them: the slate, the header.';
grant select, insert, update on league.game_broadcasts to reference_worker;

-- The games and their networks (none until ESPN lists them), appended so every reader's columns stay as they were.
create or replace view api.games as
  select g.game_id, g.season, g.week, g.kickoff_at, g.status,
         g.away_team_id, g.home_team_id, g.away_score, g.home_score, g.away_periods, g.home_periods,
         cardinality(g.home_periods) > 4 as overtime, g.periods_reconciled,
         g.kicked_off_at, g.finaled_at, g.postponed_at, g.cancelled_at,
         v.venue_id, v.name as venue_name, v.city as venue_city, v.roof, v.surface, v.latitude, v.longitude, v.timezone,
         coalesce(b.networks, '{}') as networks
    from league.games g join league.venues v using (venue_id)
    left join league.game_broadcasts b using (game_id);
comment on view api.games is
  'Games with their venue and networks: the slate, status tags, the header (#1, #3, #5, #6, #8).';
