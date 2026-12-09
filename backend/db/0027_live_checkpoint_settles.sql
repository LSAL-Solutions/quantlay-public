-- 0027: a live checkpoint is asked for once: by the newest state that closed it, after it has settled.
--
-- Written as 0024 before 0025 (a request expires) and 0026 (a pregame report only on a real change) landed. It is
-- numbered after them because lab and prod have both applied: the runner takes a migration not yet applied whatever its
-- number, and 0024's function, which says "at most once in 12 hours" for a pregame report, would have replaced 0026's
-- and brought back the rewrites 0026 removed. This function is 0026's with the live checkpoint's settle added.
--
-- ESPN closes a halftime twice. Its status turns to halftime while the play feed is still a play short (the state
-- reads halftime with 0:08 on the clock), and the end-of-half row lands a poll later. Each of those states published a
-- forecast, each forecast froze its own research input (0012: the input names the forecast and the state), and each
-- input was a request of its own: its own ready event, its own report run. On 2026-10-18 prod asked for NYJ_NE's half
-- at revisions 197 and 198 nine seconds apart, and ARI_LA's at 173 and 174 eight seconds apart; lab did the same. With
-- one writer per environment and about an hour a report, each repeat holds every later report back an hour.
--
-- A live checkpoint's request now waits SETTLE (90 seconds) before the dispatcher may send it. A newer state closing
-- the same checkpoint of the same game in that time takes its place: the older request is superseded (superseded_by
-- names the one that replaced it) and never sent. Only the same checkpoint: a game's earlier checkpoint still waiting
-- (q1 when the half arrives) is left alone. A request already sent stays sent; its run is the agent server's. Pregame
-- requests go out at once, as before, and are asked for on a real change only (0026).

alter table reports.research_requests
  drop constraint research_requests_status_check,
  add constraint research_requests_status_check check (status in ('pending', 'sent', 'superseded')),
  add column superseded_by text;
comment on column reports.research_requests.superseded_by is
  'The request that took this one''s place: a newer state closed the same live checkpoint before this one went out.';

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
  settle constant interval := interval '90 seconds';   -- SETTLE
  newest text;
begin
  if shared.environment() is null then
    raise exception 'this database names no environment (roles.sql: QUANTLAY_ENVIRONMENT)'
      using errcode = 'object_not_in_prerequisite_state';
  end if;
  -- a pregame report is asked for again only when the forecast itself changed (0026): its content digest is new for this
  -- game. A live checkpoint is not held back here; it settles below.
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
  insert into reports.research_requests (id, event, next_at)
  values (event ->> 'id', event, case when p_checkpoint = 'pregame' then now() else now() + settle end)
  on conflict (id) do nothing;
  if p_checkpoint <> 'pregame' then
    -- Of this checkpoint's requests still waiting, the newest state's goes out (the highest revision, then the
    -- latest asked); the rest are superseded by it. One the dispatcher has claimed (attempts > 0) is not: it stays
    -- `pending` while its event is sent outside the claim's transaction, and research_request_sent would mark it sent
    -- over a `superseded`, with its event delivered and the newer state's delivered after it.
    select q.id into newest from reports.research_requests q
     where q.status = 'pending' and q.event ->> 'gameId' = p_game_id and q.event ->> 'checkpoint' = p_checkpoint
     order by (q.event ->> 'sourceRevision')::bigint desc, q.created_at desc, q.id desc
     limit 1;
    update reports.research_requests q set status = 'superseded', superseded_by = newest
     where q.status = 'pending' and q.id <> newest and q.attempts = 0
       and q.event ->> 'gameId' = p_game_id and q.event ->> 'checkpoint' = p_checkpoint;
  end if;
  perform pg_notify('research_requests', jsonb_build_object('id', event ->> 'id')::text);
  return event ->> 'id';
end $$;
