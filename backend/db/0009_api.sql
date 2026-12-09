-- What the app reads (docs/backend/domain-model.md §6): PostgREST serves only the api schema, to anon and
-- authenticated. Each view answers one or more access patterns, named in its comment; the private schemas stay
-- private. A forecast is visible once published and until retracted; `current` marks the one its game's selection
-- points at. Only the account views run as the caller, so row-level security shows a caller their own rows.

-- ---- reference ----

create view api.teams as
  select team_id, name, nickname, conference, division from league.teams;
comment on view api.teams is 'Teams by nflverse code (#8, #18).';

create view api.players as
  select player_id, name, position from league.players;
comment on view api.players is 'Players; name is trigram-indexed for search (#18).';

-- ---- weeks and games ----

create view api.games as
  select g.game_id, g.season, g.week, g.kickoff_at, g.status,
         g.away_team_id, g.home_team_id, g.away_score, g.home_score, g.away_periods, g.home_periods,
         cardinality(g.home_periods) > 4 as overtime, g.periods_reconciled,
         g.kicked_off_at, g.finaled_at, g.postponed_at, g.cancelled_at,
         v.venue_id, v.name as venue_name, v.city as venue_city, v.roof, v.surface, v.latitude, v.longitude, v.timezone
    from league.games g join league.venues v using (venue_id);
comment on view api.games is 'Games with their venue: the slate, status tags, the header (#1, #3, #5, #6, #8).';

create view api.weeks as
  select w.season, w.week, w.season_type, w.starts_at, w.ends_at,
         count(g.game_id)::integer as games,
         count(g.game_id) filter (where g.status = 'in_progress')::integer as in_progress,
         count(g.game_id) filter (where g.status = 'final')::integer as final,
         case when count(g.game_id) = 0 then 'upcoming'
              when bool_and(g.status in ('final', 'cancelled')) then 'settled'
              when bool_or(g.status in ('in_progress', 'final')) then 'in_play'
              else 'upcoming' end as state
    from league.weeks w left join league.games g using (season, week)
   group by w.season, w.week;
comment on view api.weeks is 'Each week and its state, derived from its games.';

-- The week the site shows: the earliest with a game still to settle, else the latest.
create view api.current_week as
  with by_week as (
    select season, week, bool_and(status in ('final', 'cancelled')) as settled from league.games group by season, week
  )
  select season, week from (
    (select season, week, 0 as preference from by_week where not settled order by season, week limit 1)
    union all
    (select season, week, 1 from by_week where settled order by season desc, week desc limit 1)
  ) candidates
  order by preference limit 1;
comment on view api.current_week is 'The current week: the earliest unsettled, else the latest.';

-- Each team's record coming into a game: its finals of earlier weeks that season.
create view api.team_records as
  select g.game_id, side.team_id,
         count(*) filter (where side.team_id = p.home_team_id and p.home_score > p.away_score
                             or side.team_id = p.away_team_id and p.away_score > p.home_score)::integer as wins,
         count(*) filter (where side.team_id = p.home_team_id and p.home_score < p.away_score
                             or side.team_id = p.away_team_id and p.away_score < p.home_score)::integer as losses,
         count(*) filter (where p.home_score = p.away_score)::integer as ties
    from league.games g
    cross join lateral (values (g.away_team_id), (g.home_team_id)) as side (team_id)
    left join league.games p
      on p.season = g.season and p.week < g.week and p.status = 'final'
     and side.team_id in (p.away_team_id, p.home_team_id)
   group by g.game_id, side.team_id;
comment on view api.team_records is 'Record coming in, per game and team (#8).';

create view api.game_states as
  select game_id, revision, observed_at, phase, period, seconds_remaining, away_score, home_score,
         possession, down, to_go, yardline_100, last_play
    from league.game_states;
comment on view api.game_states is 'Every state of a game, for the live chart (#14).';

create view api.game_states_current as
  select game_id, revision, observed_at, phase, period, seconds_remaining, away_score, home_score,
         possession, down, to_go, yardline_100, last_play
    from league.game_states_current;
comment on view api.game_states_current is 'Each game''s current state: the live rail and hero (#4, #7).';

create view api.roster as
  select g.game_id, r.team_id, r.player_id, p.name, coalesce(r.position, p.position) as position, r.status
    from league.games g
    join league.roster_entries r
      on (r.season, r.week) = (g.season, g.week) and r.team_id in (g.away_team_id, g.home_team_id)
    join league.players p using (player_id);
comment on view api.roster is 'Who is on each side for a game (#12).';

-- ---- forecasts ----

create view forecasting.visible_forecasts as
  select f.forecast_id, f.game_id, f.kind, f.state_revision, f.status, f.published_at, f.superseded_at,
         f.forecast_time, f.model_revision, f.bundle_id, f.calibrated, f.production_qualified,
         s.forecast_id is not null as current
    from forecasting.forecasts f
    left join forecasting.forecast_selections s on s.forecast_id = f.forecast_id
   where f.status in ('published', 'superseded');

create view api.forecasts as
  select * from forecasting.visible_forecasts;
comment on view api.forecasts is 'Published forecasts; current marks each game''s pregame and live one.';

create view api.forecast_summaries as
  select v.game_id, v.kind, v.current, v.state_revision, v.published_at, s.*
    from forecasting.visible_forecasts v join forecasting.forecast_summaries s using (forecast_id);
comment on view api.forecast_summaries is
  'Who wins, tie, overtime, first score, score and total ranges per horizon (#2, #3, #4, #6, #14).';

create view api.distributions as
  select v.game_id, v.kind, v.current, d.forecast_id, d.subject_kind, d.player_id, d.team_id, d.target, d.task,
         d.horizon, d.status, d.training_support, d.q05, d.q10, d.q25, d.q50, d.q75, d.q90, d.q95, d.probability,
         d.observed_value, d.scope_closed
    from forecasting.visible_forecasts v join forecasting.distributions d using (forecast_id);
comment on view api.distributions is 'A forecast''s distributions: the player sheet (#13).';

-- Every active quoted line: how many books quote it, and how many as their main line.
create view markets.quoted_lines as
  select market_id, line, count(distinct book_id)::integer as books,
         count(distinct book_id) filter (where main)::integer as main_books
    from markets.current_quotes where status = 'active'
   group by market_id, line;

create view api.line_readouts as
  select v.game_id, v.kind, v.current, v.state_revision, r.forecast_id, r.market_id,
         m.subject_kind, m.player_id, m.team_id, m.target, m.horizon, m.comparator, m.settlement,
         r.line, ml.line is not null as main, coalesce(q.books, 0) as books, ml.books_of,
         r.yes, r.no, r.push, r.lean_side, r.lean_per100
    from forecasting.visible_forecasts v
    join forecasting.line_readouts r using (forecast_id)
    join markets.markets m using (market_id)
    left join markets.market_main_lines ml on (ml.market_id, ml.line) = (r.market_id, r.line)
    left join markets.quoted_lines q on (q.market_id, q.line) = (r.market_id, r.line);
comment on view api.line_readouts is
  'The chance at every quoted line; main marks the main line; strongest calls by lean (#2, #10, #14, #16).';

create view api.prop_counts as
  select v.game_id, v.kind, v.current, v.forecast_id, h.horizon,
         (select count(*) from forecasting.distributions d
           where d.forecast_id = v.forecast_id and d.horizon = h.horizon and d.subject_kind = 'player')::integer as props,
         (select count(*) from forecasting.line_readouts r
            join markets.markets m using (market_id)
            join markets.market_main_lines ml on (ml.market_id, ml.line) = (r.market_id, r.line)
           where r.forecast_id = v.forecast_id and m.horizon = h.horizon and m.subject_kind = 'player')::integer as lined_props,
         (select count(distinct m.player_id) from forecasting.line_readouts r
            join markets.markets m using (market_id)
            join markets.market_main_lines ml on (ml.market_id, ml.line) = (r.market_id, r.line)
           where r.forecast_id = v.forecast_id and m.horizon = h.horizon and m.subject_kind = 'player')::integer
           as players_with_lines
    from forecasting.visible_forecasts v
    cross join unnest(enum_range(null::league.horizon)) as h (horizon);
comment on view api.prop_counts is 'Props, props with a main line, and players with one: the badge and hero (#2, #11).';

-- ---- outcomes and settlement ----

create view api.outcomes as
  select o.game_id, g.season, g.week, g.kickoff_at, o.subject_kind, o.player_id, o.team_id, o.target, o.horizon,
         o.value, o.status, o.revision, o.observed_at,
         case r.team_id when g.away_team_id then g.home_team_id when g.home_team_id then g.away_team_id end
           as opponent_team_id
    from league.outcomes o
    join league.games g using (game_id)
    left join league.roster_entries r
      on (r.season, r.week, r.player_id) = (g.season, g.week, o.player_id)
     and r.team_id in (g.away_team_id, g.home_team_id);
comment on view api.outcomes is 'Observed values: a game''s box and a player''s history with the opponent (#13, #15).';

create view api.line_settlements as
  select market_id, line, game_id, result, outcome_status from markets.line_settlements;
comment on view api.line_settlements is 'Each quoted line, settled once its outcome is in (#15, #16).';

-- How the pregame calls landed: each final game's pregame forecast, at each main line, against its settlement.
create view api.track_record as
  select g.game_id, g.season, g.week, r.forecast_id, r.market_id, m.subject_kind, m.player_id, m.team_id, m.target,
         m.horizon, r.line, r.lean_side, r.lean_per100, st.result,
         case when st.result in ('yes', 'no') and r.lean_side is not null then r.lean_side::text = st.result::text end
           as hit
    from forecasting.forecast_selections s
    join league.games g using (game_id)
    join forecasting.line_readouts r on r.forecast_id = s.forecast_id
    join markets.markets m on m.market_id = r.market_id
    join markets.market_main_lines ml on (ml.market_id, ml.line) = (r.market_id, r.line)
    join markets.line_settlements st on (st.market_id, st.line) = (r.market_id, r.line)
   where s.kind = 'pregame' and g.status = 'final';
comment on view api.track_record is 'Pregame calls at main lines against their settlement, per season (#19).';

-- ---- context ----

create view api.weather_readings as
  select distinct on (game_id) game_id, reading_id, issued_at, source, low_f, high_f, day_code, sunrise_at, sunset_at
    from league.weather_readings order by game_id, issued_at desc;
comment on view api.weather_readings is 'Each game''s newest weather reading (#9).';

create view api.weather_hours as
  select w.game_id, h.hour_at, h.temperature_f, h.weather_code, h.wind_mph, h.gust_mph, h.wind_direction_deg,
         h.is_day, h.precipitation_mm, h.cloud_cover_pct, h.humidity_pct
    from api.weather_readings w join league.weather_hours h using (reading_id);
comment on view api.weather_hours is 'The hours of each game''s newest weather reading (#9).';

create view api.news as
  select n.news_id, coalesce(n.development_id, n.news_id) as development_id, n.revision, n.title, n.summary,
         n.publisher, n.url, n.kind, n.association, n.game_id, n.published_at, n.event_at, n.ingested_at,
         n.retracted, n.corrected,
         coalesce((select array_agg(t.team_id order by t.team_id) from league.news_item_teams t
                    where t.news_id = n.news_id), '{}') as teams
    from league.news_items n;
comment on view api.news is 'News, newest first by published_at (#21).';

-- ---- the analytical sections (0007), for visible forecasts ----

do $$
declare slot text;
begin
  foreach slot in array array['insight_edges', 'insight_matchups', 'insight_matchup_directions', 'insight_matchup_rings',
                              'insight_matchup_measures', 'insight_tipping_points', 'insight_scripts',
                              'insight_script_props', 'insight_team_volumes', 'insight_team_rates',
                              'insight_team_evidence', 'insight_watch_items', 'insight_player_reasons',
                              'insight_player_tags', 'insight_together', 'insight_scenes'] loop
    execute format('create view api.%1$I as select v.game_id, v.kind, v.current, i.* '
                   'from forecasting.visible_forecasts v join forecasting.%1$I i using (forecast_id)', slot);
  end loop;
end $$;

-- ---- the caller's own account ----

create view api.my_season_passes with (security_invoker = true) as
  select p.season, p.status, p.valid_until, p.status = 'active' and p.valid_until > now() as in_force,
         p.activated_at
    from accounts.season_passes p;
comment on view api.my_season_passes is 'The caller''s Season Passes: row-level security keys on the token''s sub (#20).';

create view api.my_question_allowances with (security_invoker = true) as
  select window_start, window_kind, allowed, used, allowed - used as left_over
    from accounts.question_allowances;
comment on view api.my_question_allowances is 'The caller''s free questions per window.';

-- ---- grants ----

grant usage on schema api to anon, authenticated;
grant select on all tables in schema api to anon, authenticated;
