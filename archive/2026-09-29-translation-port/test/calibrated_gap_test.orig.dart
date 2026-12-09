import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_repository.dart';
import 'package:quantlay/features/homepage/calibrated_gap.dart';
import 'package:quantlay/features/homepage/home_analysis.dart';
import 'package:quantlay/features/homepage/why_this_game.dart';
import 'package:quantlay/features/markets/market_population.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';
import 'support/mock_gap_slate.dart';

// Synthetic scoped-history and quote fixtures exercise the import separately
// from the explicitly marked local UI mock. No global accuracy score is needed.
final now = DateTime.utc(2026, 9, 20, 12);

Future<(ExplorerTestAssets, Map<String, dynamic>)> fixture() async {
  final assets = ExplorerTestAssets();
  final members = await ExplorerRepository(assets: assets).catalog();
  return (
    assets,
    {
      'object': 'QuantlayWeeklyStateGapV1',
      'source': 'TEST ONLY weekly receipt',
      'sha256': 'a' * 64,
      'season': 2026,
      'week': 1,
      'asOf': now.toIso8601String(),
      'validUntil': now.add(const Duration(seconds: 60)).toIso8601String(),
      'games': [
        for (final m in members)
          {
            'gameId': m.gameId,
            'forecastDigest': m.digest,
            'quoteFreshForSeconds': 120,
            'catalog': {
              'gameId': m.gameId,
              'revision': 'test-only',
              'asOf': now.toIso8601String(),
              'offers': <Map<String, dynamic>>[],
              'quotes': <Map<String, dynamic>>[],
            },
            'calibration': <Map<String, dynamic>>[],
            'testStateKey': '${m.worldRef}|${m.populationRef}|${m.digest}',
          },
      ],
    },
  );
}

Map<String, dynamic> row(Map<String, dynamic> report, String game) =>
    (report['games'] as List).cast<Map<String, dynamic>>().singleWhere(
      (r) => r['gameId'] == game,
    );

void offer(
  Map<String, dynamic> report,
  String game,
  String id, {
  double line = 47.5,
  int american = 300,
  String species = 'TOTAL',
  String entity = 'G',
  String family = 'total',
  String subject = 'Game',
  String settlement = 'booleanQuestion',
}) {
  final r = row(report, game);
  final c = r['catalog'] as Map<String, dynamic>;
  (c['offers'] as List).add({
    'id': id,
    'source': 'TEST ONLY $id',
    'definition': {
      'gameId': game,
      'family': family,
      'period': 'fullGame',
      'entity': entity,
      'subject': subject,
      'species': species,
      'comparator': 'over',
      'line': line,
      'settlement': settlement,
      'participation': 'fixed_personnel',
      'rules': 'custom_question_v1',
    },
  });
  (c['quotes'] as List).add(<String, dynamic>{
    'id': 'quote-$id',
    'offerId': id,
    'source': 'TEST ONLY $id',
    'american': american,
    'quotedAt': now.toIso8601String(),
    'status': 'active',
  });
  final bands = r['calibration'] as List;
  final definition = MarketDefinition.fromJson(
    (c['offers'] as List).last['definition'] as Map<String, dynamic>,
  );
  if (!bands.any((b) => b['marketKey'] == definition.ladderIdentity)) {
    bands.add({
      'source': 'TEST ONLY state-conditioned market history',
      'sha256': 'b' * 64,
      'stateKey': r['testStateKey'],
      'marketKey': definition.ladderIdentity,
      'values': [
        for (var i = 0; i <= 100; i++) i - (species == 'SPREAD' ? 40 : 0),
      ],
      'lowerPercentile': .1,
      'upperPercentile': .9,
    });
  }
}

Future<CalibratedGapSlate?> load(
  ExplorerTestAssets assets,
  Map<String, dynamic>? report, {
  DateTime? at,
}) {
  assets.json('assets/homepage/context.json', {
    'object': 'QuantlayHomepageContextV1',
    'calibratedGap': report,
  });
  assets.json('assets/homepage/index.json', {
    'object': 'QuantlayHomepageIndexV1',
    'path': 'context.json',
    'sha256': sha256
        .convert(assets.values['assets/homepage/context.json']!)
        .toString(),
  });
  return loadCalibratedGapSlate(
    HomepageRepository(assets: assets),
    ExplorerRepository(assets: assets),
    now: at ?? now,
  );
}

/// A catalog that refuses to read any saved game: one game compared from the
/// population the page holds reads none.
class _SavedGamesRefused extends ExplorerRepository {
  _SavedGamesRefused(ExplorerTestAssets assets) : super(assets: assets);
  @override
  Future<ExplorerBundle> load(String gameId, {String? expectedDigest}) async =>
      throw StateError('Unexpected saved-game read: $gameId');
}

void main() {
  test(
    'unconnected import stays absent: no sample is built in its place',
    () async {
      final assets = ExplorerTestAssets();
      expect(
        await loadCalibratedGapSlate(
          HomepageRepository(assets: assets),
          ExplorerRepository(assets: assets),
          now: now,
        ),
        isNull,
      );
    },
  );

  test('local mock is visible, state-specific and deterministic without a global score', () async {
    final a = ExplorerTestAssets();
    final e = ExplorerRepository(assets: a);
    final slate = await mockStateGapSlate(e);
    expect(slate.isMock, isTrue);
    expect(slate.currentAt(DateTime.utc(2040)), isTrue);
    expect(slate.gamesReviewed, 16);
    expect(slate.marketsReviewed, greaterThan(400));
    expect(
      slate.candidates.any((g) => g.definition.family == MarketFamily.player),
      isTrue,
    );
    expect(slate.winner, isNotNull);
    final all = [...slate.shortlist, ...slate.tails];
    for (final g in all) {
      expect(g.isMock, isTrue);
      expect(g.calibration.covers(g.definition, g.bundle), isTrue);
      expect(g.count, g.values.where(g.definition.matches).length);
      expect(g.denominator, g.bundle.populationCount);
      expect(g.percentile, g.calibration.percentileOf(g.definition.line!));
      expect(g.quote.source, contains('Sample'));
      final other = all.firstWhere(
        (v) => v.bundle.snapshotKey != g.bundle.snapshotKey,
      );
      expect(g.calibration.covers(other.definition, other.bundle), isFalse);
    }
    final again = await mockStateGapSlate(e);
    expect(
      again.winner!.definition.identity,
      slate.winner!.definition.identity,
    );
    expect(again.winner!.calibration.values, slate.winner!.calibration.values);
    expect(
      all
          .map((g) => '${g.calibration.low}:${g.calibration.high}')
          .toSet()
          .length,
      greaterThan(3),
    );
  });

  test(
    'one state history cannot cover another market or a global wildcard',
    () async {
      final (a, r) = await fixture();
      offer(r, leadGameId, 'total');
      final first = (await load(a, r))!.winner!;
      final b = first.bundle;
      expect(
        first.calibration.covers(
          MarketDefinition.forQuestion(b, ExplorerQuestion.homeWin)!,
          b,
        ),
        isFalse,
      );
      final band = (row(r, leadGameId)['calibration'] as List).single as Map;
      band['stateKey'] = '*';
      expect((await load(a, r))!.winner, isNull);
      band['stateKey'] = b.snapshotKey;
      band['marketKey'] = '*';
      expect((await load(a, r))!.winner, isNull);
    },
  );

  testWidgets('mock comparison shows its state history and sample labels', (
    tester,
  ) async {
    final slate = await mockStateGapSlate(
      ExplorerRepository(assets: ExplorerTestAssets()),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                CalibratedGapReason(gap: slate.winner!, compact: true),
                WhyThisGameDetails(bundle: slate.winner!.bundle, slate: slate),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('SAMPLE DATA · STATE-CONDITIONED HISTORY + QUOTES'),
      findsOneWidget,
    );
    expect(find.textContaining('Sample ·'), findsOneWidget);
    expect(find.textContaining('verified forecasts'), findsNothing);
    expect(find.textContaining('maximum error'), findsNothing);
    expect(
      find.text('HISTORICAL RANGE FOR THIS STATE · SAMPLE'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('band precedes per-game selection; one representative per game; full counts', () async {
    final (a, r) = await fixture();
    offer(r, leadGameId, 'tail', line: 500, american: -900); // widest, excluded
    offer(r, leadGameId, 'den-total', american: 900);
    offer(
      r,
      leadGameId,
      'den-spread',
      species: 'SPREAD',
      entity: 'H',
      family: 'spread',
      subject: 'KC',
      line: 6.5,
    );
    offer(r, '2026_01_BUF_HOU', 'buf-total');
    final slate = (await load(a, r))!;
    expect(slate.shortlist.length, 2);
    expect(
      slate.shortlist.map((c) => c.bundle.member.gameId).toSet().length,
      2,
    );
    expect(slate.winner!.quote.offerId, 'den-total');
    expect(slate.widerTails, 1);
    expect(slate.tails.single.percentile, 1);
    final b = await ExplorerRepository(assets: a).load(leadGameId);
    expect(slate.winner!.count, b.countFor(ExplorerQuestion.over));
    expect(slate.winner!.denominator, 8192);
    expect(slate.winner!.percentile, 48 / 101);
    expect(slate.winner!.percentileLabel, 'P48');
    expect(slate.winner!.calibration.valueAt(.5), 50);
  });

  test('one game compared from the population the page holds gets the week\'s rows for it, and reads no other game', () async {
    final (a, r) = await fixture();
    offer(r, leadGameId, 'tail', line: 500, american: -900);
    offer(r, leadGameId, 'den-total', american: 900);
    offer(r, '2026_01_BUF_HOU', 'buf-total');
    final week = (await load(a, r))!;
    final b = await ExplorerRepository(assets: a).load(leadGameId);
    final held = await MarketPopulationRepository(assets: a).load(b);
    Future<CalibratedGapSlate?> one() => loadCalibratedGapSlate(
      HomepageRepository(assets: a),
      _SavedGamesRefused(a),
      now: now,
      held: held,
    );
    final slate = (await one())!;
    String key(CalibratedGap g) =>
        '${g.bundle.snapshotKey} ${g.definition.identity} ${g.quote.offerId} '
        '${g.count}/${g.denominator} ${g.percentile} ${g.inBand}';
    expect(slate.onlyGame, leadGameId);
    expect(slate.gamesReviewed, 1);
    expect(
      slate.candidates.map(key).toList(),
      week.candidates
          .where((g) => g.bundle.member.gameId == leadGameId)
          .map(key)
          .toList(),
    );
    expect(
      key(slate.shortlist.single),
      key(
        week.shortlist.singleWhere((g) => g.bundle.member.gameId == leadGameId),
      ),
    );
    // Every game's row is still checked: what the week refuses, so does one.
    row(r, '2026_01_BUF_HOU')['forecastDigest'] = '0' * 64;
    await expectLater(load(a, r), throwsFormatException);
    await expectLater(one(), throwsFormatException);
  });

  test(
    'best available exact-outcome price deduplicates books, newest quote wins',
    () async {
      final (a, r) = await fixture();
      offer(r, leadGameId, 'book-a', american: 100);
      offer(r, leadGameId, 'book-b', american: 300);
      final c = row(r, leadGameId)['catalog'] as Map;
      (c['quotes'] as List).add(<String, dynamic>{
        ...Map<String, dynamic>.from((c['quotes'] as List).first as Map),
        'id': 'old-generous-price',
        'american': 900,
        'quotedAt': now.subtract(const Duration(seconds: 10)).toIso8601String(),
      });
      var slate = (await load(a, r))!;
      expect(slate.marketsReviewed, 1);
      expect(slate.winner!.quote.offerId, 'book-b');
      (c['quotes'] as List).add(<String, dynamic>{
        ...Map<String, dynamic>.from((c['quotes'] as List)[1] as Map),
        'id': 'withdrawn',
        'status': 'withdrawn',
        'quotedAt': now.add(const Duration(seconds: 1)).toIso8601String(),
      });
      // Catalog rejects future quotes, rather than accepting a future status.
      await expectLater(load(a, r), throwsFormatException);
      (c['quotes'] as List).removeLast();
      (c['quotes'] as List)[1]['status'] = 'suspended';
      slate = (await load(a, r))!;
      expect(slate.winner!.quote.offerId, 'book-a');
    },
  );

  test(
    'player thresholds use their own full distribution and exact source',
    () async {
      final (a, r) = await fixture();
      offer(
        r,
        leadGameId,
        'player',
        species: 'RECEIVING_YARDS',
        entity: '00-0038134',
        family: 'player',
        subject: 'Kenneth Walker III',
        line: 15.5,
        american: 100,
      );
      final slate = (await load(a, r))!;
      final b = await ExplorerRepository(assets: a).load(leadGameId);
      final p = await MarketPopulationRepository(assets: a).load(b);
      final values = p.measures['RECEIVING_YARDS:00-0038134']!.values;
      final c = [...slate.shortlist, ...slate.tails].single;
      expect(c.count, values.where((v) => v! > 15.5).length);
      expect(c.percentile, 16 / 101);
      expect(c.calibration.covers(c.definition, b), isTrue);
    },
  );

  test(
    'missing or differently scoped calibration cannot become a gap',
    () async {
      final (a, r) = await fixture();
      offer(r, leadGameId, 'one');
      final calibration = row(r, leadGameId)['calibration'] as List;
      calibration.single['stateKey'] = 'another-state';
      final slate = (await load(a, r))!;
      expect(slate.winner, isNull);
      expect(slate.unavailableMarkets, 1);
      calibration.single['values'] = <int>[];
      await expectLater(load(a, r), throwsFormatException);
    },
  );

  test(
    'an incomplete slate or wrong forecast identity never ranks the rest',
    () async {
      final (a, r) = await fixture();
      final removed = (r['games'] as List).removeLast();
      await expectLater(load(a, r), throwsFormatException);
      (r['games'] as List).add(removed);
      row(r, leadGameId)['forecastDigest'] = '0' * 64;
      await expectLater(load(a, r), throwsFormatException);
    },
  );

  test(
    'expired, future, stale and pushing quotes cannot supply a winner',
    () async {
      final (a, r) = await fixture();
      offer(r, leadGameId, 'one');
      expect(await load(a, r, at: now.add(const Duration(minutes: 2))), isNull);
      expect(
        await load(a, r, at: now.subtract(const Duration(seconds: 1))),
        isNull,
      );
      final c = row(r, leadGameId)['catalog'] as Map;
      (c['quotes'] as List).single['quotedAt'] = now
          .subtract(const Duration(minutes: 3))
          .toIso8601String();
      expect((await load(a, r))!.winner, isNull);
      offer(r, leadGameId, 'push', line: 40, settlement: 'pushAtLine');
      final slate = (await load(a, r))!;
      expect(slate.winner, isNull);
      expect(slate.unavailableMarkets, 2);
    },
  );

  test('ties and band bounds use full-precision F-le, not displayed percentile rounding', () async {
    final (a, r) = await fixture();
    offer(r, leadGameId, 'one', line: 40);
    final first = (await load(a, r))!.winner!;
    final band = (row(r, leadGameId)['calibration'] as List).single as Map;
    band['upperPercentile'] = first.percentile;
    expect((await load(a, r))!.winner, isNotNull);
    band['upperPercentile'] = first.percentile - .00001;
    expect((await load(a, r))!.winner, isNull);
  });

  testWidgets('fallback is explicit and Why this game opens the shared sheet', (
    tester,
  ) async {
    final b = await leadBundle();
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(body: WhyThisGameButton(bundle: b)),
      ),
    );
    await tester.tap(find.text('Why this game →'));
    await tester.pumpAndSettle();
    expect(find.text('Why this game'), findsOneWidget);
    expect(find.textContaining('No state-conditioned history'), findsOneWidget);
    expect(find.textContaining('+14'), findsNothing);
    expect(find.textContaining('214'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Close dialog'));
    await tester.pumpAndSettle();
    expect(find.text('Why this game'), findsNothing);
  });

  testWidgets(
    'state reason and shortlist use exact history, quote arithmetic and inspectable rows',
    (tester) async {
      final (a, r) = await fixture();
      // Only this synthetic UI fixture receives a long validity interval.
      final time = DateTime.now().toUtc();
      r['asOf'] = time.toIso8601String();
      r['validUntil'] = time.add(const Duration(minutes: 1)).toIso8601String();
      offer(r, leadGameId, 'one', american: 900);
      offer(r, '2026_01_BUF_HOU', 'two');
      for (final game in r['games'] as List) {
        game['catalog']['asOf'] = time.toIso8601String();
        for (final quote in game['catalog']['quotes'] as List) {
          quote['quotedAt'] = time.toIso8601String();
        }
      }
      final slate = (await load(a, r, at: time))!;
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  CalibratedGapReason(gap: slate.winner!),
                  WhyThisGameDetails(
                    bundle: slate.winner!.bundle,
                    slate: slate,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          '${slate.winner!.percentileLabel} ${slate.winner!.percentileContext} · inside',
        ),
        findsOneWidget,
      );
      expect(find.text(slate.winner!.sentence), findsNWidgets(2));
      expect(find.text('IN STATE RANGE'), findsNWidgets(2));
      await tester.ensureVisible(find.text('BUF at HOU'));
      await tester.tap(find.text('BUF at HOU'));
      await tester.pumpAndSettle();
      expect(find.text(slate.shortlist.last.sentence), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(minutes: 2));
      expect(
        find.textContaining('weekly comparison has expired'),
        findsOneWidget,
      );
      expect(find.text('IN STATE RANGE'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
