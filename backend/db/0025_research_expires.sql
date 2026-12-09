-- A report request expires when the report stops being worth writing:
--   pregame                  at kickoff
--   a live checkpoint        once the game is over: kickoff + 4 hours, past any overtime
-- The dispatcher hands the moment to the agent server with the event (POST /events "expires"). A writer run still
-- queued when it passes ends `timeout` without calling the model, and the next request takes its turn.
-- Why: the writer runs one report at a time per env, about one an hour. On 2026-10-19 Sunday's halftime reports were
-- still being written on Monday, for games long over, while that night's pregame report waited behind them.

create function reports.research_expires(p_game_id text, p_checkpoint text) returns timestamptz
language sql stable security definer set search_path = '' as $$
  select case when p_checkpoint = 'pregame' then g.kickoff_at else g.kickoff_at + interval '4 hours' end
    from league.games g
   where g.game_id = p_game_id
$$;

-- The dispatcher's side, as 0012 had it, plus the request's expiry (null for a game the schedule doesn't know).
create or replace function reports.next_research_request() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare r reports.research_requests;
begin
  select * into r from reports.research_requests where status = 'pending' and next_at <= now()
   order by next_at for update skip locked limit 1;
  if r.id is null then
    return null;
  end if;
  update reports.research_requests set attempts = attempts + 1, next_at = now() + interval '2 minutes'
   where id = r.id;
  return jsonb_build_object('id', r.id, 'event', r.event, 'attempts', r.attempts + 1,
    'expires', to_char(reports.research_expires(r.event ->> 'gameId', r.event ->> 'checkpoint') at time zone 'utc',
                       'YYYY-MM-DD"T"HH24:MI:SS"Z"'));
end $$;

revoke all on function reports.research_expires(text, text) from public;
grant execute on function reports.research_expires(text, text) to forecast_worker;
