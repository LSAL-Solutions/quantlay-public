import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/markets/market_controller.dart';
import 'package:quantlay/features/markets/market_population.dart';
import 'package:quantlay/features/markets/market_result.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExplorerBundle bundle;
  late MarketPopulation population;
  setUpAll(() async {
    // The spread asks at the game's own line: DraftKings' KC −2.5.
    rememberPulledLines();
    bundle = await leadBundle();
    population = await MarketPopulationRepository(assets: ExplorerTestAssets())
        .load(bundle);
  });
  MarketDefinition total(
    double line, {
    MarketComparator comparator = MarketComparator.over,
    MarketSettlement settlement = MarketSettlement.booleanQuestion,
    MarketPeriod period = MarketPeriod.fullGame,
  }) => MarketDefinition(
    gameId: leadGameId,
    family: MarketFamily.total,
    period: period,
    entity: 'G',
    subject: 'Game',
    species: 'TOTAL',
    comparator: comparator,
    line: line,
    settlement: settlement,
  );
  MarketClause clause(MarketDefinition d, [String id = 'a']) =>
      MarketClause(id: id, definition: d);
  MarketQuery query(List<MarketClause> clauses) => MarketQuery(
    snapshotKey: bundle.snapshotKey,
    revision: 1,
    clauses: clauses,
  );

  test('threshold curves preserve strict/inclusive boundaries and hold other rows fixed', () {
    for (final comparator in [
      MarketComparator.over,
      MarketComparator.under,
      MarketComparator.atLeast,
      MarketComparator.atMost,
    ]) {
      final target = clause(total(40, comparator: comparator));
      final other = clause(
        MarketDefinition.forQuestion(bundle, ExplorerQuestion.homeBySeven)!,
        'b',
      );
      final result = MarketResult.evaluate(population, query([target, other]));
      final series = MarketThresholdSeries(result, target);
      expect(
        series.stepBefore,
        {MarketComparator.atLeast, MarketComparator.under}.contains(comparator),
      );
      for (final line in [39.0, 40.0, 40.5, 41.0]) {
        expect(
          series.chanceAt(line),
          result.alternative(target.id, target.definition.at(line)).chance,
        );
      }
    }
  });
  test(
    'unknown-only coverage is unavailable, not zero; scorer offers fail closed',
    () {
      final partial = MarketPopulation(
        bundle: bundle,
        paths: population.paths,
        sourceSha256: 'test-only',
        measures: {
          'RECEPTIONS:test': MarketMeasure(
            key: 'RECEPTIONS:test',
            species: 'RECEPTIONS',
            entity: 'test',
            label: 'Test',
            values: List.filled(8192, null),
          ),
        },
      );
      final d = MarketDefinition(
        gameId: leadGameId,
        family: MarketFamily.player,
        period: MarketPeriod.fullGame,
        entity: 'test',
        subject: 'Test',
        species: 'RECEPTIONS',
        comparator: MarketComparator.over,
        line: 0,
      );
      final result = MarketResult.evaluate(partial, query([clause(d)]));
      expect(result.chance, isNull);
      expect(result.denominator, 0);
      expect(result.unknown, 8192);
      expect(result.limitation, contains('No eligible games'));
      final scorer = MarketDefinition(
        gameId: leadGameId,
        family: MarketFamily.touchdown,
        period: MarketPeriod.fullGame,
        entity: '00-0039067',
        subject: 'Rashee Rice',
        species: 'ANYTIME_TD',
        comparator: MarketComparator.atLeast,
        line: 1,
        rules: 'fixed_personnel_threshold_v1',
      );
      expect(
        population.unavailable(scorer),
        contains('does not verify sportsbook'),
      );
    },
  );
  test('an empty finite tail does not claim logical impossibility', () {
    final result = MarketResult.evaluate(
      population,
      query([clause(total(10000))]),
    );
    expect(result.denominator, 8192);
    expect(result.count, 0);
    expect(result.limitation, contains('does not establish impossibility'));
  });
  test('every exported world preserves row IDs, full marginals and original forecast digest', () async {
    final repo = testExplorerRepository();
    final markets = MarketPopulationRepository(assets: ExplorerTestAssets());
    for (final member in await repo.catalog()) {
      final b = await repo.load(member.gameId);
      final p = await markets.load(b);
      expect(p.paths.length, b.populationCount);
      expect(p.paths.length, greaterThan(b.paths.length));
      expect(p.bundle.snapshotKey, b.snapshotKey);
      expect(
        p.references.every(
          (r) =>
              r['quote'] == null && r['availability'] == 'archived_reference',
        ),
        isTrue,
      );
    }
  });

  test('single and joint queries count the same real worlds, not sample rows or multiplied marginals', () {
    final spread = MarketDefinition.forQuestion(
      bundle,
      ExplorerQuestion.homeBySeven,
    )!;
    final r = MarketResult.evaluate(
      population,
      query([clause(spread), clause(total(47.5), 'b')]),
    );
    final expected = [
      for (final p in population.paths)
        if (p.margin.last >= 3 && p.total.last > 47.5) p.ordinal,
    ];
    expect(r.matching, expected);
    expect(r.denominator, 8192);
    expect(r.chance, expected.length / 8192);
    final s = MarketResult.evaluate(population, query([clause(spread)]));
    expect(s.count, bundle.countFor(ExplorerQuestion.homeBySeven));
    expect(s.count, 3363);
    expect(
      s.count,
      isNot(bundle.shownFor(ExplorerQuestion.homeBySeven).length),
    );
    final t = MarketResult.evaluate(population, query([clause(total(47.5))]));
    expect(r.chance, isNot(s.chance! * t.chance!));
  });

  test('player conjunction uses admitted shared player rows with strict over versus at least', () {
    MarketDefinition yards(MarketComparator c) => MarketDefinition(
      gameId: leadGameId,
      family: MarketFamily.player,
      period: MarketPeriod.fullGame,
      entity: '00-0039067',
      subject: 'Rashee Rice',
      species: 'RECEIVING_YARDS',
      comparator: c,
      line: 60,
    );
    final over = MarketResult.evaluate(
      population,
      query([clause(yards(MarketComparator.over))]),
    );
    final atLeast = MarketResult.evaluate(
      population,
      query([clause(yards(MarketComparator.atLeast))]),
    );
    final values = population.measures['RECEIVING_YARDS:00-0039067']!.values;
    expect(atLeast.count - over.count, values.where((v) => v == 60).length);
    final joint = MarketResult.evaluate(
      population,
      query([
        clause(total(47.5)),
        clause(yards(MarketComparator.atLeast), 'b'),
      ]),
    );
    expect(joint.matching, [
      for (var i = 0; i < 8192; i++)
        if (population.paths[i].total.last > 47.5 && values[i]! >= 60) i,
    ]);
  });

  test('integer pushes remain separate from losses and unknowns', () {
    final r = MarketResult.evaluate(
      population,
      query([clause(total(40, settlement: MarketSettlement.pushAtLine))]),
    );
    expect(r.pushes, population.paths.where((p) => p.total.last == 40).length);
    expect(
      r.settlements[MarketOutcome.loss],
      population.paths.where((p) => p.total.last < 40).length,
    );
    expect(r.denominator, 8192);
    expect(r.chance, r.count / 8192); // unconditional, includes push mass.
    expect(r.settlements.values.fold(0, (a, b) => a + b), 8192);
  });

  test('partial coverage is scoped explicitly; missing values are neither zeros nor losses', () {
    final partial = MarketPopulation(
      bundle: bundle,
      paths: population.paths,
      sourceSha256: 'test-only',
      measures: {
        'RECEPTIONS:test': MarketMeasure(
          key: 'RECEPTIONS:test',
          species: 'RECEPTIONS',
          entity: 'test',
          label: 'Test fixture',
          values: [2, 0, ...List<int?>.filled(8190, null)],
        ),
      },
    );
    final d = MarketDefinition(
      gameId: leadGameId,
      family: MarketFamily.player,
      period: MarketPeriod.fullGame,
      entity: 'test',
      subject: 'Test fixture',
      species: 'RECEPTIONS',
      comparator: MarketComparator.atLeast,
      line: 1,
    );
    final r = MarketResult.evaluate(partial, query([clause(d)]));
    expect(r.count, 1);
    expect(r.denominator, 2);
    expect(r.unknown, 8190);
    expect(r.chance, .5);
    expect(r.limitation, contains('8190 unknown'));
  });

  test('quarter/half scopes and OT use actual scores', () {
    for (var i = 0; i < 8192; i++) {
      final p = population.paths[i];
      expect(
        population.value(total(0, period: MarketPeriod.q2), i),
        p.total[1] - p.total[0],
      );
      expect(
        population.value(total(0, period: MarketPeriod.firstHalf), i),
        p.total[1],
      );
      expect(
        population.value(total(0, period: MarketPeriod.regulation), i),
        p.total[3],
      );
      expect(population.value(total(0), i), p.total[4]);
    }
  });

  test('unsupported player, period, participation or settlement refuses evaluation', () {
    for (final d in [
      MarketDefinition(
        gameId: leadGameId,
        family: MarketFamily.player,
        period: MarketPeriod.fullGame,
        entity: 'missing',
        subject: 'Unserved player',
        species: 'RECEIVING_YARDS',
        comparator: MarketComparator.over,
        line: 60,
      ),
      MarketDefinition(
        gameId: leadGameId,
        family: MarketFamily.player,
        period: MarketPeriod.firstHalf,
        entity: '00-0039067',
        subject: 'Rashee Rice',
        species: 'RECEIVING_YARDS',
        comparator: MarketComparator.over,
        line: 60,
      ),
      MarketDefinition(
        gameId: leadGameId,
        family: MarketFamily.total,
        period: MarketPeriod.fullGame,
        entity: 'G',
        subject: 'Game',
        species: 'TOTAL',
        comparator: MarketComparator.over,
        line: 40,
        rules: 'unknown_provider_rule',
      ),
    ]) {
      expect(population.unavailable(d), isNotNull);
      expect(
        () => MarketResult.evaluate(population, query([clause(d)])),
        throwsFormatException,
      );
    }
  });

  test('contradictions return zero with an unchanged denominator', () {
    final r = MarketResult.evaluate(
      population,
      query([
        clause(total(50)),
        clause(total(40, comparator: MarketComparator.under), 'b'),
      ]),
    );
    expect(r.count, 0);
    expect(r.denominator, 8192);
    expect(r.limitation, contains('Total over 50 AND Total under 40'));
    expect(r.limitation, contains('No integer outcome can satisfy both'));
  });

  test('distribution comparison conserves counts on fixed bins and alternate replaces one row', () {
    final r = MarketResult.evaluate(
      population,
      query([
        clause(total(47.5)),
        clause(
          MarketDefinition.forQuestion(bundle, ExplorerQuestion.homeBySeven)!,
          'spread',
        ),
      ]),
    );
    final alt = r.alternative('a', total(51.5));
    expect(alt.query.clauses.length, 2);
    expect(
      alt.query.clauses.last.definition.identity,
      r.query.clauses.last.definition.identity,
    );
    for (final result in [r, alt]) {
      final data = MarketDistribution.fromResult(result, total(47.5));
      expect(data.bins.fold(0, (s, b) => s + b.all), result.denominator);
      expect(data.bins.fold(0, (s, b) => s + b.matching), result.count);
      expect(
        data.bins.map((b) => (b.lower, b.upper)),
        MarketDistribution.fromResult(
          r,
          total(47.5),
        ).bins.map((b) => (b.lower, b.upper)),
      );
    }
  });

  test('draft/apply, row replacement, and ordinary dismissal preserve the applied question', () async {
    final c = MarketFilterController(repository: _Immediate(population));
    addTearDown(c.dispose);
    c.bind(bundle);
    await c.load();
    c.putDraft(clause(total(47.5)));
    expect(c.dirty, isTrue);
    expect(c.result!.count, 8192); // preview never drives the applied plot.
    final preview = c.preview!.count;
    c.apply();
    expect(c.result!.count, preview);
    c.putDraft(clause(total(60)));
    expect(c.draftClauses.length, 1);
    c.openDraft();
    expect(c.draftClauses.single.definition.line, 60);
    expect(c.result!.count, preview);
    c.discardDraft();
    expect(c.draftClauses.single.definition.line, 47.5);
    c.clear();
    expect(c.result!.count, 8192);
  });

  test('stale population replies cannot bind to a new game', () async {
    final slow = _Delayed();
    final c = MarketFilterController(repository: slow);
    addTearDown(c.dispose);
    c.bind(bundle);
    final loading = c.load();
    c.bind(await testExplorerRepository().load('2026_01_ATL_PIT'));
    slow.pending.complete(population);
    await loading;
    expect(c.population, isNull);
    expect(c.result, isNull);
    expect(c.bundle!.member.gameId, '2026_01_ATL_PIT');
  });

  test('a population landing under hold publishes on release, loading until then, in one notice', () async {
    final slow = _Delayed();
    final c = MarketFilterController(repository: slow);
    addTearDown(c.dispose);
    c.bind(bundle);
    final loading = c.load();
    expect(c.loading, true);
    expect(c.loadPopulation.running, true);
    c.hold = true;
    slow.pending.complete(population);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(c.population, isNull, reason: 'held until the gesture ends');
    expect(c.loading, true);
    var notices = 0;
    c.addListener(() => notices++);
    c.hold = false;
    await loading;
    expect(c.population, same(population));
    expect(c.loading, false);
    expect(c.loadPopulation.completed, true);
    expect(notices, 2, reason: "the hold's own notice, then the arrival with the read's end");
  });

  test('a read that fails leaves the rows their reason, and load asks again', () async {
    final flaky = _Flaky(population);
    final c = MarketFilterController(repository: flaky);
    addTearDown(c.dispose);
    c.bind(bundle);
    await c.load();
    expect(c.loading, false);
    expect(c.population, isNull);
    expect(c.loadPopulation.error, true);
    expect(c.error, contains('unavailable'));
    flaky.fail = false;
    await c.load();
    expect(c.population, same(population));
    expect(c.error, isNull);
    expect(c.loadPopulation.completed, true);
  });

  test('quote suspension, new lines and source changes never rewrite applied definitions', () async {
    // A desktop keeps a newer catalog pending beside the one on the page.
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final c = MarketFilterController(repository: _Immediate(population));
    addTearDown(c.dispose);
    c.bind(bundle);
    await c.load();
    final now = DateTime.utc(2026, 9, 18);
    final offer = MarketOffer(
      id: 'test-offer',
      definition: total(47.5),
      source: 'Fixture book',
    );
    MarketQuote price(MarketQuoteStatus status) => MarketQuote(
      id: 'quote-1',
      offerId: offer.id,
      source: offer.source,
      american: 200,
      quotedAt: now,
      status: status,
    );
    c.acceptCatalog(
      MarketCatalog(
        gameId: leadGameId,
        revision: '1',
        asOf: now,
        offers: [offer],
        quotes: [price(MarketQuoteStatus.active)],
      ),
    );
    final selected = MarketClause(
      id: 'a',
      definition: offer.definition,
      offer: offer,
      quote: c.catalog!.quotes.single,
    );
    c.putDraft(selected);
    c.apply();
    final count = c.result!.count;
    c.acceptCatalog(
      MarketCatalog(
        gameId: leadGameId,
        revision: '2',
        asOf: now.add(const Duration(seconds: 30)),
        offers: [
          offer,
          MarketOffer(
            id: 'new-line',
            definition: total(51.5),
            source: offer.source,
          ),
        ],
        quotes: [price(MarketQuoteStatus.suspended)],
      ),
    );
    expect(c.pendingCatalog, isNotNull);
    expect(c.catalog!.offers.length, 1);
    expect(c.quoteStatus(selected, now), contains('suspended'));
    c.refreshCatalog();
    expect(c.catalog!.offers.length, 2);
    expect(c.applied!.clauses.single.definition.line, 47.5);
    expect(c.result!.count, count);
  });

  test('a phone holds one catalog: a newer revision takes the held one\'s place', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final c = MarketFilterController(repository: _Immediate(population));
    addTearDown(c.dispose);
    c.bind(bundle);
    await c.load();
    // Prices are read once a market list's rows are in view, not before.
    expect(c.pricesWanted, isFalse);
    c.wantPrices();
    expect(c.pricesWanted, isTrue);
    final now = DateTime.utc(2026, 9, 18);
    final offer = MarketOffer(
      id: 'test-offer',
      definition: total(47.5),
      source: 'Fixture book',
    );
    MarketQuote price(MarketQuoteStatus status) => MarketQuote(
      id: 'quote-1',
      offerId: offer.id,
      source: offer.source,
      american: 200,
      quotedAt: now,
      status: status,
    );
    MarketCatalog revision(String id, Duration after, MarketQuoteStatus s) =>
        MarketCatalog(
          gameId: leadGameId,
          revision: id,
          asOf: now.add(after),
          offers: [
            offer,
            if (id != '1')
              MarketOffer(
                id: 'new-line',
                definition: total(51.5),
                source: offer.source,
              ),
          ],
          quotes: [price(s)],
        );
    c.acceptCatalog(revision('1', Duration.zero, MarketQuoteStatus.active));
    final selected = MarketClause(
      id: 'a',
      definition: offer.definition,
      offer: offer,
      quote: c.catalog!.quotes.single,
    );
    c.putDraft(selected);
    c.apply();
    final count = c.result!.count;
    c.acceptCatalog(
      revision('2', const Duration(seconds: 30), MarketQuoteStatus.suspended),
    );
    // Never a pending second: the newer one is the one held.
    expect(c.pendingCatalog, isNull);
    expect(c.catalog!.revision, '2');
    expect(c.quoteStatus(selected, now), contains('suspended'));
    expect(c.applied!.clauses.single.definition.line, 47.5);
    expect(c.result!.count, count);
    // Let go before a newer one is read, then replaced by it.
    c.releaseCatalog();
    expect(c.catalog, isNull);
    c.acceptCatalog(
      revision('3', const Duration(minutes: 1), MarketQuoteStatus.active),
    );
    expect(c.catalog!.revision, '3');
    expect(c.applied!.clauses.single.definition.line, 47.5);
    // A game bound anew asks again.
    c.bind(await testExplorerRepository().load('2026_01_ATL_PIT'));
    expect(c.pricesWanted, isFalse);
    expect(c.catalog, isNull);
  });

  test('mutated full population bytes fail source verification', () {
    final index =
        jsonDecode(File('assets/markets/index.json').readAsStringSync()) as Map;
    final entry = (index['games'] as List).firstWhere(
      (m) => m['gameId'] == leadGameId,
    );
    final bytes = File('assets/markets/${entry['path']}').readAsBytesSync();
    bytes[20] = bytes[20] ^ 1;
    expect(
      () => MarketPopulation.decode(bytes, entry['sha256'] as String, bundle),
      throwsFormatException,
    );
  });
}

class _Immediate extends MarketPopulationRepository {
  _Immediate(this.value);
  final MarketPopulation value;
  @override
  Future<MarketPopulation> load(ExplorerBundle b) async => value;
}

class _Delayed extends MarketPopulationRepository {
  final pending = Completer<MarketPopulation>();
  @override
  Future<MarketPopulation> load(ExplorerBundle b) => pending.future;
}

class _Flaky extends MarketPopulationRepository {
  _Flaky(this.value);
  final MarketPopulation value;
  bool fail = true;
  @override
  Future<MarketPopulation> load(ExplorerBundle b) async {
    if (fail) throw StateError('Not this time.');
    return value;
  }
}
