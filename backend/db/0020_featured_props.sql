-- 0020: the props to watch, beside an engine's forecast (owner 2026-10-14: restore what the old reading showed).
--
-- The old reading named three props to watch (reading.featured): each side's headline players at their main stat (the
-- starting passer's pass yards, the lead back's rush yards, the top target's receiving yards: the most volume in the
-- simulated games among players the books price there), strongest lean first. An engine names them in its insights
-- section (`featured_props`); the forecast worker writes them here and the Overview shows them. The engine reads the
-- books' main lines from api.game_markets, which now carries each market's main line (markets.market_main_lines).

create table forecasting.insight_featured_props (
  forecast_id uuid not null references forecasting.forecasts on delete cascade,
  ordinal smallint not null check (ordinal >= 0),
  player_id text not null references league.players,
  target text not null references league.targets,
  primary key (forecast_id, ordinal),
  unique (forecast_id, player_id, target)
);
comment on table forecasting.insight_featured_props is
  'Props to watch, strongest lean first (the old reading''s featured): the Overview.';
create trigger written_once before update on forecasting.insight_featured_props
  for each row execute function shared.refuse_update();
create trigger announce after insert on forecasting.insight_featured_props referencing new table as written
  for each statement execute function forecasting.announce_insight();
grant select on forecasting.insight_featured_props to insight_writer, forecast_worker;
grant insert on forecasting.insight_featured_props to insight_writer, forecast_worker;

create view api.insight_featured_props as
  select v.game_id, v.kind, v.current, i.*
    from forecasting.visible_forecasts v join forecasting.insight_featured_props i using (forecast_id);
grant select on api.insight_featured_props to anon, authenticated;

-- The books' main line beside each open market: what the engines read the props to watch at.
create or replace view api.game_markets as
  select m.game_id, m.market_id, m.subject_kind, m.player_id, m.team_id, m.target, m.horizon, m.comparator,
         m.settlement, ml.line as main_line
    from markets.markets m
    left join markets.market_main_lines ml using (market_id)
   where m.status = 'open'
     and exists (select from markets.quoted_lines q where q.market_id = m.market_id);
