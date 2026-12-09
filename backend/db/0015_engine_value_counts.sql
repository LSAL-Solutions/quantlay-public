-- 0015: an engine's count, beside its quantiles (owner 2026-10-14).
--
-- The hypervolume engine simulates each game 8,192 times; the old site counted those paths for every chance. The
-- engine contract carried only seven quantiles, so the backend redrew chances by interpolating between them, and
-- lumpy football scores came out wrong (a quarter tie read 5 in 100 where the paths say 15). An engine may now hand
-- over its count: the share of simulated games at each value of a regression target. A distribution with a count
-- reads every chance from it exactly (quantlay.forecasts.distribution, method engine_value_counts_v1); its quantiles
-- still give the ranges. Distributions without one read as before. Python checks the count's values and shares;
-- the database keeps the two arrays together on available regression rows.

alter table forecasting.distributions
  add column count_values double precision[],
  add column count_shares double precision[],
  add constraint distributions_count_shape check (
    (count_values is null and count_shares is null)
    or (status = 'available' and task = 'regression'
        and cardinality(count_values) >= 1 and cardinality(count_values) = cardinality(count_shares)));

comment on column forecasting.distributions.count_values is
  'The values the engine''s simulated games landed on, increasing (with count_shares: an engine''s count).';
comment on column forecasting.distributions.count_shares is
  'The share of simulated games at each of count_values, summing to one.';

-- The old reading's dots (reading.dots: twenty quantiles of the paths at (k + 0.5) / 20), from the count: the total's
-- and the away side's margin's strip in the summary, each player's in the player sheet.
alter table forecasting.distributions
  add column dots double precision[] check (dots is null or cardinality(dots) = 20);
alter table forecasting.forecast_summaries
  add column total_dots double precision[] check (total_dots is null or cardinality(total_dots) = 20),
  add column margin_dots double precision[] check (margin_dots is null or cardinality(margin_dots) = 20);
comment on column forecasting.distributions.dots is 'Twenty dots of the simulated games, from the count (none without).';
comment on column forecasting.forecast_summaries.margin_dots is 'Twenty dots of the away side''s margin (away minus home).';

create or replace view api.distributions as
  select v.game_id, v.kind, v.current, d.forecast_id, d.subject_kind, d.player_id, d.team_id, d.target, d.task,
         d.horizon, d.status, d.training_support, d.q05, d.q10, d.q25, d.q50, d.q75, d.q90, d.q95, d.probability,
         d.observed_value, d.scope_closed, d.dots
    from forecasting.visible_forecasts v join forecasting.distributions d using (forecast_id);
create or replace view api.forecast_summaries as
  select v.game_id, v.kind, v.current, v.state_revision, v.published_at, s.*
    from forecasting.visible_forecasts v join forecasting.forecast_summaries s using (forecast_id);
