-- 0023: a game report no longer needs a team's independent review.
--
-- 0012 turned a report away unless review.verdict was "passed" with at least two distinct review.taskIds: the ids of the
-- research tasks and of the independent reviewer's task, which only the research team (a planner, three researchers and
-- a reviewer) could supply. The report is written by one agent now (agent-harness quantlay-report-writer), which ends
-- with the tool call publish_report; there is no team to review it, and an invented task id would be worse than none.
-- The contract is otherwise the same: the same keys, sources, claims, coverage, presentation and size. A report that
-- still carries a review object is not refused for it, and nothing reads it.

create or replace function reports.report_problems(r jsonb, e jsonb) returns text[]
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
  if octet_length(r::text) > 480 * 1024 then p := p || 'Report too large: at most 480 KiB'::text; end if;
  return p;
end $$;
