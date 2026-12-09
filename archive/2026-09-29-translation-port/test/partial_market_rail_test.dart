import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/markets/game_market_carousel.dart';
import 'package:quantlay/features/markets/game_market_rail.dart';
import 'package:quantlay/features/markets/game_market_rows.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/markets/summary_market_read.dart';
import 'package:quantlay/theme.dart';
import 'partial_card_delivery_test.dart' show PartialDeliveryFixture;
import 'partial_card_summary_test.dart' show rememberFixtureLines;
import 'support/explorer_fixture.dart';

MarketCatalog quotes() => MarketCatalog.fromJson(jsonDecode(
  File('test/fixtures/game_companions/la_den_odds.json').readAsStringSync(),
) as Map<String, dynamic>);
Future<ExplorerController> partialController() async {
  // A summary saves no line: its spread and total rows ask at a book's main
  // lines, DEN −6.5 and 21.5, or not at all.
  rememberFixtureLines();
  final c = ExplorerController(repository: testExplorerRepository());
  final f = PartialDeliveryFixture();
  c.registerDeliveries({'2026_03_LA_DEN': f.entry('ready', 2)}, f.read);
  await c.load('2026_03_LA_DEN');
  c.market.acceptCatalog(quotes());
  return c;
}
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('partial catalog keeps player prices and original-mass bounds separate', () async {
    final c = await partialController();
    addTearDown(c.dispose);
    final rows = gameMarketRows(c);
    final corum = rows.firstWhere((r) => r.definition.entity == '00-0039738');
    expect(corum.quote, isNotNull);
    expect(corum.chance, isNull);
    expect(corum.bounds, isNull);
    expect(corum.modelPercent(), 'Unavailable');
    expect(corum.difference, isNull);
    expect(c.market.population, isNull);
    expect(c.market.canApply, false);
    final win = rows.firstWhere((r) => r.definition.entity == 'H' && r.definition.species == 'MONEYLINE');
    expect(win.bounds!.$1, closeTo(.05, 1e-12));
    expect(win.bounds!.$2, closeTo(.85, 1e-12));
    expect(win.chance, isNull);
    expect(win.difference, isNull);
    final read = SummaryMarketRead(c.partialSummary!);
    expect(read.bounds(win.definition.during(MarketPeriod.q1)), isNull);
    final spread = rows.firstWhere((r) => r.definition.species == 'SPREAD');
    expect(spread.definition.line, 6.5);
    expect(read.bounds(spread.definition)!.$1, closeTo(.05, 1e-12));
    expect(read.bounds(spread.definition.at(7.5))!.$1, 0);
    c.market.catalogUnavailable();
    expect(gameMarketRows(c).any((r) => r.quote != null), false);
    expect(gameMarketRows(c).length, 4);
  });
  for (final rail in [false, true]) {
    testWidgets('original ${rail ? 'support rail' : 'market carousel'} accepts partial source', (tester) async {
      tester.view.physicalSize = const Size(1440, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = await partialController();
      addTearDown(c.dispose);
      await tester.pumpWidget(MaterialApp(theme: QuantlayTheme.light,
        home: Scaffold(body: SingleChildScrollView(child: rail
          ? GameMarketRail(controller: c)
          : GameMarketCarousel(controller: c)))));
      await tester.pumpAndSettle();
      expect(rail ? find.byKey(const ValueKey('game-market-rail')) : find.byType(GameMarketCarousel), findsOneWidget);
      expect(find.text(rail ? 'BOOK' : 'BOOK CHANCE'), findsWidgets);
      expect(find.textContaining('NaN'), findsNothing);
      expect(find.textContaining('Infinity'), findsNothing);
      expect(c.market.population, isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
