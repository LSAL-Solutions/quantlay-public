-- Saved picks' lines, and how long a live forecast's detail is kept (docs/backend/domain-model.md §12; owner,
-- 2026-10-12).
--
-- A saved pick lives on the reader's device (owner rule: accounts only for subscriptions). It records its game,
-- market, line and side, the chance when it was picked, and, for a live pick, the moment. To track it, the device
-- reads that line's chance now (api.line_readouts) and its settlement (api.line_settlements). So every line a pick
-- can name gets a readout from each forecast, and settles:
--   - every line any book ever quoted for the market, even after the line moved;
--   - every line a ticket photo named that no book quotes (a tracked line). A tracked line names no reader.
-- markets.readout_lines is that set: the forecast worker's work list, and what settles.
--
-- A live forecast's detail is not kept once a newer one replaces it (owner: "we do not need to keep the live
-- update"; the pick keeps its own chance). When a live forecast is superseded or retracted, its distributions,
-- nodes, readouts and insight slots go. Its row and summaries stay, so the live tab's who-wins-now history keeps
-- every update.

-- ---- lines a ticket named ----

create table markets.tracked_lines (
  market_id uuid not null references markets.markets on delete cascade,
  line numeric(6, 1) not null check (line * 2 = trunc(line * 2)),
  tracked_at timestamptz not null default now(),
  primary key (market_id, line)
);

create view markets.readout_lines as
  select market_id, line from markets.quotes
  union
  select market_id, line from markets.tracked_lines;

-- Settlement now covers every readout line, not only the quoted ones (same columns as 0005's).
create or replace view markets.line_settlements as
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
    from markets.readout_lines l
    join markets.markets m using (market_id)
    left join league.outcomes o
      on (o.game_id, o.subject_key, o.target, o.horizon) = (m.game_id, m.subject_key, m.target, m.horizon);

-- A new line is an event for the forecast worker, never something it polls for: the current forecasts of these
-- games need readouts at it now, not at the next forecast. One notice per statement, naming its games.
create function markets.notify_readout_lines() returns trigger
language plpgsql security definer set search_path = '' as $$
declare games jsonb;
begin
  select jsonb_agg(distinct m.game_id) into games from written w join markets.markets m using (market_id);
  if games is not null then
    perform pg_notify('readout_lines', jsonb_build_object('games', games)::text);
  end if;
  return null;
end $$;
create trigger notify_readout_lines after insert on markets.quotes referencing new table as written
  for each statement execute function markets.notify_readout_lines();
create trigger notify_readout_lines after insert on markets.tracked_lines referencing new table as written
  for each statement execute function markets.notify_readout_lines();

-- ---- a live forecast's detail goes when it is replaced ----

create function forecasting.drop_live_detail() returns trigger
language plpgsql security definer set search_path = '' as $$
declare slot text;
begin
  delete from forecasting.line_readouts where forecast_id = new.forecast_id;
  delete from forecasting.forecast_entities where forecast_id = new.forecast_id;   -- its distributions with them
  -- Each section's top table; their children go with them.
  foreach slot in array array['insight_edges', 'insight_matchups', 'insight_tipping_points', 'insight_scripts',
                              'insight_team_volumes', 'insight_team_rates', 'insight_team_evidence',
                              'insight_watch_items', 'insight_player_reasons', 'insight_player_tags',
                              'insight_together', 'insight_scenes'] loop
    execute format('delete from forecasting.%I where forecast_id = $1', slot) using new.forecast_id;
  end loop;
  return null;
end $$;
create trigger drop_live_detail after update of status on forecasting.forecasts
  for each row when (new.kind = 'live' and new.status in ('superseded', 'retracted') and old.status is distinct from new.status)
  execute function forecasting.drop_live_detail();

-- ---- who writes ----

-- The ticket reader binds a photo's legs to markets: it may define a market no book quotes yet, and track a line
-- no book quotes. It reads what the app reads, to answer each leg's chance now.
grant usage on schema shared, league, markets, api to ticket_reader;
grant select on all tables in schema league to ticket_reader;
alter default privileges in schema league grant select on tables to ticket_reader;
grant select on all tables in schema markets to ticket_reader;
grant select on all tables in schema api to ticket_reader;
grant insert on markets.markets, markets.tracked_lines to ticket_reader;
grant execute on function shared.uuid_v7() to ticket_reader;
grant select on markets.tracked_lines, markets.readout_lines to odds_worker, forecast_worker, insight_writer, outcome_worker;
