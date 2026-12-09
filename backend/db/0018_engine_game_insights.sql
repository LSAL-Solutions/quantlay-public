-- 0018: the game's insights beside an engine's forecast (owner 2026-10-14: restore what the old reading showed).
--
-- The old reading's game block from the simulated games (reading.game_block, reading.edges): how it might go (halftime
-- scripts, who wins from each, the finals), the tipping points (who scores first, kept when they swing the game), and
-- where the edge is (each layer's side and strength). An engine may hand them over in its `insights` section; the
-- forecast worker writes them into 0007's slots beside the Teams tab's (0017).

grant insert on forecasting.insight_scripts, forecasting.insight_tipping_points, forecasting.insight_edges
  to forecast_worker;
