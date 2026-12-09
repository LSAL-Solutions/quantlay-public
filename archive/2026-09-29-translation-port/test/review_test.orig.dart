import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/review/review_data.dart';
import 'package:quantlay/features/review/review_page.dart';
import 'package:quantlay/features/review/review_charts.dart';
import 'package:quantlay/features/review/review_repository.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';

final kickoff = DateTime.utc(2026, 9, 12, 20);
ReviewEventIdentity identity({
  String home = 'KC',
  String away = 'DEN',
  String event = 'fixture-event',
}) => ReviewEventIdentity(
  provider: 'Test fixture',
  eventId: event,
  league: 'NFL',
  season: 2026,
  seasonType: 2,
  week: 1,
  home: home,
  away: away,
  kickoff: kickoff,
);
FinalObservation actual({
  int home = 31,
  int away = 20,
  List<ObservedPeriod> periods = const [],
  PeriodScoreBasis basis = PeriodScoreBasis.perPeriod,
  int? periodCount,
  ReviewEventIdentity? event,
}) => FinalObservation(
  gameId: leadGameId,
  home: 'KC',
  away: 'DEN',
  homeScore: home,
  awayScore: away,
  source: 'Explicit test fixture',
  url: 'https://example.com/final',
  updatedAt: kickoff.add(const Duration(hours: 4)),
  revision: 'fixture-v1',
  identity: event ?? identity(),
  includesOvertime: true,
  periods: periods,
  periodBasis: basis,
  periodCount: periodCount,
);
ReviewForecastReceipt receipt(
  String digest, {
  String id = 'fixture-receipt',
  DateTime? published,
  bool official = true,
  bool retrospective = false,
  ReviewEventIdentity? event,
  List<SavedReviewEvent> events = const [],
}) => ReviewForecastReceipt(
  id: id,
  digest: digest,
  gameId: leadGameId,
  event: event ?? identity(),
  publishedAt: published ?? DateTime.utc(2026, 9, 2),
  informationCutoff: DateTime.utc(2026, 9, 1),
  publicationEvidence: 'https://example.com/publication-fixture',
  official: official,
  retrospective: retrospective,
  events: events,
);

/// What happened waits on the season's schedule, an asset the test binding
/// decodes off its fake clock (a large file goes to an isolate): the page is
/// pumped once in real time, then settled.
Future<void> pumpReviewPage(WidgetTester tester, Widget app) async {
  await tester.runAsync(() async {
    await tester.pumpWidget(app);
    await Future<void>.delayed(const Duration(seconds: 1));
  });
  await tester.pumpAndSettle();
}

/// A feed whose week entry holds [gameId] in [state] (QuantlayWeekEntryV1).
LiveFeedRepository feedWith(String gameId, String state) =>
    LiveFeedRepository(clock: () => kickoff.add(const Duration(hours: 5)))
      ..accept({
        'object': 'QuantlayLiveFeedV1',
        'lastSuccessAt': kickoff.add(const Duration(hours: 5)).toIso8601String(),
        'freshForSeconds': 120,
        'healthy': true,
        'reports': [],
        'scores': [],
        'prices': [],
        'week': {
          'object': 'QuantlayWeekEntryV1',
          'season': 2026,
          'week': 1,
          'state': 'in_play',
          'finals': {'linked': state == 'settled' ? 1 : 0, 'of': 1},
          'games': [
            {'gameId': gameId, 'state': state, 'saved': true, 'final': true},
          ],
        },
      });

/// A receipt as a receipts file carries it (QuantlayReviewReceiptsV1).
Map<String, Object?> receiptRow(String digest, {String id = 'feed-receipt'}) => {
  'id': id,
  'digest': digest,
  'gameId': leadGameId,
  'event': {
    'provider': 'Test fixture',
    'eventId': 'fixture-event',
    'league': 'NFL',
    'season': 2026,
    'seasonType': 2,
    'week': 1,
    'home': 'KC',
    'away': 'DEN',
    'kickoff': kickoff.toIso8601String(),
  },
  'publishedAt': '2026-09-02T00:00:00.000Z',
  'informationCutoff': '2026-09-01T00:00:00.000Z',
  'publicationEvidence': 'https://example.com/publication-fixture',
  'official': true,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'receipts published beside the feed are read with the shipped ones, without a release',
    () async {
      final b = await leadBundle();
      final asked = <Uri>[];
      ReviewRepository repo(http.Response Function() reply) => ReviewRepository(
        explorer: testExplorerRepository(),
        read: (_) => null,
        write: (_, _) => true,
        feed: Uri.parse('https://feed.example/feed/'),
        client: MockClient((request) async {
          asked.add(request.url);
          return reply();
        }),
      );
      String file(List<Map<String, Object?>> rows) => jsonEncode({
        'object': 'QuantlayReviewReceiptsV1',
        'receipts': rows,
      });
      // The verified receipts among those read; the shipped attested runs
      // of 2026 week 1 are read beside them, from the app's bundle alone.
      Future<List<String>> verified(ReviewRepository r) async => [
        for (final receipt in await r.importReceipts())
          if (receipt.tier == ProvenanceTier.verified) receipt.id,
      ];
      // The shipped file is empty; the feed has the receipt, so the final
      // links through it.
      final linked = repo(
        () => http.Response(file([receiptRow(b.member.digest)]), 200),
      );
      expect(await verified(linked), ['feed-receipt']);
      expect(asked.single, Uri.parse('https://feed.example/feed/review_receipts.json'));
      expect((await linked.load(actual())).matched, isTrue);
      // The same id naming two different receipts is neither's.
      final conflicting = repo(
        () => http.Response(
          file([
            receiptRow(b.member.digest),
            receiptRow('f' * 64),
          ]),
          200,
        ),
      );
      expect(await verified(conflicting), isEmpty);
      // A file with a row that is not a receipt is not taken at all, and a
      // feed without receipts (404) leaves the shipped ones.
      final broken = repo(
        () => http.Response(file([receiptRow(b.member.digest), {'id': 7}]), 200),
      );
      expect(await verified(broken), isEmpty);
      expect(
        await verified(repo(() => http.Response('{"error":"none"}', 404))),
        isEmpty,
      );
      // No feed configured: the shipped files alone (no verified receipt,
      // the sixteen attested runs), and nothing is asked.
      asked.clear();
      final shipped = await ReviewRepository(
        explorer: testExplorerRepository(),
      ).importReceipts();
      expect(shipped.where((r) => r.tier == ProvenanceTier.verified), isEmpty);
      expect(
        shipped.where((r) => r.tier == ProvenanceTier.attested).length,
        16,
      );
      expect(asked, isEmpty);
    },
  );
  test('an attested run settles only in its closed week, on its own evidence', () async {
    final repo = ReviewRepository(
      explorer: testExplorerRepository(),
      read: (_) => null,
      write: (_, _) => true,
    );
    final run = (await repo.importReceipts()).singleWhere(
      (r) => r.gameId == '2026_01_CLE_JAX',
    );
    expect(run.tier, ProvenanceTier.attested);
    FinalObservation jax(ReviewEventIdentity event) => FinalObservation(
      gameId: '2026_01_CLE_JAX',
      home: 'JAX',
      away: 'CLE',
      homeScore: 34,
      awayScore: 10,
      source: 'ESPN',
      url: 'https://www.espn.com/nfl/scoreboard',
      updatedAt: run.event.kickoff.add(const Duration(hours: 4)),
      revision: 'fixture',
      identity: event,
      includesOvertime: true,
    );
    final review = await repo.load(jax(run.event));
    expect(review.matched, isTrue);
    expect(review.tier, ProvenanceTier.attested);
    // The run carries no saved events: the saved bundle's own questions,
    // each side to win and the total over the bundle's line (40.5).
    expect(review.eventsFromBundle, isTrue);
    expect(
      [for (final e in review.savedEvents) e.resolve(review.actual).$1],
      [
        ResolvedOccurrence.didNotOccur,
        ResolvedOccurrence.occurred,
        ResolvedOccurrence.occurred,
      ],
    );
    // The same evidence in a week outside the closed set, from a file that
    // does not name the week, or after the fact, settles nothing.
    final a = run.attestation!;
    ReviewForecastReceipt attested(
      ReviewEventIdentity event, {
      bool closed = true,
      bool retrospective = false,
    }) => ReviewForecastReceipt(
      id: 'fixture-attested',
      digest: run.digest,
      gameId: run.gameId,
      event: event,
      publishedAt: run.publishedAt,
      informationCutoff: run.informationCutoff,
      publicationEvidence: '',
      retrospective: retrospective,
      tier: ProvenanceTier.attested,
      attestation: AttestedEvidence(
        runDigest: a.runDigest,
        populationRef: a.populationRef,
        generation: a.generation,
        worldRef: a.worldRef,
        issuedAt: a.issuedAt,
        timingSource: a.timingSource,
        missing: a.missing,
        closed: closed,
      ),
    );
    final weekTwo = ReviewEventIdentity(
      provider: run.event.provider,
      eventId: run.event.eventId,
      league: 'NFL',
      season: 2026,
      seasonType: 2,
      week: 2,
      home: 'JAX',
      away: 'CLE',
      kickoff: run.event.kickoff,
    );
    expect(attested(run.event).eligible(jax(run.event)), isTrue);
    expect(attested(weekTwo).eligible(jax(weekTwo)), isFalse);
    expect(
      attested(run.event, closed: false).eligible(jax(run.event)),
      isFalse,
    );
    final after = attested(run.event, retrospective: true);
    expect(after.tier, ProvenanceTier.afterTheFact);
    expect(after.eligible(jax(run.event)), isFalse);
    // A verified publication of the same game comes before the run.
    final published = ReviewForecastReceipt(
      id: 'fixture-verified',
      digest: run.digest,
      gameId: run.gameId,
      event: run.event,
      publishedAt: run.event.kickoff.subtract(const Duration(days: 1)),
      informationCutoff: run.publishedAt,
      publicationEvidence: 'https://example.com/publication',
    );
    expect(chooseReviewForecast([run, published], jax(run.event)), published);
  });
  // The week-3 world a verified receipt names, as the site serves it.
  const atlGb =
      'current_forecasts/full_world_v1/e20a8efaec67052b3df5d4d607c3ff756d9d99e26b9eac2254c6b4c81d4d2160/2026_03_ATL_GB.json';
  test(
    'a verified receipt naming a partial world settles from that world, as ranges',
    () async {
      final event = ReviewEventIdentity(
        provider: 'ESPN',
        eventId: '401872948',
        league: 'NFL',
        season: 2026,
        seasonType: 2,
        week: 3,
        home: 'GB',
        away: 'ATL',
        kickoff: DateTime.utc(2026, 9, 25, 0, 15),
      );
      final receipt = ReviewForecastReceipt(
        id: 'fixture-world',
        digest:
            'fd6447e274838c5cfb61ad5e27182a13714640472220db20332725c88a460711',
        gameId: '2026_03_ATL_GB',
        event: event,
        publishedAt: DateTime.utc(2026, 9, 24, 1, 32, 11),
        informationCutoff: DateTime.utc(2026, 9, 22, 21, 16, 22),
        publicationEvidence: 'https://quantlay.world/$atlGb',
        official: true,
      );
      final atlanta = FinalObservation(
        gameId: '2026_03_ATL_GB',
        home: 'GB',
        away: 'ATL',
        homeScore: 14,
        awayScore: 35,
        source: 'ESPN',
        url: 'https://www.espn.com/nfl/game/_/gameId/401872948',
        updatedAt: DateTime.utc(2026, 9, 25, 4),
        revision: 'fixture',
        identity: event,
        includesOvertime: true,
      );
      ReviewRepository repo(Uint8List Function(Uint8List) bytes) =>
          ReviewRepository(
            explorer: testExplorerRepository(),
            receipts: [receipt],
            read: (_) => null,
            write: (_, _) => true,
            site: (path) async => bytes(File('web/$path').readAsBytesSync()),
          );
      final review = await repo((b) => b).load(atlanta);
      expect(review.matched, isTrue);
      expect(review.tier, ProvenanceTier.verified);
      expect(review.isBounded, isTrue);
      // Bounds, never points: no distribution, a range of percentiles, and
      // every saved chance a range.
      expect(review.distribution(ExplorerMetric.margin), isNull);
      final (low, high) = review.landing(ExplorerMetric.margin)!;
      expect(low, 0);
      expect(high, closeTo(1 - 0.22485578452803304, 1e-9));
      expect(review.savedEvents.every((e) => e.chanceUpper != null), isTrue);
      expect(review.surprising, isFalse);
      // One byte more is not the forecast the receipt names.
      final changed = await repo(
        (b) => Uint8List.fromList([...b, 32]),
      ).load(atlanta);
      expect(changed.matched, isFalse);
    },
    skip: File('web/$atlGb').existsSync()
        ? false
        : 'The week-3 world is not in this checkout.',
  );
  test('discrete mass reconciles, includes ties, extends both tails', () {
    final d = ReviewDistribution([
      OutcomeMass(10, 1),
      OutcomeMass(20, 2),
      OutcomeMass(30, 7),
    ], 10);
    expect(d.quantile(.1), 10);
    expect(d.quantile(.5), 30);
    expect(d.quantile(.9), 30);
    expect(d.atOrBelow(20), .3);
    expect(d.below(20), 1);
    expect(d.tied(20), 2);
    expect(d.relation(40), 'Above P90');
    expect(d.domain(40).$2, greaterThan(40));
    expect(d.relation(-10), 'Below P10');
    expect(d.domain(-10).$1, lessThan(-10));
    expect(d.relation(30), 'Within P10–P90');
    expect(
      () => ReviewDistribution([OutcomeMass(0, -1), OutcomeMass(1, 11)], 10),
      throwsFormatException,
    );
    expect(
      () => ReviewDistribution([OutcomeMass(0, 9)], 10),
      throwsFormatException,
    );
    expect(
      () => ReviewDistribution([OutcomeMass(1, 5), OutcomeMass(1, 5)], 10),
      throwsFormatException,
    );
  });
  test('official pregame receipt wins; publication must be strictly before kickoff', () async {
    final b = await leadBundle(), a = actual();
    final original = receipt(b.member.digest);
    final later = receipt(
      'b' * 64,
      id: 'later',
      published: kickoff.subtract(const Duration(minutes: 1)),
      official: false,
    );
    expect(chooseReviewForecast([later, original], a), original);
    expect(
      chooseReviewForecast([receipt(b.member.digest, published: kickoff)], a),
      isNull,
    );
    expect(
      chooseReviewForecast([receipt(b.member.digest, retrospective: true)], a),
      isNull,
    );
    expect(
      chooseReviewForecast([
        receipt(b.member.digest, event: identity(event: 'wrong')),
      ], a),
      isNull,
    );
    expect(
      chooseReviewForecast([
        receipt(
          b.member.digest,
          event: identity(home: 'DEN', away: 'KC'),
        ),
      ], a),
      isNull,
    );
    expect(
      chooseReviewForecast([later, original], a, frozenDigest: original.digest),
      original,
    );
    expect(
      chooseReviewForecast([later], a, frozenDigest: original.digest),
      isNull,
    );
    expect(chooseReviewForecast([original, receipt('c' * 64)], a), isNull);
    expect(
      chooseReviewForecast(
        [receipt(original.digest, id: 'replacement')],
        a,
        frozenDigest: original.digest,
        frozenId: original.id,
      ),
      isNull,
    );
  });
  test('repository freezes digest and actual corrections never replace the pregame record', () async {
    final b = await leadBundle();
    final pins = <String, String>{};
    final repo = ReviewRepository(
      explorer: testExplorerRepository(),
      receipts: [receipt(b.member.digest)],
      read: (k) => pins[k],
      write: (k, v) {
        pins[k] = v;
        return true;
      },
    );
    final first = await repo.load(actual());
    expect(first.matched, isTrue);
    expect(
      first.distribution(ExplorerMetric.total)!.population,
      b.populationCount,
    );
    final corrected = await repo.load(actual(home: 34));
    expect(corrected.receipt!.digest, first.receipt!.digest);
    expect(corrected.actual.homeScore, 34);
    final empty = await ReviewRepository(explorer: testExplorerRepository())
        .load(actual());
    expect(empty.matched, isFalse);
    expect(empty.distribution(ExplorerMetric.margin), isNull);
  });
  test(
    'signed margin is home minus away and unsupported events remain unresolved',
    () {
      expect(actual(home: 17, away: 20).margin, -3);
      const unsupported = SavedReviewEvent(
        id: 'prop',
        label: 'Player receiving yards',
        kind: ReviewEventKind.unsupported,
        chance: .5,
        basis: 'fixture',
        fullGameIncludingOvertime: true,
      );
      expect(unsupported.resolve(actual()).$1, ResolvedOccurrence.unresolved);
      const half = SavedReviewEvent(
        id: 'half',
        label: 'First half total',
        kind: ReviewEventKind.totalOver,
        chance: .4,
        basis: 'fixture',
        line: 20,
      );
      expect(half.resolve(actual()).$1, ResolvedOccurrence.unresolved);
    },
  );
  test(
    'event occurrence, integer pushes and moneyline tie rules are separate',
    () {
      const total = SavedReviewEvent(
        id: 'total',
        label: 'Over 51',
        kind: ReviewEventKind.totalOver,
        chance: .4,
        basis: 'fixture',
        line: 51,
        fullGameIncludingOvertime: true,
        settlementRulesVerified: true,
        pushAtEquality: true,
      );
      expect(total.resolve(actual()), (
        ResolvedOccurrence.didNotOccur,
        WagerSettlement.push,
      ));
      const win = SavedReviewEvent(
        id: 'win',
        label: 'Home win',
        kind: ReviewEventKind.homeWin,
        chance: .6,
        basis: 'fixture',
        fullGameIncludingOvertime: true,
        settlementRulesVerified: true,
      );
      expect(win.resolve(actual(home: 20, away: 20)), (
        ResolvedOccurrence.didNotOccur,
        WagerSettlement.unresolved,
      ));
      expect(win.resolve(actual()), (
        ResolvedOccurrence.occurred,
        WagerSettlement.won,
      ));
    },
  );
  test(
    'OT and cumulative/per-period inputs reconcile; missing is never zero',
    () {
      const scoring = [
        ObservedPeriod(1, 7, 3),
        ObservedPeriod(2, 3, 7),
        ObservedPeriod(3, 0, 0),
        ObservedPeriod(4, 7, 7),
        ObservedPeriod(5, 6, 0),
      ];
      final a = actual(home: 23, away: 17, periods: scoring, periodCount: 5);
      expect(a.cumulativePeriods!.map((p) => p.home), [7, 10, 10, 17, 23]);
      expect(a.cumulativePeriods!.last.label, 'OT');
      expect(
        actual(
          home: 23,
          away: 17,
          periods: a.cumulativePeriods!,
          periodCount: 5,
          basis: PeriodScoreBasis.cumulative,
        ).cumulativePeriods!.last.home,
        23,
      );
      expect(
        actual(
          home: 23,
          away: 17,
          periods: scoring.take(4).toList(),
          periodCount: 5,
        ).cumulativePeriods,
        isNull,
      );
      expect(
        actual(
          home: 24,
          away: 17,
          periods: scoring,
          periodCount: 5,
        ).cumulativePeriods,
        isNull,
      );
      expect(
        actual(
          periods: const [ObservedPeriod(1, 7, null)],
          periodCount: 4,
        ).cumulativePeriods,
        isNull,
      );
    },
  );
  for (final width in [1440.0, 390.0, 320.0]) {
    testWidgets('review matched/unmatched responsive ${width.toInt()}', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 1100);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final b = await leadBundle();
      final repo = ReviewRepository(
        explorer: testExplorerRepository(),
        receipts: [receipt(b.member.digest)],
        read: (_) => null,
        write: (_, _) => true,
      );
      await pumpReviewPage(
        tester,
        MaterialApp(
          theme: width == 390 ? QuantlayTheme.dark : QuantlayTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: TextScaler.linear(width == 320 ? 2 : 1),
            ),
            child: child!,
          ),
          home: ReviewPage(
            repository: repo,
            actuals: [actual()],
            initialGameId: leadGameId,
          ),
        ),
      );
      expect(find.text('What happened'), findsWidgets);
      expect(find.byKey(const ValueKey('review-range')), findsOneWidget);
      await tester.ensureVisible(find.text('Score margin'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Score margin'));
      await tester.pumpAndSettle();
      expect(find.text('KC − DEN points'), findsWidgets);
      await tester.ensureVisible(find.text('View quarter details'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View quarter details'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Quarter scores are not fully sourced'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'compact outlying actual stays on the chart when the measure changes',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final b = await leadBundle();
      final repo = ReviewRepository(
        explorer: testExplorerRepository(),
        receipts: [receipt(b.member.digest)],
        read: (_) => null,
        write: (_, _) => true,
      );
      await pumpReviewPage(
        tester,
        MaterialApp(
          theme: QuantlayTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: TextScaler.linear(2),
            ),
            child: child!,
          ),
          home: ReviewPage(
            repository: repo,
            actuals: [actual(home: 85, away: 10)],
            initialGameId: leadGameId,
          ),
        ),
      );
      for (final measure in ['Total points', 'Score margin']) {
        await tester.ensureVisible(find.text(measure));
        await tester.pumpAndSettle();
        await tester.tap(find.text(measure));
        await tester.pumpAndSettle();
        final range = tester.widget<ReviewRange>(find.byType(ReviewRange));
        expect(range.actual, greaterThan(range.distribution.quantile(.9)));
        expect(
          range.distribution.domain(range.actual).$2,
          greaterThan(range.actual),
        );
        final label = find.text('Actual ${range.actual}');
        await tester.ensureVisible(label);
        await tester.pumpAndSettle();
        final rect = tester.getRect(label);
        expect(rect.left, greaterThanOrEqualTo(16));
        expect(rect.right, lessThanOrEqualTo(374));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.bottom, lessThanOrEqualTo(844));
        expect(tester.takeException(), isNull);
      }
    },
  );
}
