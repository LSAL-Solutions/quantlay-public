import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/game_context_header.dart';
import 'package:quantlay/features/explorer/game_outcome_explorer.dart';
import 'package:quantlay/features/explorer/game_outcome_model.dart';
import 'package:quantlay/features/explorer/game_view_builder.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/markets/market_result.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/features/venue/weather_scene_size.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

Future<ExplorerController> loaded() async {
  final c = ExplorerController(repository: testExplorerRepository());
  await c.load(leadGameId);
  await c.market.load();
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The quick questions ask at the game's own lines (support/game_lines_fixture.dart).
  setUpAll(rememberPulledLines);
  test('all zones use the exact population and hover preserves the committed question', () async {
    final c = await loaded();
    addTearDown(c.dispose);
    c.choose(ExplorerQuestion.homeBySeven);
    final questions = GameRailQuestion.forGame(c.bundle!);
    final total = questions.singleWhere((q) => q.id == 'over');
    final data = GameOutcomeData(c, preview: total);
    expect(
      data.selectedMass!.fold<int>(0, (n, m) => n + m.count),
      total.count(c),
    );
    expect(data.shown, c.bundle!.shownFor(ExplorerQuestion.over));
    expect(c.question, ExplorerQuestion.homeBySeven);
    expect(c.fullCount, 3363);
    expect(data.domain, GameOutcomeData(c).domain);
    // The spread at the game's own line, KC −2.5.
    expect(GameOutcomeData(c).threshold, 2.5);
    expect(data.threshold, isNull);

    final pair = [questions[1], total];
    final result = combinedRailResult(c, pair)!;
    final expected = c.market.population!.paths
        .where((p) => p.margin.last >= 3 && p.total.last > 42.5)
        .map((p) => p.ordinal)
        .toList();
    expect(result.matching, expected);
    expect(result.denominator, c.bundle!.populationCount);
    expect(
      result.count,
      greaterThan(
        result.matching.where((i) => i < c.bundle!.paths.length).length,
      ),
    );
    c.market.replaceDraft(combinedRailQuery(c.bundle!, pair).clauses);
    c.market.apply();
    final applied = GameOutcomeData(c);
    expect(
      applied.selectedMass!.fold<int>(0, (n, m) => n + m.count),
      result.count,
    );
    expect(applied.shown, c.matching);
  });

  test(
    'overtime is a full-game question counted from retained regulation ties',
    () async {
      final c = await loaded();
      addTearDown(c.dispose);
      final ot = GameRailQuestion.forGame(c.bundle!).last;
      final query = combinedRailQuery(c.bundle!, [ot]);
      final result = MarketResult.evaluate(c.market.population!, query);
      expect(
        result.matching,
        c.market.population!.paths
            .where((p) => p.margin[3] == 0)
            .map((p) => p.ordinal),
      );
      expect(result.count, ot.count(c));
      expect(result.denominator, 8192);
      final invalid = MarketDefinition(
        gameId: leadGameId,
        family: MarketFamily.total,
        period: MarketPeriod.firstHalf,
        entity: 'G',
        subject: 'Game',
        species: 'OVERTIME',
        comparator: MarketComparator.atLeast,
        line: 1,
      );
      expect(c.market.population!.unavailable(invalid), isNotNull);
    },
  );

  testWidgets(
    'selection text opens Create view; preview is separate and can resume',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = await loaded();
      c.choose(ExplorerQuestion.over);
      final original = c.fullCount;
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: ListenableBuilder(
                listenable: c,
                builder: (_, _) =>
                    GameOutcomeExplorer(controller: c, onOpenPath: () {}),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final create = find.text('Create a view · ⌘K');
      await tester.ensureVisible(create);
      await tester.tap(create);
      await tester.pumpAndSettle();
      expect(find.byType(GameViewBuilder), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('view-preview')));
      await tester.tap(find.byKey(const ValueKey('view-preview')));
      await tester.pumpAndSettle();
      expect(find.byType(GameViewBuilder), findsNothing);
      expect(c.fullCount, original);
      final review = find.text('Review & add · ⌘K');
      await tester.ensureVisible(review);
      await tester.tap(review);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('view-add')));
      await tester.tap(find.byKey(const ValueKey('view-add')));
      await tester.pumpAndSettle();
      expect(c.activeView, isNotNull);
      expect(c.views.forGame(c.bundle!), hasLength(1));
      expect(c.fullCount, original);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );

  for (final (size, scale) in [
    (const Size(1512, 850), 1.0),
    (const Size(390, 844), 1.0),
    (const Size(700, 900), 2.0),
  ]) {
    testWidgets(
      'header collapses to the forecast strip and chart reflows at $size / $scale',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final c = await loaded();
        final scroll = ScrollController();
        await tester.pumpWidget(
          MaterialApp(
            theme: QuantlayTheme.dark,
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: TextScaler.linear(scale),
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  controller: scroll,
                  child: Column(
                    children: [
                      GameContextHeader(
                        controller: c,
                        child: GameOutcomeExplorer(
                          controller: c,
                          onOpenPath: () {},
                        ),
                      ),
                      const SizedBox(height: 2000),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('game-context-filter')), findsNothing);
        expect(find.byKey(const ValueKey('game-context-share')), findsNothing);
        final headerTheme = const QuantlayHeroHeaderTheme().forReader(
          size.width,
          scale,
        );
        expect(
          tester
              .getSize(find.byKey(const ValueKey('game-context-header')))
              .height,
          (size.width < 760
                  ? headerTheme.compactExtent(narrow: size.width / scale < 650)
                  : headerTheme.fullHeight) *
              scale,
        );
        scroll.jumpTo(160 * scale);
        await tester.pumpAndSettle();
        expect(
          tester
              .getSize(find.byKey(const ValueKey('game-context-header')))
              .height,
          WeatherSceneLayout.scrolled(
                size.width < 760 ? headerTheme.collapseDistance : 160,
                theme: headerTheme,
              ).extent(narrow: size.width / scale < 650) *
              scale,
        );
        scroll.jumpTo(220 * scale);
        await tester.pumpAndSettle();
        expect(
          tester
              .getSize(find.byKey(const ValueKey('game-context-header')))
              .height,
          WeatherSceneLayout.scrolled(
                size.width < 760 ? headerTheme.collapseDistance : 220,
                theme: headerTheme,
              ).extent(narrow: size.width / scale < 650) *
              scale,
        );
        expect(
          find.byKey(const ValueKey('game-scene-kickoff')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('game-scene-conditions')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('featured-weather-stages')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        scroll.dispose();
        c.dispose();
      },
    );
  }
}
