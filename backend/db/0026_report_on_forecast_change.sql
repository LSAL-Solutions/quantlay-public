-- A pregame report on a real change only (owner 2026-10-21: "request a new report only when the forecast itself
-- changed, comparing its content without the request time").
--
-- 0022 asked for a pregame report at most once per 12 hours, but every input names its own cutoff, forecast id and
-- times, so an unchanged forecast looked new twice a day: week 7 got about 12 rewrites per game per environment
-- before kickoff, each about 50 minutes of the writer's one lane, and requests waited 8 hours (median).
-- The worker now writes the forecast's content digest into the input (forecast.contentDigest); a pregame request whose
-- digest this game already had is not made. Live checkpoints are unchanged. An input without a digest (none are
-- written any more) is never held back.

create or replace function reports.request_research(p_game_id text, p_checkpoint text, p_forecast_id uuid,
                                                    p_document text, p_cutoff timestamptz, p_source_revision bigint)
  returns text
language plpgsql security definer set search_path = '' as $$
declare
  digest text := encode(sha256(convert_to(p_document, 'UTF8')), 'hex');
  content text := p_document::jsonb #>> '{forecast,contentDigest}';
  event jsonb;
  problems text[];
  stamp text := to_char(now() at time zone 'utc', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"');
begin
  if shared.environment() is null then
    raise exception 'this database names no environment (roles.sql: QUANTLAY_ENVIRONMENT)'
      using errcode = 'object_not_in_prerequisite_state';
  end if;
  -- a pregame report is asked for again only when the forecast itself changed: its content digest (what it says,
  -- without ids, times or the books' lines) is new for this game. Replaces 0022's one request per 12 hours, which
  -- rewrote unchanged forecasts twice a day because every input carries its own cutoff.
  if p_checkpoint = 'pregame' and content is not null and exists (
       select from reports.research_inputs i
        where i.game_id = p_game_id and i.checkpoint = 'pregame'
          and i.document::jsonb #>> '{forecast,contentDigest}' = content) then
    return null;
  end if;
  insert into reports.research_inputs (sha256, game_id, checkpoint, forecast_id, document)
  values (digest, p_game_id, p_checkpoint, p_forecast_id, p_document) on conflict (sha256) do nothing;
  event := jsonb_build_object('object', 'QuantlayResearchReadyV1',
    'environment', shared.environment(), 'trigger', 'forecast-published',
    'gameId', p_game_id, 'checkpoint', p_checkpoint,
    'input', jsonb_build_object('path', reports.input_path(digest), 'sha256', digest),
    'cutoff', to_char(least(p_cutoff, now()) at time zone 'utc', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
    'requestedAt', stamp, 'sourceRevision', p_source_revision);
  event := event || jsonb_build_object('id', reports.request_id(event));
  problems := reports.request_problems(event);
  if cardinality(problems) > 0 then
    raise exception 'research request refused: %', array_to_string(problems, '; ') using errcode = 'check_violation';
  end if;
  insert into reports.research_requests (id, event) values (event ->> 'id', event) on conflict (id) do nothing;
  perform pg_notify('research_requests', jsonb_build_object('id', event ->> 'id')::text);
  return event ->> 'id';
end $$;
