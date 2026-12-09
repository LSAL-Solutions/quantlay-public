import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/calculations/forecast_calculator.dart';
import 'package:quantlay/features/calculations/forecast_kernel.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/markets/market_controller.dart';
import 'package:quantlay/features/markets/market_population.dart';
import 'package:quantlay/features/markets/market_result.dart';

import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExplorerBundle bundle;
  late MarketPopulation population;
  setUpAll(() async {
    bundle = await leadBundle();
    population = await MarketPopulationRepository(assets: ExplorerTestAssets())
        .load(bundle);
  });
  MarketDefinition total(
    MarketPeriod period,
    MarketComparator comparator,
    double line, {
    MarketSettlement settlement = MarketSettlement.booleanQuestion,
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
  MarketQuery query(
    List<MarketDefinition> definitions, {
    MarketJoin join = MarketJoin.all,
    MarketQuery? parent,
  }) => MarketQuery(
    snapshotKey: bundle.snapshotKey,
    revision: 1,
    join: join,
    population: parent,
    clauses: [
      for (final (i, d) in definitions.indexed)
        MarketClause(id: '$i', definition: d),
    ],
  );
  List<int> oracle(MarketQuery q, {List<int>? within}) {
    if (q.population != null) within = oracle(q.population!, within: within);
    final ids = within?.toSet();
    return [
      for (var i = 0; i < population.paths.length; i++)
        if (ids == null || ids.contains(i))
          if ((() {
            final outcomes = [
              for (final c in q.clauses)
                c.definition.evaluate(population.value(c.definition, i)),
            ];
            if (outcomes.contains(MarketOutcome.unknown) ||
                outcomes.contains(MarketOutcome.voided)) {
              return false;
            }
            return switch (q.join) {
              MarketJoin.all => outcomes.every((o) => o == MarketOutcome.win),
              MarketJoin.any => outcomes.contains(MarketOutcome.win),
              MarketJoin.without =>
                outcomes[0] == MarketOutcome.win &&
                    outcomes[1] == MarketOutcome.loss,
            };
          })())
            i,
    ];
  }

  test('shared kernel retains exact period, team, strict, inclusive and push boundaries', () {
    for (final period in MarketPeriod.values) {
      for (final comparator in MarketComparator.values.where(
        (c) => c != MarketComparator.wins,
      )) {
        final q = query([total(period, comparator, 14)]);
        final result = MarketResult.evaluate(population, q);
        expect(
          result.matching,
          oracle(q),
          reason: '${period.name}/${comparator.name}',
        );
        expect(result.denominator, 8192);
      }
    }
    final push = query([
      total(
        MarketPeriod.fullGame,
        MarketComparator.over,
        40,
        settlement: MarketSettlement.pushAtLine,
      ),
    ]);
    final r = MarketResult.evaluate(population, push);
    expect(r.pushes, population.paths.where((p) => p.total.last == 40).length);
    final home = MarketDefinition.forQuestion(bundle, ExplorerQuestion.homeWin)!;
    for (final join in MarketJoin.values) {
      final q = query(
        [home, total(MarketPeriod.fullGame, MarketComparator.over, 47.5)],
        join: join,
        parent: query([
          total(MarketPeriod.firstHalf, MarketComparator.atLeast, 7),
        ]),
      );
      expect(MarketResult.evaluate(population, q).matching, oracle(q));
    }
  });
  test('native long-lived worker and local cache agree on full rows and compact charts', () async {
    final calculator = ForecastCalculator();
    addTearDown(calculator.dispose);
    for (final threshold in [47.5, 39.5, 47.5]) {
      final q = query([
        total(MarketPeriod.fullGame, MarketComparator.over, threshold),
      ]);
      final request = <String, dynamic>{
        'query': MarketResult.wireQuery(q),
        'measures': [MarketResult.wireDefinition(q.clauses.single.definition)],
      };
      final remote = await calculator.calculate(
        population.calculationKey,
        population.columns,
        request,
      );
      expect(
        ForecastDataset.unpack(remote['matching'] as String, 8192),
        oracle(q),
      );
      expect((remote['matching'] as String).length, lessThan(1400));
      expect(remote['marginCounts'], isNotEmpty);
      final local = population.calculations.calculate(request);
      expect(remote, local);
    }
  });
  test('cache reuse keeps current labels and revisions and never crosses population sources', () {
    final d = total(MarketPeriod.fullGame, MarketComparator.over, 47.5),
        first = query([
          total(MarketPeriod.fullGame, MarketComparator.over, 47.5),
        ]);
    final old = MarketResult.evaluate(population, first);
    final next = MarketQuery(
      snapshotKey: bundle.snapshotKey,
      revision: 22,
      displayLabel: 'Current wording',
      clauses: [MarketClause(id: 'changed-row-id', definition: d)],
    );
    final cached = MarketResult.evaluate(population, next);
    expect(cached.query.revision, 22);
    expect(cached.query.label, 'Current wording');
    expect(identical(cached.matching, old.matching), isTrue);
    final altered = MarketPopulation(
      bundle: bundle,
      paths: population.paths,
      sourceSha256: 'different',
      measures: const {},
    );
    expect(altered.calculationKey, isNot(population.calculationKey));
    expect(identical(altered.calculations, population.calculations), isFalse);
  });
  test('unknown measurements remain excluded under all, any and without', () {
    final partial = MarketPopulation(
      bundle: bundle,
      paths: population.paths,
      sourceSha256: 'partial',
      measures: {
        'RECEPTIONS:test': MarketMeasure(
          key: 'RECEPTIONS:test',
          species: 'RECEPTIONS',
          entity: 'test',
          label: 'Test',
          values: List.generate(8192, (i) => i.isEven ? null : 2),
        ),
      },
    );
    final player = MarketDefinition(
      gameId: leadGameId,
      family: MarketFamily.player,
      period: MarketPeriod.fullGame,
      entity: 'test',
      subject: 'Test',
      species: 'RECEPTIONS',
      comparator: MarketComparator.over,
      line: 1,
    );
    for (final join in MarketJoin.values) {
      final q = query([
        player,
        total(MarketPeriod.fullGame, MarketComparator.over, -1),
      ], join: join);
      final r = MarketResult.evaluate(partial, q);
      expect(r.unknown, 4096);
      expect(r.denominator, 4096);
      expect(r.matching.every((i) => i.isOdd), isTrue);
    }
  });
  test(
    'a late worker reply cannot apply a replaced draft or forecast',
    () async {
      final c = MarketFilterController(backgroundCalculations: true);
      addTearDown(c.dispose);
      addTearDown(ForecastCalculator.shared.dispose);
      c.bind(bundle);
      c.population = population;
      c.replaceQuery(
        query([total(MarketPeriod.q3, MarketComparator.over, 22)]),
      );
      final first = c.applyAsync();
      c.replaceQuery(
        query([total(MarketPeriod.q4, MarketComparator.under, 12)]),
      );
      expect(await first, isFalse);
      expect(c.hasApplied, isFalse);
      final second = c.applyAsync();
      c.bind(null);
      expect(await second, isFalse);
      expect(c.result, isNull);
    },
  );
}
