import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/backend/backend_reading.dart';
import 'package:quantlay/backend/backend_readings.dart';
import 'package:quantlay/features/picks/picks.dart';
import 'package:quantlay/features/reading/game_reading_repository.dart';

import 'support/backend_datastore.dart';

/// A game's reading from the backend's rows (`test/fixtures/backend/2026_05_BAL_ATL.json`: week 5's real forecast
/// for BAL at ATL, four of its players, stand-in book lines).
void main() {
  const game = '2026_05_BAL_ATL';

  test('the summary reads the game and the counts; the player rows wait', () async {
    final backend = BackendStandIn.fixture(game);
    final readings = BackendGameReadings(datastore: backend.datastore);
    expect(await readings.published(), {game});
    final digest = backend.rows('forecasts').single['prediction_digest'] as String;
    final reading = await readings.load(game, forecastDigest: digest);
    expect(reading.isMarginal, isTrue);
    expect(reading.forecastDigest, digest);
    expect((reading.home, reading.away, reading.week), ('ATL', 'BAL', 5));
    final win = reading.game.win;
    expect(win['ATL']! + win['BAL']! + reading.game.tie!, inInclusiveRange(99, 101));
    expect(reading.game.total!.likely.first, lessThan(reading.game.total!.middle));
    expect(reading.propsLoaded, isFalse);
    expect(reading.propsCount, backend.rows('prop_counts').single['props']);
    expect(reading.lineCoverage!.players, backend.rows('prop_counts').single['players_with_lines']);
    // the Props tab's count before the rows: the players the books price (owner 2026-10-14)
    expect(await readings.propCount(game, forecastDigest: digest), backend.rows('prop_counts').single['lined_props']);
    expect(reading.lineCoverage!.props, backend.rows('prop_counts').single['lined_props']);
    expect(await readings.propCount(game, forecastDigest: 'f' * 64), isNull);
    await expectLater(readings.load(game, forecastDigest: 'f' * 64), throwsA(isA<ReadingNotCurrent>()));
    await expectLater(readings.load('2026_05_BUF_LA'), throwsA(isA<ReadingNotPublished>()));
  });

  test('the props read each player at the main line, with the other lines beside it', () async {
    final backend = BackendStandIn.fixture(game);
    final readings = BackendGameReadings(datastore: backend.datastore);
    final full = await readings.loadProps(await readings.load(game));
    expect(full.propsLoaded, isTrue);
    expect(full.props, hasLength(backend.rows('distributions').length));
    final lined = full.props.where((p) => p.line != null).toList();
    expect(lined, isNotEmpty);
    for (final p in lined) {
      final main = backend.rows('line_readouts').singleWhere((r) =>
          '${r['target']}:${r['player_id']}' == p.id && r['main'] == true);
      expect(p.line, (main['line'] as num).toDouble());
      expect(p.marketId, main['market_id']);
      expect(p.lean!.over + p.lean!.under, inInclusiveRange(99, 101));
      expect(p.lean!.over, ((main['yes'] as Map)['point'] * 100).round());
      expect(p.books, main['books']);
      // the other quoted line of the same market
      expect(p.alternates.map((a) => a.line), [
        for (final r in backend.rows('line_readouts'))
          if (r['market_id'] == main['market_id'] && r['main'] != true) (r['line'] as num).toDouble(),
      ]);
    }
    final named = full.props.first.player;
    expect(named.name, isNot(named.id));
    expect({'ATL', 'BAL'}, contains(named.team));
    // a count target is held to its floor; a yardage is not
    final counts = full.props.where((p) => p.target == 'receptions' && p.range != null);
    for (final p in counts) {
      expect(p.range!.range!.first, greaterThanOrEqualTo(0));
    }
    expect(full.props.where((p) => p.target == 'anytime_touchdown').every((p) => p.probability != null), isTrue);
    // a prop at its book line can be picked, and the pick follows its market
    final pick = Pick.of(full, lined.first, PickSide.over);
    expect((pick.marketId, pick.line, pick.chance), (lined.first.marketId, lined.first.line, lined.first.lean!.over));
    expect(Pick.fromJson(pick.toJson())!.marketId, lined.first.marketId);
  });

  test("a line read from the engine's count names its method and reads its chance as given", () async {
    final backend = BackendStandIn.fixture(game);
    final readouts = backend.rows('line_readouts');
    final main = readouts.firstWhere((r) => r['main'] == true);
    Map<String, dynamic> counted(double p) =>
        {'point': p, 'lower': p, 'upper': p, 'status': 'available', 'method': 'engine_value_counts_v1'};
    backend.put('line_readouts', [
      for (final r in readouts)
        if (identical(r, main)) {...r, 'yes': counted(0.45), 'no': counted(0.55), 'push': counted(0.0)} else r,
    ]);
    final readings = BackendGameReadings(datastore: backend.datastore);
    final full = await readings.loadProps(await readings.load(game));
    final prop = full.props.singleWhere((p) => p.marketId == main['market_id'] && p.line == (main['line'] as num));
    expect([for (final side in ['over', 'under', 'push']) (prop.lineDetails[side] as Map)['method']],
        ['counted', 'counted', 'counted']);
    expect(probabilityCodes['counted'], 'engine_value_counts_v1');
    expect((prop.lean!.over, prop.lean!.under), (45, 55));
  });

  test("the dots come back from the engine's count: the total's, the margin's and each prop's", () async {
    final backend = BackendStandIn.fixture(game);
    final strip = [for (var i = 0; i < 20; i++) 30.0 + i];
    final margin = [for (var i = 0; i < 20; i++) -10.0 + i];
    backend.put('forecast_summaries', [
      for (final s in backend.rows('forecast_summaries'))
        s['horizon'] == 'full_game' ? {...s, 'total_dots': strip, 'margin_dots': margin} : s,
    ]);
    final distributions = backend.rows('distributions');
    final first = distributions.firstWhere((d) => d['task'] == 'regression' && d['status'] == 'available');
    backend.put('distributions', [
      for (final d in distributions) identical(d, first) ? {...d, 'dots': strip} : d,
    ]);
    final readings = BackendGameReadings(datastore: backend.datastore);
    final summary = await readings.load(game);
    expect(summary.game.total!.dots, strip);
    expect(summary.game.marginDots, margin);
    final full = await readings.loadProps(summary);
    final prop = full.props.singleWhere((p) => p.id == '${first['target']}:${first['player_id']}');
    expect(prop.range!.dots, strip);
    // an engine that sends no count draws none, as before
    expect(full.props.where((p) => p.id != prop.id).every((p) => p.range?.dots == null), isTrue);
  });

  test('the props to watch the engine names come back as the reading\'s featured, in order', () async {
    final backend = BackendStandIn.fixture(game);
    final forecastId = backend.rows('forecasts').single['forecast_id'];
    final picks = [
      for (final d in backend.rows('distributions').where((d) => d['task'] == 'regression').take(2)) d,
    ];
    backend.put('insight_featured_props', [
      for (final (i, d) in picks.indexed)
        {'forecast_id': forecastId, 'game_id': game, 'kind': 'pregame', 'current': true, 'ordinal': i,
         'player_id': d['player_id'], 'target': d['target']},
    ]);
    final readings = BackendGameReadings(datastore: backend.datastore);
    final summary = await readings.load(game);
    expect(summary.game.featured, [for (final d in picks) '${d['target']}:${d['player_id']}']);
    // the summary carries them inline, read for those players alone: the Overview never reads every row (2026-10-15)
    expect(summary.propsLoaded, isFalse);
    expect([for (final id in summary.game.featured) summary.prop(id)?.id], summary.game.featured);
    final summaryReads = backend.requests.where((u) => u.pathSegments.last == 'distributions').toList();
    expect(summaryReads, isNotEmpty);
    expect(summaryReads.every((u) => u.queryParameters['player_id']?.startsWith('in.') ?? false), isTrue);
    final full = await readings.loadProps(summary);
    expect([for (final id in full.game.featured) full.prop(id)?.id], summary.game.featured);
    for (final id in summary.game.featured) {      // the same prop either way
      final (inline, row) = (summary.prop(id)!, full.prop(id)!);
      expect((inline.line, inline.lean?.per100, inline.range?.middle, inline.alternates.length),
          (row.line, row.lean?.per100, row.range?.middle, row.alternates.length));
    }
  });

  test('a final game carries how it landed', () {
    final settlement = BackendReading.settlementOf({
      'status': 'final', 'home_score': 27, 'away_score': 24, 'overtime': false,
      'home_periods': [10, 7, 3, 7], 'away_periods': [7, 3, 7, 7],
    }, [
      {'subject_kind': 'player', 'horizon': 'full_game', 'target': 'rushing_yards', 'player_id': '00-0039917',
       'value': 85, 'status': 'official', 'observed_at': '2026-10-12T10:00:00Z'},
    ])!;
    expect((settlement.home, settlement.away, settlement.official), (27, 24, true));
    expect(settlement.periods.map((p) => (p.home, p.away)), [(10, 7), (7, 3), (3, 7), (7, 7)]);
    expect(settlement.values, {'rushing_yards:00-0039917': 85.0});
    expect(BackendReading.settlementOf({'status': 'scheduled'}, const []), isNull);
  });
}
