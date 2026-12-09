import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/homepage/featured_score_range.dart';
import 'package:quantlay/features/markets/market_contract.dart';

import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every hero choice uses full matching scores for P10 and P90', () async {
    final c = ExplorerController(repository: testExplorerRepository());
    addTearDown(c.dispose);
    await c.load(leadGameId);
    await c.market.load();
    final b = c.bundle!, population = c.market.population!;
    for (final q in ExplorerQuestion.values) {
      c.choose(q);
      final range = FeaturedScoreRange.fromController(c);
      final scores =
          population.paths
              .where((p) => b.matches(p, q))
              .map((p) => p.values(b.metricFor(q)).last)
              .toList()
            ..sort();
      expect(range.count, scores.length);
      expect(range.count, greaterThan(b.paths.length));
      expect(range.low, scores[(scores.length * .1).ceil() - 1]);
      expect(range.high, scores[(scores.length * .9).ceil() - 1]);
      expect(range.filtered, q != ExplorerQuestion.all);
    }
  });

  test(
    'combined conditions use the same matching population as the histogram',
    () async {
      final c = ExplorerController(repository: testExplorerRepository());
      addTearDown(c.dispose);
      await c.load(leadGameId);
      await c.market.load();
      final b = c.bundle!;
      for (final q in [ExplorerQuestion.homeWin, ExplorerQuestion.over]) {
        c.market.putDraft(
          MarketClause(
            id: q.name,
            definition: MarketDefinition.forQuestion(b, q)!,
          ),
        );
      }
      expect(c.market.apply(), isTrue);
      final range = FeaturedScoreRange.fromController(c),
          result = c.market.result!;
      final scores =
          result.matching
              .map((i) => result.population.paths[i].values(c.metric).last)
              .toList()
            ..sort();
      expect(range.count, result.count);
      expect(range.low, scores[(scores.length * .1).ceil() - 1]);
      expect(range.high, scores[(scores.length * .9).ceil() - 1]);
      expect(range.filtered, isTrue);

      c.market.replaceDraft([
        MarketClause(
          id: 'impossible',
          definition: MarketDefinition.forQuestion(
            b,
            ExplorerQuestion.over,
          )!.at(999),
        ),
      ]);
      c.market.apply();
      final empty = FeaturedScoreRange.fromController(c);
      expect(empty.count, 0);
      expect(empty.low, isNull);
      expect(empty.high, isNull);
      expect(empty.valueLabel, '—');
    },
  );

  test(
    'a single percentile value is shown once and margins retain their signs',
    () {
      final tied = FeaturedScoreRange(
        metric: ExplorerMetric.total,
        mass: [OutcomeMass(24, 100)],
        filtered: true,
      );
      expect(tied.valueLabel, '24');
      final margin = FeaturedScoreRange(
        metric: ExplorerMetric.margin,
        mass: [OutcomeMass(-7, 50), OutcomeMass(7, 50)],
        filtered: false,
      );
      expect(margin.valueLabel, '−7–+7');
    },
  );
}
