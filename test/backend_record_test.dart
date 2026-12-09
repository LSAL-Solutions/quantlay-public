import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/backend/backend_record.dart';
import 'package:quantlay/features/review/forecast_record.dart';
import 'package:quantlay/features/review/placement.dart';

import 'support/backend_datastore.dart';

/// The forecast record and each final's placement, from the backend's rows.
void main() {
  Map<String, dynamic> game(String id, String status, String kickoff, {int? away, int? home}) => {
    'game_id': id, 'season': 2026, 'week': int.parse(id.substring(5, 7)), 'kickoff_at': kickoff, 'status': status,
    'away_team_id': id.split('_')[2], 'home_team_id': id.split('_')[3], 'away_score': away, 'home_score': home,
  };
  Map<String, dynamic> forecast(String id, String published) => {
    'game_id': id, 'kind': 'pregame', 'current': true, 'prediction_digest': id.hashCode.toRadixString(16).padLeft(8, '0'),
    'published_at': published,
  };
  Map<String, dynamic> summary(String id, double homeWin) => {
    'game_id': id, 'kind': 'pregame', 'current': true, 'horizon': 'full_game',
    'home_win': {'point': homeWin, 'lower': homeWin, 'upper': homeWin, 'status': 'available'},
  };
  final games = [
    game('2026_04_TEN_BAL', 'final', '2026-10-04T17:00:00Z', away: 13, home: 27),
    game('2026_04_SF_SEA', 'final', '2026-10-04T20:05:00Z', away: 24, home: 20),
    game('2026_05_BUF_LA', 'final', '2026-10-09T00:15:00Z', away: 17, home: 20),
    game('2026_05_CHI_GB', 'final', '2026-10-11T17:00:00Z', away: 10, home: 31),
    game('2026_05_PHI_JAX', 'scheduled', '2026-10-12T17:00:00Z'),
  ];
  final forecasts = [
    forecast('2026_04_TEN_BAL', '2026-10-03T12:00:00Z'),
    forecast('2026_04_SF_SEA', '2026-10-03T12:00:00Z'),
    forecast('2026_05_BUF_LA', '2026-10-09T01:00:00Z'), // after kickoff: never settles
    forecast('2026_05_PHI_JAX', '2026-10-11T12:00:00Z'),
  ];
  final summaries = [
    summary('2026_04_TEN_BAL', .64), summary('2026_04_SF_SEA', .58), summary('2026_05_BUF_LA', .55),
    summary('2026_05_PHI_JAX', .61),
  ];

  test('each game with a pregame forecast is held once; verified finals settle, one row per tier', () {
    final record = BackendRecord.recordOf(2026, games, forecasts, summaries);
    expect(record.saved.map((s) => (s.gameId, s.tier)), [
      ('2026_04_TEN_BAL', ProvenanceTier.verified),
      ('2026_04_SF_SEA', ProvenanceTier.verified),
      ('2026_05_BUF_LA', ProvenanceTier.afterTheFact),
      ('2026_05_PHI_JAX', ProvenanceTier.verified),
    ]);
    expect(record.saved.first.awayCode, 'TEN');
    expect(record.saved.first.week, 4);
    expect(record.settled.map((s) => (s.gameId, s.homeWin, s.margin)), [
      ('2026_04_TEN_BAL', .64, 14),
      ('2026_04_SF_SEA', .58, -4),
    ]);
    expect(record.tiers, [
      (tier: ProvenanceTier.verified, forecasts: 3, settled: 2),
      (tier: ProvenanceTier.attested, forecasts: 0, settled: 0),
      (tier: ProvenanceTier.afterTheFact, forecasts: 1, settled: null),
    ]);
    // both in the 60% band: averaging 61%, one of the two home sides won
    expect(record.proof, 'Home-win forecasts averaging 61.0% happened 50.0% of the time across 2 verified forecasts.');
  });

  test('nothing settled yet: the record says what it holds and that calibration waits', () {
    final record = BackendRecord.recordOf(2026, [games.last], [forecasts.last], [summaries.last]);
    expect(record.proof, '1 saved forecast · Calibration awaits verified results.');
    expect(record.matched, isEmpty);
  });

  test('the season is read from the backend', () async {
    final backend = BackendStandIn({
      'current_week': [{'season': 2026, 'week': 5}],
      'games': games,
      'forecasts': forecasts,
      'forecast_summaries': summaries,
    });
    final record = await ForecastRecord.load(source: BackendRecord(datastore: backend.datastore));
    expect(record.saved, hasLength(4));
    expect(record.matched, hasLength(2));
  });

  test("a final's placement reads its forecast's margin quantiles", () async {
    final backend = BackendStandIn({
      'distributions': [
        {'game_id': '2026_04_TEN_BAL', 'kind': 'pregame', 'current': true, 'target': 'home_margin',
         'horizon': 'full_game', 'q05': -24.5, 'q25': -6.0, 'q75': 9.5, 'q95': 27.0},
      ],
    });
    final record = BackendRecord(datastore: backend.datastore);
    expect(await record.placement('2026_04_TEN_BAL', 3), Placement.middleHalf);
    expect(await record.placement('2026_04_TEN_BAL', 14), Placement.towardEdge);
    expect(await record.placement('2026_04_TEN_BAL', -28), Placement.outside);
    expect(await record.placement('2026_05_CHI_GB', 21), isNull);
    expect(BackendRecord.bandsOf({'q05': -1, 'q25': 0, 'q75': 1}), isNull);
  });
}
