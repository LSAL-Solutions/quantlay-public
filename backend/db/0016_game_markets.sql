-- 0016: the books' open markets of a game, for the engines (owner 2026-10-14: the migration reproduces what worked).
--
-- Before the backend, the hypervolume engine read each game's odds catalog (the site's data/odds files) for two roster
-- signals, never a price: a quarterback market names the starter (quarterbacks above him on the chart are treated as
-- not starting), and a skill player with markets who is off the week's chart joins the game. The catalogs went with
-- the old odds pipeline; the odds worker now writes the books' markets here. api.game_markets lists a game's open
-- markets that a book quotes now, by subject, target and horizon, so any engine can read them before it forecasts
-- (line_readouts need a forecast first). Public data, as the line readouts are.

create view api.game_markets as
  select m.game_id, m.market_id, m.subject_kind, m.player_id, m.team_id, m.target, m.horizon, m.comparator,
         m.settlement
    from markets.markets m
   where m.status = 'open'
     and exists (select from markets.quoted_lines q where q.market_id = m.market_id);
comment on view api.game_markets is
  'A game''s open markets with a line a book quotes now: the engines'' roster signals (a quarterback market names the '
  'starter; a player with markets plays).';

grant select on api.game_markets to anon, authenticated;
