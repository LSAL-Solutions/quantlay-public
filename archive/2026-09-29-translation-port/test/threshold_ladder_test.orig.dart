import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/finding_threshold_ladder.dart';
import 'package:quantlay/features/explorer/summary_curve_panel.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/markets/market_population.dart';
import 'package:quantlay/features/markets/market_result.dart';
import 'package:quantlay/features/markets/market_threshold_ladder.dart';
import 'package:quantlay/theme.dart';

import 'partial_card_summary_test.dart' as sealed;
import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExplorerBundle bundle;
  late MarketPopulation population;
  setUpAll(() async {
    // The spread asks at DraftKings' KC −2.5: KC by 3 or more.
    rememberPulledLines();
    bundle = await leadBundle();
    population = await MarketPopulationRepository(assets: ExplorerTestAssets())
        .load(bundle);
  });

  MarketDefinition total(
    double line, [
    MarketComparator op = MarketComparator.over,
  ]) => MarketDefinition(
    gameId: leadGameId,
    family: MarketFamily.total,
    period: MarketPeriod.fullGame,
    entity: 'G',
    subject: 'Game',
    species: 'TOTAL',
    comparator: op,
    line: line,
  );
  MarketDefinition getSpread() =>
      MarketDefinition.forQuestion(bundle, ExplorerQuestion.homeBySeven)!;
  MarketQuery query(
    List<MarketClause> clauses, {
    MarketJoin join = MarketJoin.all,
    MarketQuery? parent,
  }) => MarketQuery(
    snapshotKey: bundle.snapshotKey,
    revision: 1,
    clauses: clauses,
    join: join,
    population: parent,
  );
  MarketThresholdLadder ladder(MarketDefinition d) {
    final clause = MarketClause(id: 'threshold', definition: d);
    return MarketThresholdLadder(
      MarketResult.evaluate(population, query([clause])),
      clause,
    );
  }

  test(
    'the spread\'s 3+ has consecutive whole-point neighbours counted over all saved games',
    () {
      final d = getSpread(), steps = ladder(getSpread()).steps;
      expect(steps.map((s) => s.threshold), [1, 2, 3, 4, 5]);
      expect(steps.singleWhere((s) => s.selected).count, 3363);
      expect(
        steps.singleWhere((s) => s.selected).definition.identity,
        d.identity,
      );
      for (final step in steps) {
        expect(
          step.count,
          population.paths.where((p) => p.margin.last >= step.threshold).length,
        );
        expect(step.definition.ladderIdentity, d.ladderIdentity);
        if (!step.selected) {
          expect(step.definition.line, step.definition.line!.roundToDouble());
        }
      }
    },
  );

  test(
    'over, under and inclusive comparisons preserve their exact integer ties',
    () {
      for (final op in [
        MarketComparator.over,
        MarketComparator.under,
        MarketComparator.atLeast,
        MarketComparator.atMost,
      ]) {
        for (final line in [40.0, 40.5]) {
          final d = total(line, op), steps = ladder(total(line, op)).steps;
          expect(steps.length, 5);
          for (final step in steps) {
            final expected = population.paths
                .where(
                  (p) =>
                      op == MarketComparator.over ||
                          op == MarketComparator.atLeast
                      ? p.total.last >= step.threshold
                      : p.total.last <= step.threshold,
                )
                .length;
            expect(step.count, expected);
            expect(step.definition.comparator, op);
          }
          expect(
            steps.singleWhere((s) => s.selected).count,
            population.paths.where((p) => d.matches(p.total.last)).length,
          );
        }
      }
    },
  );

  test('ladders stop at the recorded boundary and omit binary questions', () {
    final high = population.paths
        .map((p) => p.total.last)
        .reduce((a, b) => a > b ? a : b);
    expect(ladder(total(high - 1.0)).steps.map((s) => s.threshold), [
      high - 2,
      high - 1,
      high,
    ]);
    expect(ladder(total(high + 1.0)).steps, isEmpty);
    expect(
      MarketThresholdLadder.supports(
        MarketDefinition(
          gameId: leadGameId,
          family: MarketFamily.total,
          period: MarketPeriod.fullGame,
          entity: 'G',
          subject: 'Game',
          species: 'OVERTIME',
          comparator: MarketComparator.atLeast,
          line: 1,
        ),
      ),
      isFalse,
    );
  });

  test(
    'every alternate preserves AND, OR, WITHOUT and a saved parent population',
    () {
      final target = MarketClause(id: 'margin', definition: getSpread());
      final other = MarketClause(id: 'total', definition: total(60));
      final parent = query([MarketClause(id: 'parent', definition: total(35))]);
      for (final join in MarketJoin.values) {
        final result = MarketResult.evaluate(
          population,
          query([target, other], join: join, parent: parent),
        );
        for (final step in MarketThresholdLadder(result, target).steps) {
          final expected = population.paths.where((p) {
            if (p.total.last <= 35) return false;
            final a = p.margin.last >= step.threshold, b = p.total.last > 60;
            return switch (join) {
              MarketJoin.all => a && b,
              MarketJoin.any => a || b,
              MarketJoin.without => a && !b,
            };
          }).length;
          expect(step.count, expected);
        }
      }
    },
  );

  test(
    'sportsbook sources keep the exact offered alternate and latest status',
    () {
      final d = getSpread();
      final clause = MarketClause(id: 'margin', definition: d);
      final at = DateTime.utc(2026, 9, 20, 12);
      final selected = MarketOffer(
        id: 'selected',
        definition: d,
        source: 'First book',
      );
      final offered = MarketOffer(
        id: 'alternate',
        definition: d.at(3.5),
        source: 'Second book',
      );
      final wrongScope = MarketOffer(
        id: 'half',
        definition: d.at(4.5).during(MarketPeriod.firstHalf),
        source: 'Wrong scope',
      );
      final catalog = MarketCatalog(
        gameId: d.gameId,
        revision: 'test-quotes',
        asOf: at,
        offers: [selected, offered, wrongScope],
        quotes: [
          MarketQuote(
            id: 'old',
            offerId: offered.id,
            source: offered.source,
            american: 120,
            quotedAt: at.subtract(const Duration(minutes: 1)),
            status: MarketQuoteStatus.active,
          ),
          MarketQuote(
            id: 'new',
            offerId: offered.id,
            source: offered.source,
            american: 130,
            quotedAt: at,
            status: MarketQuoteStatus.suspended,
          ),
          MarketQuote(
            id: 'selected-price',
            offerId: selected.id,
            source: selected.source,
            american: -110,
            quotedAt: at,
            status: MarketQuoteStatus.active,
          ),
        ],
      );
      final steps = MarketThresholdLadder(
        MarketResult.evaluate(population, query([clause])),
        clause,
        catalog: catalog,
      ).steps;
      final alternate = steps.singleWhere((s) => s.threshold == 4);
      expect(alternate.definition.identity, offered.definition.identity);
      expect(
        alternate.count,
        population.paths.where((p) => p.margin.last >= 4).length,
      );
      expect(alternate.prices.single.offer.source, 'Second book');
      expect(
        alternate.prices.single.quote!.status,
        MarketQuoteStatus.suspended,
      );
      expect(
        steps.singleWhere((s) => s.selected).prices.single.offer.source,
        'First book',
      );
      expect(
        steps.singleWhere((s) => s.threshold == 5).prices,
        isEmpty,
        reason: 'a price for another period cannot label this line',
      );
    },
  );

  test(
    'prices resolve in one place: a call in flight is coming, an empty one failed',
    () async {
      final c = ExplorerController(repository: testExplorerRepository());
      addTearDown(c.dispose);
      await c.load(leadGameId);
      final m = c.market;
      final gate = Completer<http.Response>();
      final feed = LiveFeedRepository(
        endpoint: Uri.parse('https://local.test/'),
        clock: () => DateTime.utc(2026, 9, 24, 1),
        client: MockClient((_) => gate.future),
      );
      addTearDown(feed.dispose);
      CurvePrices resolve(
        LiveFeedRepository? feed, {
        bool atLine = false,
        bool onCurve = false,
        bool offered = false,
      }) => CurvePrices.resolve(
        m,
        feed,
        leadGameId,
        atLine: atLine,
        onCurve: onCurve,
        offered: offered,
      );
      // No feed, or one whose index does not list the game: none yet.
      expect(resolve(null), CurvePrices.notYet);
      expect(resolve(feed), CurvePrices.notYet);
      feed.accept({
        'object': 'QuantlayLiveFeedV1',
        'lastSuccessAt': '2026-09-24T01:00:00Z',
        'freshForSeconds': 120,
        'healthy': true,
        'reports': [],
        'scores': [],
        'prices': [],
        'marketCatalogIndex': [
          {
            'gameId': leadGameId,
            'revision': 'r1',
            'asOf': '2026-09-24T01:00:00Z',
          },
        ],
      });
      // A phone makes no call until a market list's rows ask for their
      // prices (rows in view), and the curve never begins one; a desktop
      // asks with the game.
      expect(
        resolve(feed),
        m.pricesWanted ? CurvePrices.coming : CurvePrices.notYet,
      );
      m.wantPrices();
      // Listed, and the call is on its way: coming.
      expect(resolve(feed), CurvePrices.coming);
      final call = feed.catalogFor(leadGameId);
      var told = 0;
      CatalogCall.of(m).addListener(() => told++);
      gate.complete(http.Response('unavailable', 503));
      expect(await call, isNull);
      // It came back without a catalog: failed, never still coming.
      expect(told, 1);
      expect(resolve(feed), CurvePrices.failed);
      // A catalog the market holds is read by the curve's own facts.
      m.acceptCatalog(
        MarketCatalog(
          gameId: leadGameId,
          revision: 'r1',
          asOf: DateTime.utc(2026, 9, 24, 1),
          offers: const [],
          quotes: const [],
        ),
      );
      expect(
        resolve(feed, atLine: true, onCurve: true, offered: true),
        CurvePrices.priced,
      );
      expect(
        resolve(feed, onCurve: true, offered: true),
        CurvePrices.interpolated,
      );
      expect(resolve(feed, offered: true), CurvePrices.notYet);
      expect(resolve(feed), CurvePrices.notPriced);
      // Withdrawn from the feed's index: none yet again.
      m.catalogUnavailable();
      expect(resolve(feed, atLine: true), CurvePrices.notYet);
    },
  );

  test(
    'a quick question takes the price the curve admits, from the same catalog',
    () async {
      final c = ExplorerController(repository: testExplorerRepository());
      addTearDown(c.dispose);
      await c.load(leadGameId);
      await c.market.load();
      final b = c.bundle!;
      final d = getSpread();
      final at = DateTime.now().subtract(const Duration(hours: 2));
      MarketCatalog catalog(String revision, MarketQuoteStatus status) =>
          MarketCatalog(
            gameId: leadGameId,
            revision: revision,
            asOf: at,
            offers: [
              MarketOffer(
                id: 'spread',
                definition: d,
                source: 'Fixture sportsbook',
              ),
            ],
            quotes: [
              MarketQuote(
                id: revision,
                offerId: 'spread',
                source: 'Fixture sportsbook',
                american: -150,
                quotedAt: at,
                status: status,
              ),
            ],
          );
      expect(bookPrice(c, ExplorerQuestion.homeBySeven), isNull);
      c.market.acceptCatalog(catalog('open', MarketQuoteStatus.active));
      final price = bookPrice(c, ExplorerQuestion.homeBySeven)!;
      expect(price.american, -150);
      expect(price.hypothetical, isFalse);
      expect(price.matches(b, ExplorerQuestion.homeBySeven), isTrue);
      final reading = MarketLadderReading.of(c, definition: d)!;
      expect(
        reading.book(reading.selected),
        (price.impliedChance * 100).round(),
      );
      expect(
        reading.prices(c, null),
        CurvePrices.priced,
        reason: 'the curve quotes the same line the panels price',
      );
      expect(bookPrice(c, ExplorerQuestion.over), isNull);
      c.market.acceptCatalog(catalog('paused', MarketQuoteStatus.suspended));
      expect(bookPrice(c, ExplorerQuestion.homeBySeven), isNull);
      final paused = MarketLadderReading.of(c, definition: d)!;
      expect(paused.book(paused.selected), isNull);
    },
  );

  testWidgets(
    'the curve and the compact card word the overlay alike through its states',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = ExplorerController(repository: testExplorerRepository());
      addTearDown(c.dispose);
      await c.load(leadGameId);
      await c.market.load();
      c.choose(ExplorerQuestion.homeBySeven);
      final gate = Completer<http.Response>();
      final feed = LiveFeedRepository(
        endpoint: Uri.parse('https://local.test/'),
        clock: () => DateTime.utc(2026, 9, 24, 1),
        client: MockClient((_) => gate.future),
      );
      addTearDown(feed.dispose);
      Future<void> show({required bool withFeed}) async {
        Widget page = SingleChildScrollView(
          child: Column(
            children: [
              MarketModelCard(controller: c),
              MarketCurvePanel(controller: c),
            ],
          ),
        );
        if (withFeed) page = QuantlayLiveScope(repository: feed, child: page);
        await tester.pumpWidget(
          MaterialApp(
            theme: QuantlayTheme.light,
            home: Scaffold(body: page),
          ),
        );
        await tester.pumpAndSettle();
      }

      // No feed: none yet, and no book number or claim beside the count.
      await show(withFeed: false);
      expect(find.text('NO PRICES YET'), findsNWidgets(2));
      expect(find.text('No prices for this question yet.'), findsOneWidget);
      expect(find.text('no book price'), findsNothing);
      expect(find.text('vs'), findsNothing);
      expect(find.textContaining('interpolated'), findsNothing);
      // The feed lists the game: coming while the call is in flight.
      feed.accept({
        'object': 'QuantlayLiveFeedV1',
        'lastSuccessAt': '2026-09-24T01:00:00Z',
        'freshForSeconds': 120,
        'healthy': true,
        'reports': [],
        'scores': [],
        'prices': [],
        'marketCatalogIndex': [
          {
            'gameId': leadGameId,
            'revision': 'r1',
            'asOf': '2026-09-24T01:00:00Z',
          },
        ],
      });
      // A market list's rows are in view: on a phone, prices are read now.
      c.market.wantPrices();
      await show(withFeed: true);
      expect(find.text('PRICES COMING'), findsNWidgets(2));
      expect(
        find.text('Prices for this question are on their way.'),
        findsOneWidget,
      );
      // The call comes back empty: failed, on both, never still coming.
      gate.complete(http.Response('unavailable', 503));
      // The feed's call runs outside the tester's fake clock.
      await tester.runAsync(() => feed.catalogFor(leadGameId));
      await tester.pumpAndSettle();
      expect(find.text('PRICES COMING'), findsNothing);
      expect(find.text('The call did not return.'), findsNWidgets(2));
      // The market takes a catalog that quotes the question's own line.
      final at = DateTime.now();
      final d = getSpread();
      c.market.acceptCatalog(
        MarketCatalog(
          gameId: leadGameId,
          revision: 'r1',
          asOf: at,
          offers: [
            MarketOffer(id: 'spread', definition: d, source: 'Fixture sportsbook'),
          ],
          quotes: [
            MarketQuote(
              id: 'open',
              offerId: 'spread',
              source: 'Fixture sportsbook',
              american: -150,
              quotedAt: at,
              status: MarketQuoteStatus.active,
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      final clock =
          '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
      expect(find.text('QUOTED · $clock'), findsNWidgets(2));
      expect(
        find.text('One quoted line on this curve. Price as of $clock.'),
        findsOneWidget,
      );
      expect(find.text('vs'), findsOneWidget);
      expect(find.text('implied by the book'), findsOneWidget);
      expect(find.text('The call did not return.'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a sealed summary\'s curve reads the market\'s catalog through the same resolver',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const game = '2026_03_LA_DEN';
      final bytes = Uint8List.fromList(
        utf8.encode(jsonEncode(sealed.fixture())),
      );
      final digest = sha256.convert(bytes).toString();
      final c = ExplorerController(repository: testExplorerRepository());
      addTearDown(c.dispose);
      c.registerDeliveries({
        game: {
          'gameId': game,
          'summary': null,
          'partialSummary': {
            'path': 'current_week/data/$digest.json',
            'sha256': digest,
          },
          'paths': {
            'status': 'building',
            'count': 0,
            'target': 2,
            'digest': null,
            'path': null,
          },
        },
      }, (_) async => bytes);
      await c.load(game);
      expect(c.partialSummary?.finalScoreMass, isNotNull);
      final gate = Completer<http.Response>();
      final feed = LiveFeedRepository(
        endpoint: Uri.parse('https://local.test/'),
        clock: () => DateTime.utc(2026, 9, 24, 1),
        client: MockClient((_) => gate.future),
      );
      addTearDown(feed.dispose);
      Future<void> show({required bool withFeed}) async {
        Widget page = SingleChildScrollView(
          child: SummaryCurvePanel(controller: c),
        );
        if (withFeed) page = QuantlayLiveScope(repository: feed, child: page);
        await tester.pumpWidget(
          MaterialApp(theme: QuantlayTheme.light, home: Scaffold(body: page)),
        );
        await tester.pumpAndSettle();
      }

      await show(withFeed: false);
      expect(find.text('NO PRICES YET'), findsOneWidget);
      expect(find.text('No prices for this question yet.'), findsOneWidget);
      feed.accept({
        'object': 'QuantlayLiveFeedV1',
        'lastSuccessAt': '2026-09-24T01:00:00Z',
        'freshForSeconds': 120,
        'healthy': true,
        'reports': [],
        'scores': [],
        'prices': [],
        'marketCatalogIndex': [
          {'gameId': game, 'revision': 'r1', 'asOf': '2026-09-24T01:00:00Z'},
        ],
      });
      // A market list's rows are in view: on a phone, prices are read now.
      c.market.wantPrices();
      await show(withFeed: true);
      expect(find.text('PRICES COMING'), findsOneWidget);
      gate.complete(http.Response('unavailable', 503));
      await tester.runAsync(() => feed.catalogFor(game));
      await tester.pumpAndSettle();
      expect(find.text('PRICES COMING'), findsNothing);
      expect(find.text('The call did not return.'), findsOneWidget);
      // Player props only: the book does not quote the margin.
      c.market.acceptCatalog(
        MarketCatalog.fromJson(
          jsonDecode(
                File(
                  'test/fixtures/game_companions/la_den_odds.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('NOT PRICED'), findsOneWidget);
      expect(
        find.text('No book prices this question. The count stands alone.'),
        findsOneWidget,
      );
      // A newer catalog quotes a main spread before kickoff, DEN −6.5: the
      // summary, which saves no line, now asks DEN by 7 or more at it.
      final at = DateTime(2026, 9, 24, 8, 42);
      final spread = MarketOffer(
        id: 'spread',
        source: 'Fixture sportsbook',
        mainLine: true,
        definition: const MarketDefinition(
          gameId: game,
          family: MarketFamily.spread,
          period: MarketPeriod.fullGame,
          entity: 'H',
          subject: 'DEN',
          species: 'SPREAD',
          comparator: MarketComparator.over,
          line: 6.5,
        ),
      );
      c.market.acceptCatalog(
        MarketCatalog(
          gameId: game,
          revision: 'r2',
          asOf: at,
          offers: [spread],
          quotes: [
            MarketQuote(
              id: 'spread-open',
              offerId: spread.id,
              source: spread.source,
              american: -150,
              quotedAt: at,
              status: MarketQuoteStatus.active,
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      final clock =
          '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
      expect(find.text('QUOTED · $clock'), findsOneWidget);
      expect(
        find.text('One quoted line on this curve. Price as of $clock.'),
        findsOneWidget,
      );
      expect(find.text('implied by the book'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  test('the overlay words are the board\'s, for both curves', () {
    (String?, String) words(
      CurvePrices prices, {
      List<String> nearest = const [],
      int quoted = 0,
      DateTime? at,
    }) => curveOverlayWords(
      prices,
      line: '−7',
      nearest: nearest,
      quoted: quoted,
      at: at,
    );
    expect(words(CurvePrices.notYet), (
      'NO PRICES YET',
      'No prices for this question yet.',
    ));
    expect(words(CurvePrices.coming), (
      'PRICES COMING',
      'Prices for this question are on their way.',
    ));
    expect(words(CurvePrices.failed), (null, 'The call did not return.'));
    expect(words(CurvePrices.interpolated, nearest: ['−10.5', '−3.5']), (
      'NEAREST QUOTED LINE',
      'No price at −7. The nearest quoted lines are −10.5 and −3.5, shown hollow.',
    ));
    expect(
      words(CurvePrices.priced, quoted: 3, at: DateTime(2026, 9, 24, 8, 42)),
      ('QUOTED · 08:42', 'Three quoted lines on this curve. Price as of 08:42.'),
    );
    expect(words(CurvePrices.notPriced), (
      'NOT PRICED',
      'No book prices this question. The count stands alone.',
    ));
  });

  test('moving one threshold retains siblings, parent and dirty draft, but drops the old offer', () async {
    final c = ExplorerController(repository: testExplorerRepository());
    addTearDown(c.dispose);
    await c.load(leadGameId);
    await c.market.load();
    final d = getSpread();
    final offer = MarketOffer(id: 'old-line', definition: d, source: 'test');
    final a = MarketClause(id: 'margin', definition: d, offer: offer);
    final b = MarketClause(id: 'total', definition: total(60));
    final parent = query([MarketClause(id: 'parent', definition: total(35))]);
    c.market.replaceQuery(
      query([a, b], join: MarketJoin.without, parent: parent),
    );
    expect(c.market.apply(), isTrue);
    c.market.putDraft(MarketClause(id: 'total', definition: total(70)));
    final pending = c.market.draft;
    final step = MarketThresholdLadder(
      c.market.result!,
      a,
    ).steps.firstWhere((s) => s.threshold == 4);
    expect(
      await c.moveThreshold(clauseId: 'margin', from: d, to: step.definition),
      isTrue,
    );
    expect(c.fullCount, step.count);
    expect(c.market.applied!.join, MarketJoin.without);
    expect(c.market.applied!.population, parent);
    expect(c.market.applied!.clauses.last, b);
    expect(c.market.applied!.clauses.first.offer, isNull);
    expect(c.market.applied!.clauses.first.quote, isNull);
    expect(c.market.draft, pending);
    expect(c.market.dirty, isTrue);
    expect(
      await c.moveThreshold(clauseId: 'margin', from: d, to: d.at(8)),
      isFalse,
      reason: 'a stale step cannot overwrite the newer threshold',
    );
  });
}
