
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/markets/game_market_rows.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/markets/market_question_families.dart';

import 'support/explorer_fixture.dart';

MarketDefinition definition(
  String species,
  double line, {
  String entity = 'G',
  String subject = 'Game',
  MarketComparator comparator = MarketComparator.over,
  MarketPeriod period = MarketPeriod.fullGame,
  MarketSettlement settlement = MarketSettlement.booleanQuestion,
}) => MarketDefinition(
  gameId: '2026_03_LA_DEN',
  family: familyOfSpecies(species, entity),
  period: period,
  entity: entity,
  subject: subject,
  species: species,
  comparator: comparator,
  line: line,
  settlement: settlement,
);
GameMarketRow saved(MarketDefinition d, List<int> values, {double? price}) =>
    GameMarketRow(
      definition: d,
      count: values.where((v) => d.evaluate(v) == MarketOutcome.win).length,
      total: values.length,
      values: values,
      fairPriceChance: price,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('hundreds of score cells form one question; true modal score need not be quoted', () {
    final values = [17010, 20023, 24017, 24017, 24017];
    final rows = [
      for (var i = 0; i < 400; i++)
        saved(
          definition(
            'EXACT_SCORE',
            i.toDouble(),
            comparator: MarketComparator.equals,
          ),
          values,
        ),
    ];
    final question = groupMarketQuestions(rows).single;
    expect(question.exactScore, true);
    expect(question.definition.line, 24017);
    expect(question.count, 3);
    expect(question.total, 5);
    expect(question.modelPercent(), '3 / 5');
    expect(question.grid!.at(24, 17)!.count, 3);
    expect(question.grid!.at(17, 24), isNull);
    expect(question.grid!.cells.fold(0, (int n, c) => n + c.count!), 5);
    expect(question.grid!.modeIdentified, true);
    expect(rows.every((r) => question.members.contains(r)), true);
  });
  test('one family retains periods, sides, settlements, player measures and exact prices', () {
    final rows = <GameMarketRow>[];
    for (final entity in ['A', 'H']) {
      for (final period in [MarketPeriod.fullGame, MarketPeriod.firstHalf]) {
        for (var i = -20; i <= 20; i++) {
          rows.add(
            saved(
              definition(
                'SPREAD',
                i.toDouble(),
                entity: entity,
                period: period,
              ),
              [-7, 0, 3, 7],
            ),
          );
        }
      }
    }
    for (final metric in ['RECEPTIONS', 'RECEIVING_YARDS']) {
      for (var i = 1; i < 20; i++) {
        rows.add(
          saved(
            definition(
              metric,
              i.toDouble(),
              entity: '00-123',
              subject: 'Player',
            ),
            [0, 3, 7, 8],
          ),
        );
      }
    }
    final push = saved(
      definition(
        'SPREAD',
        3,
        entity: 'H',
        settlement: MarketSettlement.pushAtLine,
      ),
      [-7, 0, 3, 7],
    );
    rows.add(push);
    final groups = groupMarketQuestions(rows);
    expect(groups.length, 2);
    expect(groups.fold(0, (int n, g) => n + g.members.length), rows.length);
    final player = groups.singleWhere((r) => playerQuestion(r.definition));
    expect(player.parameters.length, 2);
    final margin = groups.singleWhere((r) => r.definition.species == 'SPREAD');
    expect(margin.parameters.length, 5);
    expect(
      margin.read(push.definition).definition.settlement,
      MarketSettlement.pushAtLine,
    );
    final moved = margin.read(push.definition.at(1));
    expect(moved.count, 2);
    expect(moved.total, 4);
    expect(moved.priceChance, isNull);
    expect(moved.difference, isNull);
  });
  test('gaps need two point probabilities, not unresolved support or a moved quote', () {
    final d = definition('TOTAL', 47.5);
    GameMarketRow bounds((double, double) range) => GameMarketRow(
      definition: d,
      count: 0,
      total: 0,
      values: const [],
      bounds: range,
      fairPriceChance: .5,
    );
    expect(bounds((.01, .99)).modelPercent(), 'Unresolved');
    expect(bounds((.01, .99)).difference, isNull);
    expect(bounds((.01, .99)).massBoundsLabel(), '1.00–99.00%');
    expect(bounds((.4, .4)).modelPercent(), '40.0%');
    expect(bounds((.4, .4)).difference, closeTo(-10, 1e-10));
    final uniform = saved(d, [20, 40, 48, 51], price: .4);
    expect(uniform.difference, closeTo(10, 1e-10));
    final question = groupMarketQuestions([uniform]).single;
    expect(question.read(d.at(49.5)).priceChance, isNull);
    expect(question.read(d.at(49.5)).chance, .25);
    final active = question.atSelection(d.at(49.5));
    expect(active.definition.line, 49.5);
    expect(active.chance, .25);
    expect(active.priceChance, isNull);
    expect(active.members, same(question.members));
    expect(active.atSelection(definition('TEAM_TOTAL', 49.5, entity: 'A')), same(active));
  });
  test('search returns families while matching hidden parameters and player measures', () {
    final rows = [
      for (final score in [20023, 24017, 17020])
        saved(definition('EXACT_SCORE', score.toDouble(),
          subject: 'DEN ${score ~/ 1000}, LA ${score % 1000}',
          comparator: MarketComparator.equals), [20023, 24017]),
      saved(definition('RECEPTIONS', 4.5, entity: '00-123', subject: 'Courtland Sutton'), [2, 6]),
      saved(definition('RECEIVING_YARDS', 70.5, entity: '00-123', subject: 'Courtland Sutton',
        period: MarketPeriod.firstHalf), [30, 100]),
    ];
    final questions = groupMarketQuestions(rows);
    expect(questions.where((q) => q.matchesSearch('')).length, 2);
    expect(questions.where((q) => q.matchesSearch('EXACT score')).length, 1);
    expect(questions.where((q) => q.matchesSearch('Sutton yards')).single.members.length, 2);
    expect(questions.where((q) => q.matchesSearch('Sutton first half')).length, 1);
    expect(questions.where((q) => q.matchesSearch('not a real player')), isEmpty);
  });
  test('joint score bins merge repeated endpoints without dropping their mass', () {
    final grid = ScoreGridData([
      const ScoreGridCell(24, 17, .10, 1),
      const ScoreGridCell(24, 17, .20, 2),
      const ScoreGridCell(17, 24, .05, 1),
    ], total: 10, unresolved: .65);
    expect(grid.cells.length, 2);
    expect(grid.at(24, 17)!.mass, closeTo(.30, 1e-12));
    expect(grid.at(24, 17)!.count, 3);
    expect(grid.cells.fold(0.0, (double n, cell) => n + cell.mass) + grid.unresolved, closeTo(1, 1e-12));
    expect(grid.modeIdentified, false);
  });
  test(
    'existing uniform population still provides exact counts and usable gaps',
    () async {
      final c = ExplorerController(repository: testExplorerRepository());
      addTearDown(c.dispose);
      await c.load(leadGameId);
      await c.market.load();
      final rows = gameMarketRows(c), groups = gameMarketQuestions(c);
      final selectable = groups.firstWhere((r) => r.total > 0);
      expect(await c.selectMarket(selectable.definition), true);
      expect(c.selectedDefinition!.identity, selectable.definition.identity);
      expect(c.fullCount, selectable.count);
      final represented = groups
          .expand((g) => g.members)
          .map((r) => r.definition.identity)
          .toSet();
      expect(
        rows.every((r) => represented.contains(r.definition.identity)),
        true,
      );
      for (final group in groups) {
        final row = group.anchor;
        if (row.total == 0) continue;
        expect(
          row.count,
          row.values
              .where((v) => row.definition.evaluate(v) == MarketOutcome.win)
              .length,
        );
        if (row.priceChance != null) {
          expect(
            row.difference,
            closeTo((row.chance! - row.priceChance!) * 100, 1e-10),
          );
        }
      }
    },
  );
}
