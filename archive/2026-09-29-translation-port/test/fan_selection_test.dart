import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/game_outcome_explorer.dart';
import 'package:quantlay/features/explorer/game_view.dart';
import 'package:quantlay/features/explorer/path_window.dart';
import 'package:quantlay/features/explorer/path_window_layer.dart';
import 'package:quantlay/features/markets/conditional_market_readings.dart';
import 'package:quantlay/features/markets/game_market_rows.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/markets/market_result.dart';

import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExplorerController c;
  setUp(() async {
    c = ExplorerController(repository: testExplorerRepository());
    await c.load(leadGameId);
    await c.market.load();
  });
  tearDown(() => c.dispose());
  test('inclusive range uses full population and Q3 cumulative score, not Q3 increment', () {
    final view = GameView.fromWindows(c.bundle!, [
      const PathWindow(checkpoint: 2, low: 2, high: 12),
    ]);
    final result = view.evaluate(c.market.population!);
    final expected = c.market.population!.paths
        .where((p) => p.margin[2] >= 2 && p.margin[2] <= 12)
        .map((p) => p.ordinal)
        .toList();
    expect(result.matching, expected);
    expect(result.denominator, 8192);
    expect(result.matching.any((i) => i >= 512), true);
    expect(
      result.matching,
      isNot(
        c.market.population!.paths
            .where(
              (p) =>
                  p.margin[2] - p.margin[1] >= 2 &&
                  p.margin[2] - p.margin[1] <= 12,
            )
            .map((p) => p.ordinal)
            .toList(),
      ),
    );
    expect(view.query.clauses.first.definition.period, MarketPeriod.throughQ3);
  });
  test(
    'two windows are ANDed and save/share reopens the same IDs and count',
    () {
      final windows = [
        const PathWindow(checkpoint: 1, low: 2, high: 12),
        const PathWindow(checkpoint: 4, low: 7, high: 28),
      ];
      final view = GameView.fromWindows(c.bundle!, windows);
      final restored = GameView.decode(view.token);
      expect(restored.query.contentKey, view.query.contentKey);
      final result = restored.evaluate(c.market.population!);
      expect(
        result.matching,
        c.market.population!.paths
            .where(
              (p) =>
                  p.margin[1] >= 2 &&
                  p.margin[1] <= 12 &&
                  p.margin[4] >= 7 &&
                  p.margin[4] <= 28,
            )
            .map((p) => p.ordinal),
      );
      expect(result.denominator, 8192);
      expect(
        () => GameView.fromWindows(c.bundle!, [...windows, windows.first]),
        throwsFormatException,
      );
      final changed =
          jsonDecode(jsonEncode(view.toJson())) as Map<String, dynamic>;
      changed['windowSentence'] = 'Games where the home team has already won';
      expect(
        () => GameView.fromJson(changed).validate(c.market.population!),
        throwsFormatException,
      );
    },
  );
  test('game and player markets re-count the same selected game IDs; thin cohorts give no percentage', () async {
    final view = GameView.fromWindows(c.bundle!, [
      const PathWindow(checkpoint: 1, low: 2, high: 12),
    ]);
    final rows = gameMarketRows(c);
    expect(
      rows.where((r) => r.definition.family == MarketFamily.player),
      isNotEmpty,
    );
    final readings = await ConditionalMarketReadings.load(
      c.market.population!,
      rows,
      view.query,
      background: false,
    );
    final cohort = view.evaluate(c.market.population!).matching;
    expect(readings.selected, cohort.length);
    for (final row in rows) {
      final values = [
        for (final i in cohort)
          row.definition.evaluate(
            c.market.population!.value(row.definition, i),
          ),
      ];
      final result = readings.rows[row.definition.identity]!;
      expect(result.count, values.where((v) => v == MarketOutcome.win).length);
      expect(
        result.total,
        values
            .where(
              (v) => v != MarketOutcome.unknown && v != MarketOutcome.voided,
            )
            .length,
      );
    }
    final thin = GameView.fromWindows(c.bundle!, [
      const PathWindow(checkpoint: 4, low: 110, high: 200),
    ]);
    final thinRows = await ConditionalMarketReadings.load(
      c.market.population!,
      rows,
      thin.query,
      background: false,
    );
    expect(thinRows.selected, lessThan(200));
    expect(thinRows.rows.values.every((v) => v.chance == null), true);
    expect(
      gameMarketRows(c).map((r) => r.definition.identity),
      rows.map((r) => r.definition.identity),
    );
  });
  test('a failed market count leaves neighboring counts available', () {
    final rows = gameMarketRows(c);
    final view = GameView.fromWindows(c.bundle!, [
      const PathWindow(checkpoint: 1, low: 2, high: 12),
    ]);
    final definitions = rows
        .take(2)
        .map((r) => MarketResult.wireDefinition(r.definition))
        .toList();
    final packet = c.market.population!.calculations.calculate({
      'query': MarketResult.wireQuery(view.query),
      'markets': [
        definitions.first,
        {...definitions.first, 'comparator': 'MISSING_OPERATOR'},
        definitions.last,
      ],
    });
    final results = packet['rows'] as List;
    expect(results[0]['count'], isA<int>());
    expect(results[1]['error'], isA<String>());
    expect(results[2]['count'], isA<int>());
  });
  test(
    'worker calculation and direct evaluation agree on cumulative quarters',
    () async {
      final query = GameView.fromWindows(c.bundle!, [
        const PathWindow(checkpoint: 2, low: -7, high: 14),
      ]).query;
      await MarketResult.prepare(c.market.population!, query);
      expect(
        MarketResult.evaluate(c.market.population!, query).matching,
        c.market.population!.paths
            .where((p) => p.margin[2] >= -7 && p.margin[2] <= 14)
            .map((p) => p.ordinal),
      );
    },
  );
  for (final width in [1440.0, 390.0]) {
    testWidgets(
      'fan keeps chart and vertical player markets usable at $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: QuantlayTheme.light,
            home: Scaffold(
              body: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: ListenableBuilder(
                    listenable: c,
                    builder: (_, _) => GameOutcomeExplorer(
                      controller: c,
                      onOpenPath: () {},
                      showAnswer: width > 600,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('game-outcome-plot')), findsOneWidget);
        final shape = tester.getRect(
          find.byKey(const ValueKey('game-outcome-marginal')),
        );
        final fan = tester.getRect(
          find.byKey(const ValueKey('game-outcome-plot')),
        );
        expect(shape.top, greaterThan(fan.bottom));
        expect(find.byType(PathWindowLayer), findsOneWidget);
        expect(
          find.byKey(const ValueKey('market-vertical-carousel')),
          findsOneWidget,
        );
        await tester.ensureVisible(find.byTooltip('Selection controls'));
        await tester.tap(find.byTooltip('Selection controls'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Enter a checkpoint range'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Apply range'));
        await tester.pumpAndSettle();
        expect(c.activeView!.windows.length, 1);
        expect(c.questionLabel, contains('at halftime'));
        expect(
          c.fullCount,
          c.market.population!.paths
              .where((p) => p.margin[1] >= 2 && p.margin[1] <= 12)
              .length,
        );
        if (width > 1000) {
          final target = tester.getRect(
            find.byKey(const ValueKey('fan-brush-target')),
          );
          await tester.dragFrom(
            Offset(
              target.left + target.width * .64,
              target.top + target.height * .4,
            ),
            const Offset(0, 50),
          );
          await tester.pumpAndSettle();
          expect(c.activeView!.windows.length, 2);
          expect(c.activeView!.windows.last.checkpoint, 2);
        }

        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      },
    );
  }
}
