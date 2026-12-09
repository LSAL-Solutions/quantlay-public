-- 0022: a research request's input path reads under the data URL again (no game report since the move to this database).
--
-- Before the backend, a request's input was a file of the sealed week, current_week/research-inputs/<sha256>.json, and
-- the research team read it at <dataUrl>/<input.path>. 0012 kept the path's shape, research_inputs/<sha256>, but the
-- data URL is PostgREST now and serves no such path: the team's read answered 404 (and its fallback, the retired
-- reports datastore, 410), so no report was written. The path is the view's query for the one input again, so
-- <dataUrl>/<input.path> returns it: research_inputs?sha256=eq.<sha256>&select=raw. The request's id is unchanged (it
-- never named the path); requests already sent stay sent, and the next pregame forecast asks again.

create or replace function reports.input_path(digest text) returns text
language sql immutable set search_path = '' as $$
  select 'research_inputs?sha256=eq.' || digest || '&select=raw'
$$;
comment on function reports.input_path(text) is
  'Where a research input reads under the data URL: the api view''s query for its one row.';

create or replace function reports.request_problems(e jsonb) returns text[]
language plpgsql stable set search_path = '' as $$
declare
  p text[] := '{}';
  environment text := shared.environment();
begin
  if jsonb_typeof(e) is distinct from 'object' then
    return array['the request is a QuantlayResearchReadyV1 object'];
  end if;
  if octet_length(e::text) > 16 * 1024 then p := p || 'Research event too large'::text; end if;
  if e ->> 'object' is distinct from 'QuantlayResearchReadyV1' or e ->> 'environment' is distinct from environment then
    p := p || format('Wrong research event/environment (this database serves %s)', coalesce(environment, 'none'));
  end if;
  if coalesce(e ->> 'gameId', '') !~ '^\d{4}_\d{2}_[A-Z]{2,3}_[A-Z]{2,3}$'
     or not coalesce(e ->> 'checkpoint' = any(array['pregame', 'q1', 'half', 'q3', 'q4', 'final']), false) then
    p := p || 'Invalid game/checkpoint'::text;
  end if;
  if coalesce(e #>> '{input,sha256}', '') !~ '^[a-f0-9]{64}$' then
    p := p || 'Invalid immutable input'::text;
  elsif e #>> '{input,path}' is distinct from reports.input_path(e #>> '{input,sha256}') then
    p := p || 'Input is not a frozen research input'::text;
  end if;
  if reports.time_of(e -> 'cutoff') is null or reports.time_of(e -> 'requestedAt') is null then
    p := p || 'Missing source cutoff'::text;
  elsif reports.time_of(e -> 'cutoff') > reports.time_of(e -> 'requestedAt') then
    p := p || 'Cutoff is after request time'::text;
  end if;
  if not reports.whole(e -> 'sourceRevision') or (e ->> 'sourceRevision')::numeric < 0 then
    p := p || 'Invalid source revision'::text;
  end if;
  if e ->> 'id' is distinct from reports.request_id(e) then p := p || 'Research identity mismatch'::text; end if;
  return p;
end $$;

create or replace function reports.request_research(p_game_id text, p_checkpoint text, p_forecast_id uuid,
                                                    p_document text, p_cutoff timestamptz, p_source_revision bigint)
  returns text
language plpgsql security definer set search_path = '' as $$
declare
  digest text := encode(sha256(convert_to(p_document, 'UTF8')), 'hex');
  event jsonb;
  problems text[];
  stamp text := to_char(now() at time zone 'utc', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"');
begin
  if shared.environment() is null then
    raise exception 'this database names no environment (roles.sql: QUANTLAY_ENVIRONMENT)'
      using errcode = 'object_not_in_prerequisite_state';
  end if;
  if p_checkpoint = 'pregame' and exists (
       select from reports.research_inputs i
        where i.game_id = p_game_id and i.checkpoint = 'pregame' and i.created_at > now() - interval '12 hours'
          and i.sha256 <> digest) then
    return null;   -- PREGAME_REPORT_EVERY: 12 hours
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
