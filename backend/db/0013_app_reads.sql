-- What the app reads beside a forecast's rows (the client cutover, docs/backend/domain-model.md §6): the forecast's
-- identity as the engine named it (its prediction digest, when it was computed, by which engine), its players as its
-- graph named them, with their team, and each target's floor and step.

create or replace view forecasting.visible_forecasts as
  select f.forecast_id, f.game_id, f.kind, f.state_revision, f.status, f.published_at, f.superseded_at,
         f.forecast_time, f.model_revision, f.bundle_id, f.calibrated, f.production_qualified,
         s.forecast_id is not null as current,
         f.prediction_digest, f.computed_at, f.engine_revision
    from forecasting.forecasts f
    left join forecasting.forecast_selections s on s.forecast_id = f.forecast_id
   where f.status in ('published', 'superseded');

create or replace view api.forecasts as
  select * from forecasting.visible_forecasts;
comment on view api.forecasts is
  'Published forecasts; current marks each game''s pregame and live one; prediction_digest is the engine''s id.';

create view api.forecast_players as
  select v.game_id, v.kind, v.current, e.forecast_id, e.player_id, e.team_id, coalesce(e.name, p.name) as name,
         coalesce(e.role, p.position) as position
    from forecasting.visible_forecasts v
    join forecasting.forecast_entities e using (forecast_id)
    join league.players p using (player_id);
comment on view api.forecast_players is 'A forecast''s players as its graph names them, with their team (#2, #13).';

-- Each target with what its values can be (quantlay.league.targets.Target: floor, lattice), so a reader floors and
-- steps a range as the backend does.
create view api.targets as
  select target, task, units,
         case when units in ('count', 'points') and target not in ('team_margin', 'home_margin') then 0 end as floor,
         case when target = 'sacks' then 0.5 else 1 end as lattice
    from league.targets;
comment on view api.targets is 'Targets: task, units, the floor a range is held to and the step values take.';

grant select on api.forecasts, api.forecast_players, api.targets to anon, authenticated;
