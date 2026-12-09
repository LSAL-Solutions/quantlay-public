-- 0021: tonight's board beside each forecast (owner 2026-10-14: restore what the old reading showed).
--
-- The old reading carried the board as `coverage` (quantmodel src/__v1/hypervolume/reading.py coverage): every book
-- line on the game's board (one book's active line on one market), the books quoting them, and how many of those lines
-- the forecast answers, by family. The landing's "Every line on the board, answered" shows them; the landing reads
-- counts only (it never loads the player rows), so the board is counted here. A line is answered when the forecast
-- has a readout at it, whichever engine wrote the forecast.

-- Each book's active line on each market: the board's unit (the old catalogs' offers).
create view markets.book_lines as
  select distinct m.game_id, q.market_id, q.book_id, q.line, m.target, m.horizon
    from markets.current_quotes q
    join markets.markets m using (market_id)
   where q.status = 'active' and m.status <> 'void';
comment on view markets.book_lines is 'Each book''s active line on each market: the board.';

create view api.forecast_board as
  select v.game_id, v.kind, v.current, v.forecast_id,
         (select count(distinct b.book_id) from markets.book_lines b where b.game_id = v.game_id)::integer as books,
         (select count(*) from markets.book_lines b where b.game_id = v.game_id)::integer as lines,
         coalesce((select jsonb_agg(jsonb_build_object('target', a.target, 'horizon', a.horizon, 'lines', a.lines)
                                    order by a.target, a.horizon)
                     from (select b.target, b.horizon, count(*)::integer as lines
                             from markets.book_lines b
                            where b.game_id = v.game_id
                              and exists (select from forecasting.line_readouts r
                                           where r.forecast_id = v.forecast_id
                                             and (r.market_id, r.line) = (b.market_id, b.line))
                            group by b.target, b.horizon) a),
                  '[]'::jsonb) as answered
    from forecasting.visible_forecasts v;
comment on view api.forecast_board is
  'Tonight''s board: the books, their lines, and the lines the forecast answers by target and horizon (the landing).';
grant select on api.forecast_board to anon, authenticated;
