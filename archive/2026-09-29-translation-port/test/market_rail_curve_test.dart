import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/homepage/calibrated_gap.dart';
import 'package:quantlay/features/markets/game_market_rail.dart';
import 'package:quantlay/features/markets/game_market_rows.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/markets/market_rail_curve.dart';
import 'package:quantlay/features/markets/market_rail_expansion.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';
import 'support/mock_gap_slate.dart';

void main() {
  // The spread asks at DraftKings' KC −2.5: KC by 3 or more.
  setUp(rememberPulledLines);
  const values = [-3, -1, 0, 1, 3, 3, 7, 10];
  MarketDefinition definition(
    double line, {
    MarketComparator comparator = MarketComparator.over,
    MarketSettlement settlement = MarketSettlement.booleanQuestion,
    bool player = false,
  }) => MarketDefinition(
    gameId: 'game',
    family: player ? MarketFamily.player : MarketFamily.spread,
    period: MarketPeriod.fullGame,
    entity: 'H',
    subject: 'KC',
    species: player ? 'RUSH_YARDS' : 'SPREAD',
    comparator: comparator,
    line: line,
    settlement: settlement,
  );
  GameMarketRow row(MarketDefinition d, {double? price}) => GameMarketRow(
    definition: d,
    total: values.length,
    values: values,
    count: values.where((v) => d.evaluate(v) == MarketOutcome.win).length,
    fairPriceChance: price,
  );
  test(
    'both charts use exact outcomes, including ties and push settlement',
    () {
      for (final comparator in [
        MarketComparator.over,
        MarketComparator.under,
        MarketComparator.atLeast,
        MarketComparator.atMost,
      ]) {
        for (final settlement in [
          MarketSettlement.booleanQuestion,
          MarketSettlement.pushAtLine,
        ]) {
          final d = definition(
            3,
            comparator: comparator,
            settlement: settlement,
          );
          final curve = MarketRailCurve(row(d));
          expect(curve.histogram(4).reduce((a, b) => a + b), values.length);
          for (final threshold in [-3.0, 0.0, 2.5, 3.0, 10.0]) {
            final expected = values
                .where((v) => d.at(threshold).evaluate(v) == MarketOutcome.win)
                .length;
            expect(curve.countAt(threshold), expected);
            expect(curve.chanceAt(threshold), expected / values.length);
          }
        }
      }
    },
  );
  test('steps respect measurement, bounds, and the fixed opening quote', () {
    final opening = row(definition(6.5), price: .26);
    final curve = MarketRailCurve(opening, selected: definition(3));
    expect(curve.bookLine, 6.5);
    expect(curve.bookChance, .26);
    expect(curve.count, 2);
    expect(curve.difference, closeTo(-1, .001));
    expect(curve.at(5.3).line, 5);
    expect(curve.at(-100).line, values.first);
    expect(curve.at(100).line, values.last);
    expect(MarketRailCurve(opening).advance(1), 7);
    expect(MarketRailCurve(opening).advance(-1), 6);
    final player = MarketRailCurve(row(definition(3, player: true)));
    expect(player.at(5.3).line, 5.5);
    expect(player.advance(5), 5.5);
    expect(player.advance(-5), .5);
    expect(player.bookChance, isNull);
    expect(MarketRailCurve.supports(player.definition), isTrue);
    expect(
      MarketRailCurve(
        row(definition(3)),
        selected: player.definition,
      ).definition.family,
      MarketFamily.spread,
    );
  });

  testWidgets(
    'marker synchronizes row and question, resets, and fits both themes',
    (tester) async {
      final c = ExplorerController(repository: testExplorerRepository());
      await c.load(leadGameId);
      c.acceptGapSlate(await mockStateGapSlate(c.repository));
      await c.market.load();
      addTearDown(c.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final sample in [
        (QuantlayTheme.light, 420.0, 1.0),
        (QuantlayTheme.dark, 390.0, 1.0),
        (QuantlayTheme.light, 320.0, 1.6),
      ]) {
        tester.view.physicalSize = Size(sample.$2, 1200);
        tester.view.devicePixelRatio = 1;
        final d = MarketDefinition.forQuestion(
          c.bundle!,
          ExplorerQuestion.homeBySeven,
        )!;
        await c.selectMarket(d);
        await tester.pumpWidget(
          MaterialApp(
            theme: sample.$1,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: true,
                textScaler: TextScaler.linear(sample.$3),
              ),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(child: GameMarketRail(controller: c)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(MarketRailCurveChart), findsNothing);
        final all = find.textContaining('All ').first;
        await tester.ensureVisible(all);
        await tester.tap(all);
        await tester.pumpAndSettle();
        final target = find.byKey(ValueKey('market-row:${d.identity}'));
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
        final expansion = find.byKey(const ValueKey('market-rail-expansion'));
        expect(expansion, findsOneWidget);
        expect(
          find.descendant(
            of: expansion,
            matching: find.byType(ButtonStyleButton),
          ),
          findsNothing,
        );
        expect(c.fullCount, 3363);
        MarketRailCurve data() => tester
            .widget<MarketRailCurveChart>(find.byType(MarketRailCurveChart))
            .curve;
        final book = data().bookChance;
        final plot = find.byKey(const ValueKey('market-curve-plot'));
        await tester.ensureVisible(plot);
        await tester.tapAt(tester.getRect(plot).center);
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        final current = c.selectedDefinition!;
        expect(current.identity, isNot(d.identity));
        expect(data().definition.identity, current.identity);
        expect(c.fullCount, data().countAt(current.line!));
        expect(data().bookChance, book);
        expect(data().bookLine, d.line);
        expect(
          tester
              .widget<Text>(
                find.byKey(ValueKey('market-model-number:${d.identity}')),
              )
              .data,
          '${(data().chance * 100).round()}%',
        );
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('market-curve-caption')))
              .data,
          startsWith('${grouped(c.fullCount)} of 8,192'),
        );
        final before = current.line!;
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(c.selectedDefinition!.line, before + 1);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pumpAndSettle();
        expect(c.selectedDefinition!.line, before - 4);
        await tester.ensureVisible(plot);
        await tester.tap(plot);
        await tester.pump(const Duration(milliseconds: 80));
        await tester.tap(plot);
        await tester.pumpAndSettle();
        expect(c.selectedDefinition!.identity, d.identity);
        expect(c.fullCount, 3363);
        expect(data().bookChance, book);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    },
  );

  testWidgets('player expansion uses the same pair and half-yard controls', (
    tester,
  ) async {
    final c = ExplorerController(repository: testExplorerRepository());
    await c.load(leadGameId);
    c.acceptGapSlate(await mockStateGapSlate(c.repository));
    await c.market.load();
    addTearDown(c.dispose);
    final player = gameMarketRows(c).firstWhere(
      (r) =>
          r.definition.family == MarketFamily.player &&
          r.definition.species.endsWith('_YARDS') &&
          r.priceChance != null,
    );
    await c.selectMarket(player.definition);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(child: GameMarketRail(controller: c)),
        ),
      ),
    );
    final target = find.byKey(
      ValueKey('market-row:${player.definition.identity}'),
    );
    await tester.tap(target);
    await tester.pumpAndSettle();
    final plot = find.byKey(const ValueKey('market-curve-plot'));
    await tester.tap(plot);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    final before = c.selectedDefinition!.line!;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(c.selectedDefinition!.line, before + .5);
    final curve = tester
        .widget<MarketRailCurveChart>(find.byType(MarketRailCurveChart))
        .curve;
    expect(curve.bookLine, player.definition.line);
    expect(curve.bookChance, player.priceChance);
    expect(curve.count, c.fullCount);
  });
}
