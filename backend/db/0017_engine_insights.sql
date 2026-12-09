-- 0017: an engine's insights beside its forecast (owner 2026-10-14: the migration reproduces what worked).
--
-- The old reading built the Teams tab from the simulated games and the laws (plays, pass share, carries, targets, the
-- quarterback, the staff, the opponent's defence, each unit's rate against the league's, the watch list). An engine
-- may hand them over in its completed document's `insights` section (quantlay.forecasts.insights); the forecast worker
-- writes them into 0007's slots as it adds the forecast, so they are the forecast's own whichever engine made it.

grant insert on forecasting.insight_team_volumes, forecasting.insight_team_rates, forecasting.insight_watch_items
  to forecast_worker;
