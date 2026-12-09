-- The game reports (domain model §1 Report; moved from the reports datastore, quantlay-infra
-- apps/quantlay-reports/base/sql/0001_game_reports.sql, whose contract checks are carried over unchanged) and how a
-- report is asked for.
--
-- reports    the reports, the research inputs they're written from, and the requests waiting to go out: private
-- writer     publish_game_report, the one thing the agent server's role (report_writer) may run
-- api        report_editions and report_articles, as the Report tab read them; research_inputs, as the team reads them
--
-- One change to the request contract: a request's input is a frozen research input in this database
-- (research_inputs/<sha256>: the forecast, the game and its lines as they stood at the cutoff), not a file of a sealed
-- week. The forecast worker freezes it and queues the request in the forecast's own transaction
-- (reports.request_research); the dispatcher hands requests to the agent server (POST /events, game.ready).
--
-- A report is published once per ready request (its id): a request the team answers twice keeps the first. Which
-- edition a checkpoint shows is the newest by source: the highest source revision, then the latest request, so a
-- late answer to an older request never replaces a newer one. Every insert is announced on the game's Realtime
-- topic (reports:<gameId>, event "edition"), which the app listens on.

create schema reports;
create schema writer;
revoke all on schema reports, writer from public;
alter default privileges in schema reports revoke execute on functions from public;
alter default privileges in schema writer revoke execute on functions from public;
alter default privileges in schema api revoke execute on functions from public;

create table reports.game_reports (
  id bigint generated always as identity primary key,
  report_id text not null unique,               -- the ready request's id: one report per request
  game_id text not null check (game_id ~ '^\d{4}_\d{2}_[A-Z]{2,3}_[A-Z]{2,3}$'),
  season smallint generated always as (split_part(game_id, '_', 1)::smallint) stored,
  week smallint generated always as (split_part(game_id, '_', 2)::smallint) stored,
  checkpoint text not null check (checkpoint in ('pregame', 'q1', 'half', 'q3', 'q4', 'final')),
  cutoff text not null,                         -- as the request has it: the app compares the strings
  cutoff_at timestamptz not null,
  input_sha256 text not null check (input_sha256 ~ '^[a-f0-9]{64}$'),
  source_revision bigint not null check (source_revision >= 0),
  requested_at text not null,
  requested_at_ts timestamptz not null,
  status text not null check (status in ('ready', 'limited')),
  headline text not null,
  document text not null,                       -- the article's JSON, exactly as served
  sha256 text not null check (sha256 ~ '^[a-f0-9]{64}$'),  -- of the document's UTF-8 bytes
  provenance jsonb not null default '{}',
  published_at timestamptz not null default now()
);
create index game_reports_editions on reports.game_reports
  (game_id, checkpoint, source_revision desc, requested_at_ts desc, published_at desc);

-- ---- the contract's checks (deploy/data/research-contract.mjs and research-presentation.mjs, ported) ----

create function reports.text_ok(value jsonb, max integer default 12000) returns boolean
language sql immutable set search_path = '' as $$
  select coalesce(jsonb_typeof(value) = 'string' and (value #>> '{}') ~ '\S'
                  and char_length(value #>> '{}') <= max, false)
$$;

create function reports.time_of(value jsonb) returns timestamptz
language plpgsql stable set search_path = '' as $$
begin
  if jsonb_typeof(value) is distinct from 'string' or (value #>> '{}') !~ '(Z|[+-]\d\d:\d\d)$' then
    return null;
  end if;
  return (value #>> '{}')::timestamptz;
exception when others then
  return null;
end $$;

create function reports.https_ok(value jsonb, max integer default 2048) returns boolean
language sql immutable set search_path = '' as $$
  -- a public https link: no credentials before the host, no spaces
  select coalesce(jsonb_typeof(value) = 'string' and char_length(value #>> '{}') <= max
                  and (value #>> '{}') ~ '^https://[^/?#@[:space:]]+([/?#][^[:space:]]*)?$', false)
$$;

create function reports.whole(value jsonb) returns boolean
language sql immutable set search_path = '' as $$
  select coalesce(jsonb_typeof(value) = 'number' and (value #>> '{}')::numeric = trunc((value #>> '{}')::numeric), false)
$$;

create function reports.only_keys(value jsonb, allowed text[]) returns boolean
language sql immutable set search_path = '' as $$
  select coalesce(jsonb_typeof(value) = 'object'
                  and not exists (select from jsonb_object_keys(value) k where not k = any(allowed)), false)
$$;

create function reports.items(value jsonb) returns setof jsonb
language sql immutable set search_path = '' as $$
  select e from jsonb_array_elements(case when jsonb_typeof(value) = 'array' then value else '[]' end) e
$$;

create function reports.count_of(value jsonb) returns integer
language sql immutable set search_path = '' as $$
  select case when jsonb_typeof(value) = 'array' then jsonb_array_length(value) else -1 end
$$;

create function reports.refs_ok(value jsonb, known text[]) returns boolean
language sql immutable set search_path = '' as $$
  -- a non-empty list of ids, each one of `known`
  select coalesce(jsonb_typeof(value) = 'array' and jsonb_array_length(value) > 0
                  and not exists (select from jsonb_array_elements(value) e
                                   where jsonb_typeof(e) <> 'string' or not ((e #>> '{}') = any(known))), false)
$$;

create function reports.unique_ok(value text[]) returns boolean
language sql immutable set search_path = '' as $$
  select array_position(value, null) is null and (select count(distinct x) = count(*) from unnest(value) x)
$$;

create function reports.safe_path(value text) returns boolean
language sql immutable set search_path = '' as $$
  select coalesce(value ~ '^[a-zA-Z0-9_./-]+$'
                  and not exists (select from unnest(string_to_array(value, '/')) part
                                   where part = '' or left(part, 1) = '.'), false)
$$;

create function reports.request_id(e jsonb) returns text
language sql immutable set search_path = '' as $$
  -- research-contract.mjs eventId: the sha256 of JSON.stringify([1, environment, gameId, checkpoint, input.sha256])
  select encode(sha256(convert_to('[1,' || to_json(e ->> 'environment')::text || ',' || to_json(e ->> 'gameId')::text
                                  || ',' || to_json(e ->> 'checkpoint')::text || ','
                                  || to_json(e #>> '{input,sha256}')::text || ']', 'UTF8')), 'hex')
$$;

create function reports.request_problems(e jsonb) returns text[]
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
  if coalesce(e #>> '{input,sha256}', '') !~ '^[a-f0-9]{64}$' or not reports.safe_path(e #>> '{input,path}') then
    p := p || 'Invalid immutable input'::text;
  elsif left(e #>> '{input,path}', 16) <> 'research_inputs/' then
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

create function reports.presentation_problems(pr jsonb, sources jsonb, claims text[], section_count integer)
returns text[]
language plpgsql stable set search_path = '' as $$
declare
  p text[] := '{}';
  visual_ids text[] := '{}';
  x jsonb;
  c jsonb;
  v jsonb;
  m jsonb;
  source jsonb;
  search jsonb;
  kinds text[];
  found integer;
  i integer := 0;
begin
  if not reports.only_keys(pr, array['layout', 'focus', 'insights', 'charts', 'chartsUnavailableReason', 'media',
                                     'mediaSearch']) then
    return array['Unknown presentation field (presentation has layout, focus, insights, charts, '
                 'chartsUnavailableReason, media, mediaSearch)'];
  end if;
  if not coalesce(pr ->> 'layout' = any(array['matchup', 'game_flow', 'turning_point']), false) then
    p := p || 'Unknown editorial layout'::text;
  end if;
  -- the focus and two to four insights: {title, text, claimIds}
  for x in select pr -> 'focus' union all select e from reports.items(pr -> 'insights') e loop
    if not reports.only_keys(x, array['title', 'text', 'claimIds']) then
      p := p || 'Unknown presentation field (an insight has title, text, claimIds)'::text;
    elsif not (reports.text_ok(x -> 'title', 100) and reports.text_ok(x -> 'text', 600)
               and reports.refs_ok(x -> 'claimIds', claims)) then
      p := p || format('Unbound visual takeaway: %s', left(coalesce(x ->> 'title', '(untitled)'), 80));
    end if;
  end loop;
  if reports.count_of(pr -> 'insights') not between 2 and 4 then
    p := p || 'Need two to four key matchups or moments'::text;
  end if;
  if reports.count_of(pr -> 'charts') not between 0 and 2 then
    p := p || 'At most two readable charts'::text;
  elsif reports.count_of(pr -> 'charts') = 0 then
    if not reports.text_ok(pr -> 'chartsUnavailableReason', 600) then
      p := p || 'Explain unavailable chart evidence'::text;
    end if;
  elsif coalesce(jsonb_typeof(pr -> 'chartsUnavailableReason'), 'null') <> 'null' then
    p := p || 'Charts cannot also be unavailable'::text;
  end if;
  for c in select e from reports.items(pr -> 'charts') e loop
    if not reports.only_keys(c, array['id', 'kind', 'afterSection', 'title', 'takeaway', 'claimIds', 'measure',
                                      'metric', 'unit', 'scope', 'max', 'points']) then
      p := p || 'Unknown presentation field (a chart has id, kind, afterSection, title, takeaway, claimIds, '
                'measure, metric, unit, scope, max, points)'::text;
      continue;
    end if;
    if not reports.text_ok(c -> 'id', 100) or (c ->> 'id') = any(visual_ids) then
      p := p || 'Duplicate or missing visual ID'::text;
    end if;
    visual_ids := visual_ids || (c ->> 'id');
    if not reports.whole(c -> 'afterSection') or (c ->> 'afterSection')::numeric not between -1 and section_count - 1 then
      p := p || format('Invalid visual placement: chart %s', c ->> 'id');
    end if;
    if not coalesce(c ->> 'kind' = any(array['comparison', 'sequence']), false) then
      p := p || format('Unknown chart kind: chart %s', c ->> 'id');
    end if;
    if not coalesce(c ->> 'measure' = any(array['observed', 'model', 'market']), false) then
      p := p || format('Unknown chart evidence type: chart %s', c ->> 'id');
    end if;
    if not (reports.text_ok(c -> 'title', 180) and reports.text_ok(c -> 'takeaway', 600)
            and reports.refs_ok(c -> 'claimIds', claims)) then
      p := p || format('Unbound chart takeaway: chart %s', c ->> 'id');
    end if;
    if not (reports.text_ok(c -> 'metric', 100) and reports.text_ok(c -> 'scope', 600)) then
      p := p || format('Chart needs a metric and sample scope: chart %s', c ->> 'id');
    end if;
    if not coalesce(c ->> 'unit' = any(array['percent', 'count', 'yards', 'points', 'seconds']), false) then
      p := p || format('Unknown chart unit: chart %s', c ->> 'id');
    end if;
    if jsonb_typeof(c -> 'max') is distinct from 'number' or (c ->> 'max')::numeric <= 0
       or (c ->> 'unit' = 'percent' and (c ->> 'max')::numeric <> 100) then
      p := p || format('Invalid chart domain: chart %s', c ->> 'id');
      continue;
    end if;
    if reports.count_of(c -> 'points') not between 2 and 8 then
      p := p || format('Chart needs two to eight values: chart %s', c ->> 'id');
    elsif not reports.unique_ok(array(select e ->> 'label' from reports.items(c -> 'points') e)) then
      p := p || format('Duplicate chart categories: chart %s', c ->> 'id');
    end if;
    for v in select e from reports.items(c -> 'points') e loop
      if not reports.only_keys(v, array['label', 'value', 'claimIds'])
         or not reports.text_ok(v -> 'label', 100) or jsonb_typeof(v -> 'value') is distinct from 'number'
         or (v ->> 'value')::numeric not between 0 and (c ->> 'max')::numeric
         or not reports.refs_ok(v -> 'claimIds', claims) then
        p := p || format('Invalid or unbound chart value: chart %s, %s', c ->> 'id', left(coalesce(v ->> 'label', '?'), 60));
      end if;
    end loop;
  end loop;
  if reports.count_of(pr -> 'media') not between 0 and 5 then
    p := p || 'Too many media items'::text;
  end if;
  for m in select e from reports.items(pr -> 'media') e loop
    i := i + 1;
    if not reports.only_keys(m, array['id', 'type', 'afterSection', 'title', 'sourceId', 'relevance', 'imageUrl', 'alt',
                                      'caption', 'credit', 'rights']) then
      p := p || 'Unknown presentation field (a media card has id, type, afterSection, title, sourceId, relevance, '
                'imageUrl, alt, caption, credit, rights)'::text;
      continue;
    end if;
    if not reports.text_ok(m -> 'id', 100) or (m ->> 'id') = any(visual_ids) then
      p := p || 'Duplicate or missing visual ID'::text;
    end if;
    visual_ids := visual_ids || (m ->> 'id');
    if not reports.whole(m -> 'afterSection') or (m ->> 'afterSection')::numeric not between -1 and section_count - 1 then
      p := p || format('Invalid visual placement: media %s', m ->> 'id');
    end if;
    if not (coalesce(m ->> 'type' = any(array['video', 'image']), false) and reports.text_ok(m -> 'title', 180)
            and reports.text_ok(m -> 'relevance', 600)) then
      p := p || format('Invalid media card: media %s', m ->> 'id');
    end if;
    source := (select s from reports.items(sources) s where s ->> 'id' = m ->> 'sourceId' limit 1);
    if source ->> 'kind' is distinct from 'web' then
      p := p || format('Media must bind to an admitted web source: media %s', m ->> 'id');
    elsif not reports.https_ok(source -> 'url') then
      p := p || format('Media requires public HTTPS: media %s', m ->> 'id');
    end if;
    if m ->> 'type' = 'image' then
      if not reports.https_ok(m -> 'imageUrl') then
        p := p || format('Media requires public HTTPS: media %s', m ->> 'id');
      end if;
      if not (reports.text_ok(m -> 'alt', 300) and reports.text_ok(m -> 'caption', 600)
              and reports.text_ok(m -> 'credit', 200)) then
        p := p || format('Image description and credit required: media %s', m ->> 'id');
      end if;
      if not reports.only_keys(m -> 'rights', array['basis', 'url'])
         or not coalesce(m #>> '{rights,basis}' = any(array['owned', 'licensed', 'public_domain', 'permission']), false) then
        p := p || format('Image permission required: media %s', m ->> 'id');
      elsif not reports.https_ok(m #> '{rights,url}') then
        p := p || format('Media requires public HTTPS: media %s', m ->> 'id');
      end if;
    elsif m ?| array['imageUrl', 'alt', 'caption', 'credit', 'rights'] then
      p := p || format('Video is a source link, not an unverified embed: media %s', m ->> 'id');
    end if;
  end loop;
  if not reports.only_keys(pr -> 'mediaSearch', array['videos', 'images']) then
    p := p || 'Unknown presentation field (mediaSearch has videos, images)'::text;
  else
    foreach kinds slice 1 in array array[array['video', 'videos', '3'], array['image', 'images', '2']] loop
      found := (select count(*) from reports.items(pr -> 'media') e where e ->> 'type' = kinds[1]);
      search := pr -> 'mediaSearch' -> kinds[2];
      if found > kinds[3]::integer or not reports.only_keys(search, array['status', 'note'])
         or not coalesce(search ->> 'status' = any(array['found', 'unavailable']), false)
         or not reports.text_ok(search -> 'note', 600)
         or (search ->> 'status' = 'found') <> (found > 0) then
        p := p || format('Media search outcome must match admitted links: %s', kinds[2]);
      end if;
    end loop;
  end if;
  return p;
end $$;

create function reports.report_problems(r jsonb, e jsonb) returns text[]
language plpgsql stable set search_path = '' as $$
declare
  p text[] := '{}';
  key text;
  x jsonb;
  s jsonb;
  area text;
  areas text[] := array['overview', 'teams', 'players', 'flow', 'props', 'market', 'matchups', 'coaching', 'history',
                        'availability'];
  missing text[];
  cutoff timestamptz := reports.time_of(e -> 'cutoff');
  source_ids text[];
  claim_ids text[];
  i integer := 0;
begin
  if jsonb_typeof(r) is distinct from 'object' or r ->> 'object' is distinct from 'QuantlayResearchReportV2' then
    return array['Unknown report contract: the answer is one QuantlayResearchReportV2 JSON object'];
  end if;
  foreach key in array array['gameId', 'checkpoint', 'cutoff'] loop
    if (r -> key) is distinct from (e -> key) then
      p := p || format('Wrong report %s: the request''s is %s', key, coalesce(e ->> key, 'none'));
    end if;
  end loop;
  if (r -> 'inputSha256') is distinct from (e #> '{input,sha256}') or (r -> 'sourceRevision') is distinct from (e -> 'sourceRevision') then
    p := p || format('Wrong report snapshot: inputSha256 is %s and sourceRevision %s', e #>> '{input,sha256}',
                     e ->> 'sourceRevision');
  end if;
  if not coalesce(r ->> 'status' = any(array['ready', 'limited']), false) then
    p := p || 'Report is not publishable: status is ready or limited'::text;
  end if;
  if not (reports.text_ok(r -> 'headline', 180) and reports.text_ok(r -> 'dek', 800)) then
    p := p || 'Missing headline/dek (headline at most 180 characters, dek 800)'::text;
  end if;
  if jsonb_typeof(r -> 'limitations') is distinct from 'array'
     or exists (select from reports.items(r -> 'limitations') l where not reports.text_ok(l, 1600)) then
    p := p || 'Invalid limitations: a list of texts, each at most 1600 characters'::text;
  end if;
  missing := array(select a from unnest(areas) a
                    where not (coalesce(r #>> array['coverage', a, 'status'] = any(array['covered', 'unavailable',
                                                                                         'not_applicable']), false)
                               and reports.text_ok(r #> array['coverage', a, 'note'], 1600)));
  if cardinality(missing) > 0 then
    p := p || format('Incomplete standalone report coverage: %s', array_to_string(missing, ', '));
  elsif exists (select from unnest(areas) a where r #>> array['coverage', a, 'status'] = 'unavailable')
        and ((r ->> 'status') is distinct from 'limited' or reports.count_of(r -> 'limitations') < 1) then
    p := p || 'Missing evidence needs a visible limitation: status limited, with a limitation'::text;
  end if;
  -- sources
  source_ids := array(select s0 ->> 'id' from reports.items(r -> 'sources') s0);
  if reports.count_of(r -> 'sources') not between 1 and 150 then
    p := p || 'Sources required: 1 to 150'::text;
  elsif not reports.unique_ok(source_ids) then
    p := p || 'Duplicate source IDs'::text;
  end if;
  for s in select e0 from reports.items(r -> 'sources') e0 loop
    if not (reports.text_ok(s -> 'id', 100) and reports.text_ok(s -> 'title', 500)) then
      p := p || format('Invalid source identity: %s', left(coalesce(s ->> 'id', '?'), 60));
      continue;
    end if;
    if not coalesce(s ->> 'kind' = any(array['published', 'observed', 'model', 'market', 'web']), false) then
      p := p || format('Unknown source kind: %s', s ->> 'id');
    end if;
    if reports.time_of(s -> 'availableAt') is null or cutoff is null or reports.time_of(s -> 'availableAt') > cutoff then
      p := p || format('Source arrived after cutoff: %s', s ->> 'id');
    end if;
    if not reports.https_ok(s -> 'url', 100000) then
      p := p || format('Invalid public source URL: %s', s ->> 'id');
    end if;
    if s ->> 'kind' = 'web' and not (reports.time_of(s -> 'retrievedAt') is not null
                                     and reports.text_ok(s -> 'publisher', 150)) then
      p := p || format('Web provenance required: %s', s ->> 'id');
    end if;
  end loop;
  -- claims
  claim_ids := array(select c0 ->> 'id' from reports.items(r -> 'claims') c0);
  if reports.count_of(r -> 'claims') not between 1 and 300 then
    p := p || 'Claims required: 1 to 300'::text;
  elsif not reports.unique_ok(claim_ids) then
    p := p || 'Duplicate claim IDs'::text;
  end if;
  for x in select c0 from reports.items(r -> 'claims') c0 loop
    if not (reports.text_ok(x -> 'id', 100) and reports.text_ok(x -> 'text', 2000)) then
      p := p || format('Invalid claim: %s', left(coalesce(x ->> 'id', '?'), 60));
      continue;
    end if;
    if not coalesce(x ->> 'kind' = any(array['fact', 'estimate', 'interpretation', 'hypothesis']), false) then
      p := p || format('Invalid claim kind: %s', x ->> 'id');
    end if;
    if not reports.refs_ok(x -> 'sourceIds', source_ids) then
      p := p || format('Unbound claim: %s', x ->> 'id');
    end if;
  end loop;
  if not reports.refs_ok(r -> 'leadClaimIds', claim_ids) then
    p := p || 'Headline/dek must bind to claims: leadClaimIds'::text;
  end if;
  -- sections
  if reports.count_of(r -> 'sections') not between 3 and 24 then
    p := p || 'Article sections required: 3 to 24'::text;
  end if;
  for x in select s0 from reports.items(r -> 'sections') s0 loop
    i := i + 1;
    if not (reports.text_ok(x -> 'heading', 180) and reports.count_of(x -> 'paragraphs') > 0) then
      p := p || format('Empty section: %s', i);
      continue;
    end if;
    if exists (select from reports.items(x -> 'paragraphs') para
                where not (reports.text_ok(para -> 'text') and reports.refs_ok(para -> 'claimIds', claim_ids))) then
      p := p || format('Unbound paragraph: section %s', i);
    end if;
  end loop;
  p := p || reports.presentation_problems(r -> 'presentation', r -> 'sources', claim_ids,
                                          greatest(reports.count_of(r -> 'sections'), 0));
  if not (coalesce(r #>> '{review,verdict}' = 'passed', false) and reports.count_of(r #> '{review,taskIds}') >= 2
          and reports.unique_ok(array(select t #>> '{}' from reports.items(r #> '{review,taskIds}') t))
          and not exists (select from reports.items(r #> '{review,taskIds}') t where not reports.text_ok(t, 200))) then
    p := p || 'Independent review required: review.verdict passed, with at least two distinct taskIds'::text;
  end if;
  if octet_length(r::text) > 480 * 1024 then p := p || 'Report too large: at most 480 KiB'::text; end if;
  return p;
end $$;

-- ---- publishing ----

create function writer.publish_game_report(answer jsonb, request jsonb, provenance jsonb default '{}')
returns jsonb
language plpgsql security definer set search_path = '' as $$
-- Publish the team's report for a ready request, once. Refuses a request this database doesn't serve (PB500) and a
-- report that breaks its contract (PB400, every problem named, so the team can fix its answer); returns
-- {status: published | duplicate, reportId, sha256}.
declare
  problems text[];
  document text;
  digest text;
  queued jsonb;
  kept reports.game_reports;
begin
  problems := reports.request_problems(request);
  if cardinality(problems) > 0 then
    raise exception using errcode = 'PB500', message = 'The request is not a ready game here: '
                                                       || array_to_string(problems, '; ');
  end if;
  -- The request is the one this database queued, not the caller's copy of it (the team reads untrusted pages).
  select q.event into queued from reports.research_requests q where q.id = request ->> 'id';
  if queued is null or not queued <@ request then
    raise exception using errcode = 'PB500', message = 'The request is not one this database queued';
  end if;
  request := queued;
  problems := reports.report_problems(answer, request);
  if cardinality(problems) > 0 then
    raise exception using errcode = 'PB400', message = 'The report breaks its contract: '
                                                       || array_to_string(problems[1:25], '; ');
  end if;
  document := (answer || jsonb_build_object(
    'generatedAt', to_char(now() at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
    'writer', 'the Desk',
    'reportId', request ->> 'id',
    'provenance', jsonb_strip_nulls(jsonb_build_object('threadId', provenance ->> 'threadId',
                                                       'runId', provenance ->> 'runId',
                                                       'agent', provenance ->> 'agent'))))::text;
  digest := encode(sha256(convert_to(document, 'UTF8')), 'hex');
  insert into reports.game_reports (report_id, game_id, checkpoint, cutoff, cutoff_at, input_sha256, source_revision,
                                    requested_at, requested_at_ts, status, headline, document, sha256, provenance)
  values (request ->> 'id', request ->> 'gameId', request ->> 'checkpoint', request ->> 'cutoff',
          reports.time_of(request -> 'cutoff'), request #>> '{input,sha256}', (request ->> 'sourceRevision')::bigint,
          request ->> 'requestedAt', reports.time_of(request -> 'requestedAt'), answer ->> 'status',
          answer ->> 'headline', document, digest, coalesce(provenance, '{}'))
  on conflict (report_id) do nothing
  returning * into kept;
  if kept.id is null then
    select * into kept from reports.game_reports where report_id = request ->> 'id';
    return jsonb_build_object('status', 'duplicate', 'reportId', kept.report_id, 'sha256', kept.sha256);
  end if;
  return jsonb_build_object('status', 'published', 'reportId', kept.report_id, 'sha256', kept.sha256);
end $$;

revoke all on function writer.publish_game_report(jsonb, jsonb, jsonb) from public;
grant usage on schema writer to report_writer;
grant execute on function writer.publish_game_report(jsonb, jsonb, jsonb) to report_writer;

-- Each edition, announced on the game's topic: the app refetches what it shows. A database without Realtime's
-- schema yet (its first start) still publishes; realtime.send itself never fails the insert.
create function reports.announce() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if to_regprocedure('realtime.send(jsonb, text, text, boolean)') is not null then
    perform realtime.send(jsonb_build_object('gameId', new.game_id, 'checkpoint', new.checkpoint,
                                             'sha256', new.sha256, 'sourceRevision', new.source_revision,
                                             'requestedAt', new.requested_at),
                          'edition', 'reports:' || new.game_id, false);
  end if;
  return null;
end $$;
create trigger announce after insert on reports.game_reports for each row execute function reports.announce();

-- ---- what the app reads (PostgREST serves api) ----

create view api.report_editions as
  select distinct on (game_id, checkpoint)
         game_id, season, week, checkpoint, report_id, sha256, cutoff, input_sha256, source_revision, requested_at,
         status, headline, published_at
    from reports.game_reports
   order by game_id, checkpoint, source_revision desc, requested_at_ts desc, published_at desc;
comment on view api.report_editions is 'The edition each game checkpoint shows: the newest by source.';

create view api.report_articles as
  select game_id, checkpoint, report_id, sha256, document from reports.game_reports;
comment on view api.report_articles is 'Every published article''s JSON, by its sha256.';

grant usage on schema api to anon, authenticated;
grant select on api.report_editions, api.report_articles to anon, authenticated;


-- ---- the research inputs and the requests (new here) ----

create table reports.research_inputs (
  sha256 text primary key check (sha256 ~ '^[a-f0-9]{64}$'),   -- of the document's UTF-8 bytes
  game_id text not null references league.games,
  checkpoint text not null check (checkpoint in ('pregame', 'q1', 'half', 'q3', 'q4', 'final')),
  forecast_id uuid references forecasting.forecasts,
  document text not null,
  created_at timestamptz not null default now()
);
create index research_inputs_game on reports.research_inputs (game_id, checkpoint);
create index research_inputs_forecast on reports.research_inputs (forecast_id);

create table reports.research_requests (
  id text primary key check (id ~ '^[a-f0-9]{64}$'),              -- the request's id (reports.request_id)
  event jsonb not null,
  status text not null default 'pending' check (status in ('pending', 'sent')),
  attempts integer not null default 0,
  next_at timestamptz not null default now(),
  sent_at timestamptz,
  last_error text,
  created_at timestamptz not null default now()
);
create index research_requests_pending on reports.research_requests (next_at) where status = 'pending';

-- Freeze a research input and queue the ready request for it: one transaction with the forecast it came from.
-- Returns the request's id; asking twice for the same input is the same request. A game's pregame report is asked
-- for at most once in PREGAME_REPORT_EVERY (the engine may re-forecast a game many times before kickoff): null then.
create function reports.request_research(p_game_id text, p_checkpoint text, p_forecast_id uuid, p_document text,
                                         p_cutoff timestamptz, p_source_revision bigint) returns text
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
    'input', jsonb_build_object('path', 'research_inputs/' || digest, 'sha256', digest),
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

-- The dispatcher's side: the next pending request (leased by a short delay), and its outcome.
create function reports.next_research_request() returns jsonb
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
  return jsonb_build_object('id', r.id, 'event', r.event, 'attempts', r.attempts + 1);
end $$;

create function reports.research_request_sent(p_id text) returns void
language sql security definer set search_path = '' as $$
  update reports.research_requests set status = 'sent', sent_at = now(), last_error = null where id = p_id
$$;

create function reports.research_request_failed(p_id text, p_error text) returns void
language sql security definer set search_path = '' as $$
  update reports.research_requests
     set last_error = left(p_error, 300), next_at = now() + least(interval '1 hour', interval '30 seconds' * attempts * attempts)
   where id = p_id
$$;

create function reports.next_research_wake() returns timestamptz
language sql stable security definer set search_path = '' as $$
  select min(next_at) from reports.research_requests where status = 'pending'
$$;

-- `raw` is the exact text the sha256 names (the reader checks it); `document` the same, as JSON.
create view api.research_inputs as
  select sha256, game_id, checkpoint, forecast_id, document as raw, document::jsonb as document, created_at
    from reports.research_inputs;
comment on view api.research_inputs is 'The frozen inputs the research team writes a report from, by sha256.';
grant select on api.research_inputs to anon, authenticated;

revoke all on function reports.request_research(text, text, uuid, text, timestamptz, bigint), reports.next_research_request(),
  reports.research_request_sent(text), reports.research_request_failed(text, text), reports.next_research_wake() from public;
grant usage on schema reports to forecast_worker;
grant execute on function reports.request_research(text, text, uuid, text, timestamptz, bigint),
  reports.next_research_request(), reports.research_request_sent(text), reports.research_request_failed(text, text),
  reports.next_research_wake() to forecast_worker;

-- ---- a report's forecast keeps its detail ----

-- A live forecast's distributions, readouts and insights go when it is replaced (0010), except one a research input
-- names: the team reads them (dataUrl) after the next play has replaced it.
create or replace function forecasting.drop_live_detail() returns trigger
language plpgsql security definer set search_path = '' as $$
declare slot text;
begin
  if exists (select from reports.research_inputs where forecast_id = new.forecast_id) then
    return null;
  end if;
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
