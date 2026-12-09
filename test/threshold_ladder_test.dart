
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/finding_threshold_ladder.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/markets/market_population.dart';
import 'package:quantlay/features/markets/market_result.dart';
import 'package:quantlay/features/markets/market_threshold_ladder.dart';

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
      'No prices yet',
      'No prices for this question yet.',
    ));
    expect(words(CurvePrices.coming), (
      'Prices coming',
      'Prices for this question are on their way.',
    ));
    expect(words(CurvePrices.failed), (null, 'The call did not return.'));
    expect(words(CurvePrices.interpolated, nearest: ['−10.5', '−3.5']), (
      'Nearest quoted line',
      'No price at −7. The nearest quoted lines are −10.5 and −3.5, shown hollow.',
    ));
    expect(
      words(CurvePrices.priced, quoted: 3, at: DateTime(2026, 9, 24, 8, 42)),
      ('Quoted · 08:42', 'Three quoted lines on this curve. Price as of 08:42.'),
    );
    expect(words(CurvePrices.notPriced), (
      'Not priced',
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
