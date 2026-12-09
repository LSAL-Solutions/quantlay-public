import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/backend/backend_feed.dart';
import 'package:quantlay/backend/backend_live.dart';
import 'package:quantlay/backend/backend_week.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/live/live_game.dart';
import 'package:quantlay/features/venue/kickoff_weather.dart';
import 'package:quantlay/features/venue/venue.dart';

import 'support/backend_datastore.dart';

/// The week, the live feed's snapshot, a game's live entry and its weather, from the backend's rows.
void main() {
  Map<String, dynamic> game(String id, String status, String kickoff, {int? away, int? home}) => {
    'game_id': id, 'season': 2026, 'week': 5, 'kickoff_at': kickoff, 'status': status,
    'away_team_id': id.split('_')[2], 'home_team_id': id.split('_')[3], 'venue_name': 'A stadium',
    'away_score': away, 'home_score': home, 'overtime': false, 'finaled_at': status == 'final' ? kickoff : null,
  };
  final games = [
    game('2026_05_SF_SEA', 'final', '2026-10-09T00:15:00Z', away: 20, home: 23),
    game('2026_05_BAL_ATL', 'in_progress', '2026-10-11T17:00:00Z', away: 7, home: 14),
    game('2026_05_BUF_LA', 'scheduled', '2026-10-11T20:05:00Z'),
  ];
  final now = DateTime.utc(2026, 10, 11, 18);

  test('the week leads with the game in play, then the next kickoff, then the last final', () {
    final teams = {'SF': 'San Francisco 49ers', 'SEA': 'Seattle Seahawks', 'BAL': 'Baltimore Ravens',
      'ATL': 'Atlanta Falcons', 'BUF': 'Buffalo Bills', 'LA': 'Los Angeles Rams'};
    final week = BackendWeekRepository.weekOf(2026, 5, games, const [], teams, now);
    expect((week.season, week.week, week.featuredGameId), (2026, 5, '2026_05_BAL_ATL'));
    expect(week.gameIds, ['2026_05_SF_SEA', '2026_05_BAL_ATL', '2026_05_BUF_LA']);
    expect(week.members.map((m) => (m.homeCode, m.home)).first, ('SEA', 'Seattle'));  // the app's own name for SEA
    final next = BackendWeekRepository.weekOf(2026, 5, [games[0], games[2]], const [], teams, now);
    expect(next.featuredGameId, '2026_05_BUF_LA');
    // a new forecast is a new week digest: the page reads its games again
    final forecast = [{'game_id': '2026_05_BUF_LA', 'prediction_digest': 'a' * 64}];
    expect(BackendWeekRepository.weekOf(2026, 5, [games[0], games[2]], forecast, teams, now).digest,
        isNot(next.digest));
  });

  test('the snapshot carries scores, finals, the game in play, the news and the week entry', () {
    final data = BackendFeedSource.envelope(
      season: 2026, week: 5, games: games,
      finals: [{'game_id': '2026_05_SF_SEA', 'away_score': 20, 'home_score': 23, 'overtime': true}],
      states: [{'game_id': '2026_05_BAL_ATL', 'revision': 41, 'phase': 'in_play', 'period': 2,
        'seconds_remaining': 314, 'possession': 'home', 'down': 2, 'to_go': 7, 'yardline_100': 61,
        'observed_at': '2026-10-11T17:59:00Z'}],
      news: [{'news_id': 'n1', 'development_id': 'd1', 'revision': 1, 'title': 'Questionable tag lifted',
        'summary': '', 'publisher': 'ESPN', 'url': 'https://www.espn.com/nfl/story', 'published_at':
        '2026-10-11T15:00:00Z', 'ingested_at': '2026-10-11T15:01:00Z', 'game_id': '2026_05_BAL_ATL',
        'association': 'exact', 'kind': 'availability', 'teams': ['ATL'], 'retracted': false, 'corrected': false},
        {'news_id': 'n2', 'title': 'No https', 'url': 'http://example.test', 'published_at': '2026-10-11T15:00:00Z'}],
      saved: {'2026_05_BAL_ATL'},
      weeks: [{'season': 2026, 'week': 5, 'state': 'in_play', 'games': 3},
        {'season': 2026, 'week': 6, 'state': 'upcoming', 'games': 14}],
      weather: [{'game_id': '2026_05_BUF_LA', 'reading_id': '01a12f2a-0000-7000-8000-0000000000aa'}],
      now: now,
    );
    final feed = LiveFeedRepository(clock: () => now);
    addTearDown(feed.dispose);
    feed.accept(data);
    expect(feed.scores.map((s) => (s.gameId, s.phase, s.status)), [
      ('2026_05_SF_SEA', GamePhase.finalScore, 'Final'),
      ('2026_05_BAL_ATL', GamePhase.live, 'Q2 5:14'),
      ('2026_05_BUF_LA', GamePhase.pregame, 'Scheduled'),
    ]);
    expect(feed.finals['2026_05_SF_SEA']!.status, 'Final/OT');
    final live = feed.live['2026_05_BAL_ATL']!;
    expect((live.stateRevision, live.phase, live.clockSeconds, live.down), (41, LivePhase.live, 314, 2));
    expect(feed.visible.single.kind, 'availability');
    expect(feed.visible.single.summary, 'Questionable tag lifted');
    final entry = feed.week!;
    expect((entry.state, entry.hero!.gameId, entry.hero!.label), (WeekEntryState.inPlay, '2026_05_BAL_ATL',
        HeroLabel.inPlay));
    expect(entry.games.map((g) => g.state), [WeekGameState.settled, WeekGameState.inPlay, WeekGameState.toCome]);
    expect(feed.weatherRevision('2026_05_BUF_LA'), '01a12f2a-0000-7000-8000-0000000000aa');
    expect(feed.weatherRevision('2026_05_BAL_ATL'), isNull);
  });

  test("each game's networks ride its score as ESPN lists them; a game ESPN hasn't listed has none", () {
    final data = BackendFeedSource.envelope(
      season: 2026, week: 5, games: games, finals: const [], states: const [], news: const [], saved: const {},
      weeks: [{'season': 2026, 'week': 5, 'state': 'in_play', 'games': 3}],
      networks: {'2026_05_BUF_LA': ['ESPN', 'ABC'], '2026_05_BAL_ATL': ['Prime Video']},
      now: now,
    );
    final feed = LiveFeedRepository(clock: () => now);
    addTearDown(feed.dispose);
    feed.accept(data);
    expect({for (final s in feed.scores) s.gameId: s.networks}, {
      '2026_05_SF_SEA': <String>[],
      '2026_05_BAL_ATL': ['Prime Video'],
      '2026_05_BUF_LA': ['ESPN', 'ABC'],
    });
  });

  test("a game's weather reads as the page reads Open-Meteo: the hour at kickoff, the day at the venue", () {
    // SF at SEA, Thursday 5:15 pm in Seattle (00:15Z): the backend's hours around kickoff, rain all evening.
    final lumen = Venues.of('Seattle')!;
    final reading = {'issued_at': '2026-10-08T18:00:00Z', 'source': 'open_meteo', 'low_f': 52.0, 'high_f': 61.0,
      'day_code': 61, 'sunrise_at': '2026-10-08T14:20:00Z', 'sunset_at': '2026-10-09T01:40:00Z'};
    final hours = [
      for (var h = 0; h < 8; h++)
        {'hour_at': DateTime.utc(2026, 10, 8, 22 + h).toIso8601String(), 'temperature_f': 58.0 - h, 'weather_code': 61,
         'wind_mph': 9.5, 'gust_mph': 18.0, 'wind_direction_deg': 200, 'is_day': h < 4, 'precipitation_mm': 0.6,
         'cloud_cover_pct': 100, 'humidity_pct': 88},
    ];
    final game = {'kickoff_at': '2026-10-09T00:15:00Z', 'venue_name': lumen.stadium, 'home_team_id': 'SEA'};
    final weather = KickoffWeather(BackendFeedSource.kickoffReading('2026_05_SF_SEA', reading, hours, game)!);
    expect((weather.gameId, weather.stadium, weather.forecastDigest), ('2026_05_SF_SEA', 'Lumen Field', ''));
    expect(weather.covers(DateTime.utc(2026, 10, 9, 0, 15)), isTrue);
    final payload = weather.payload;
    expect(payload['current']['temperature'], 56.0);  // the 00:00Z hour, nearest kickoff
    expect(payload['current']['conditionCode'], 'rain');
    expect(((payload['forecast'] as List).single as Map)['tempMax'], 61.0);
    expect(payload['time']['localTimeOfDay'], closeTo((17 * 60 + 15) / 1440, 1e-9));  // Pacific daylight time
    expect(payload['time']['isDay'], isTrue);  // before the sourced sunset
    expect(payload['gameWindow'], isNotEmpty);
    // a stadium the app doesn't know is no venue: no reading rather than the home club's
    expect(BackendFeedSource.kickoffReading('2026_05_SF_SEA', reading, hours, {...game, 'venue_name': 'Elsewhere'}),
        isNull);
    expect(BackendFeedSource.kickoffReading('2026_05_SF_SEA', reading, const [], game), isNull);
  });

  test('a game in play reads its current live forecast and the state it was computed for', () async {
    final db = BackendStandIn({
      'forecasts': [
        {'forecast_id': '01a12f2a-0000-7000-8000-000000000041', 'game_id': '2026_05_BAL_ATL', 'kind': 'live',
         'current': true, 'prediction_digest': 'c' * 64, 'state_revision': 41, 'production_qualified': false},
      ],
      'game_states': [
        {'game_id': '2026_05_BAL_ATL', 'revision': 41, 'phase': 'halftime', 'period': 2, 'seconds_remaining': 0,
         'possession': null, 'observed_at': '2026-10-11T18:10:00Z'},
      ],
    });
    final entry = (await BackendLiveEditions(datastore: db.datastore).current('2026_05_BAL_ATL'))!;
    expect((entry.stateRevision, entry.phase, entry.forecastDigest), (41, LivePhase.halftime, 'c' * 64));
    expect(liveSummaryForecast(entry.summary), '01a12f2a-0000-7000-8000-000000000041');
    expect(entry.summaryRevision, 41);
    expect(await BackendLiveEditions(datastore: db.datastore).current('2026_05_BUF_LA'), isNull);
  });
}
