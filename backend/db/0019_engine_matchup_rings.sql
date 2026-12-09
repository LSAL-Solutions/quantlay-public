-- 0019: where the points come from, beside an engine's forecast (owner 2026-10-14: restore what the old reading showed).
--
-- The old reading's matchupRings block (quantmodel matchup_rings.for_game): each offence against the other defence,
-- ring by ring from the line out, and each ring's measures. An engine may hand it over in its insights section
-- (`matchup_rings`); the forecast worker writes it into 0007's four matchup slots with the rest of the insights.

grant insert on forecasting.insight_matchups, forecasting.insight_matchup_directions,
  forecasting.insight_matchup_rings, forecasting.insight_matchup_measures to forecast_worker;
