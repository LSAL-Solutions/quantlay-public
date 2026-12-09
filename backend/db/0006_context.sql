-- Weather and news (docs/backend/domain-model.md §1 WeatherReading, NewsItem; §8).
--
-- A weather reading is one Open-Meteo answer for a game: the day's low, high and light, and the hours around
-- kickoff, in the units the app shows (°F, mph). A news item is a source's story, revised in place when the
-- source changes it; its revision only rises.

create table league.weather_readings (
  reading_id uuid primary key check (uuid_extract_version(reading_id) = 7),
  game_id text not null references league.games,
  issued_at timestamptz not null,
  source text not null default 'open_meteo' check (source ~ '^[a-z][a-z0-9_]*$'),
  low_f real not null,
  high_f real not null,
  day_code smallint not null check (day_code between 0 and 99),   -- WMO weather code
  sunrise_at timestamptz,
  sunset_at timestamptz,
  unique (game_id, issued_at),
  check (low_f <= high_f)
);
create index weather_readings_game on league.weather_readings (game_id, issued_at desc);

create table league.weather_hours (
  reading_id uuid not null references league.weather_readings on delete cascade,
  hour_at timestamptz not null,
  temperature_f real not null,
  weather_code smallint not null check (weather_code between 0 and 99),
  wind_mph real not null check (wind_mph >= 0),
  gust_mph real check (gust_mph >= 0),
  wind_direction_deg smallint check (wind_direction_deg between 0 and 360),
  is_day boolean not null,
  precipitation_mm real not null check (precipitation_mm >= 0),
  cloud_cover_pct smallint check (cloud_cover_pct between 0 and 100),
  humidity_pct smallint check (humidity_pct between 0 and 100),
  primary key (reading_id, hour_at)
);

create trigger written_once before update on league.weather_readings for each row execute function shared.refuse_update();
create trigger written_once before update on league.weather_hours for each row execute function shared.refuse_update();

create function league.announce_weather() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform shared.broadcast('game:' || new.game_id, 'weather', jsonb_build_object('game_id', new.game_id));
  return null;
end $$;
create trigger announce after insert on league.weather_readings for each row execute function league.announce_weather();

-- What a source says a story is: the app's report kinds (live_feed.dart LiveReport.kinds). A source that doesn't
-- say leaves it a report; a headline is never sorted into a subject on its wording.
create table league.news_items (
  news_id text primary key check (news_id ~ '^[a-z]+-[A-Za-z0-9._-]+$'),   -- espn-41234567
  development_id text check (development_id ~ '\S'),   -- the story it continues, when the source says
  revision smallint not null default 1 check (revision >= 1),
  title text not null check (title ~ '\S'),
  summary text not null default '',
  publisher text not null check (publisher ~ '\S'),
  url text not null check (url ~ '^https://[^/?#@[:space:]]+([/?#][^[:space:]]*)?$'),
  kind text not null default 'report' check (kind in ('report', 'availability', 'conditions', 'market', 'forecast', 'status')),
  association text not null default 'unresolved' check (association in ('exact', 'league', 'unresolved')),
  game_id text references league.games,
  published_at timestamptz not null,
  event_at timestamptz,
  ingested_at timestamptz not null default now(),
  retracted boolean not null default false,
  corrected boolean not null default false,
  check (association <> 'exact' or game_id is not null)
);
create index news_items_published on league.news_items (published_at desc);
create index news_items_game on league.news_items (game_id, published_at desc) where game_id is not null;

create table league.news_item_teams (
  news_id text not null references league.news_items on delete cascade,
  team_id text not null references league.teams,
  primary key (news_id, team_id)
);
create index news_item_teams_team on league.news_item_teams (team_id);

create function league.guard_news_item() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.revision <= old.revision then
    raise exception 'news item % is at revision %; a change is the next', old.news_id, old.revision
      using errcode = 'check_violation';
  end if;
  return new;
end $$;
create trigger guard before update on league.news_items for each row execute function league.guard_news_item();

create function league.announce_news() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform shared.broadcast('news', 'news', jsonb_build_object('count', (select count(*) from written)));
  return null;
end $$;
create trigger announce_insert after insert on league.news_items referencing new table as written
  for each statement execute function league.announce_news();
create trigger announce_update after update on league.news_items referencing new table as written
  for each statement execute function league.announce_news();

-- ---- who writes ----

grant insert on league.weather_readings, league.weather_hours to context_worker;
grant insert, update on league.news_items to context_worker;
grant insert, delete on league.news_item_teams to context_worker;
