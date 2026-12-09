import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/recorded_path_population.dart';
import 'package:quantlay/features/explorer/recorded_path_field.dart';
import 'package:quantlay/features/markets/recorded_threshold.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/markets/market_population.dart';
import 'package:quantlay/theme.dart';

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
  test(
    'hull and checkpoint counts include saved paths outside the drawing',
    () {
      final index = RecordedPathPopulation.of(
        population.paths,
        ExplorerMetric.margin,
      );
      expect(index.counts[0][0]!.length, 8192);
      final actual = population.paths.expand((p) => [0, ...p.margin]);
      expect(index.domain, (
        actual.reduce(math.min).toDouble(),
        actual.reduce(math.max).toDouble(),
      ));
      for (final mass in bundle.distributions[ExplorerMetric.margin]!) {
        expect(index.counts[5][mass.value]!.length, mass.count);
      }
      expect(
        index.counts[5].values
            .expand((p) => p)
            .any((i) => i >= bundle.paths.length),
        isTrue,
      );
    },
  );
  test('between checkpoints snaps in time without inventing an outcome', () {
    final paths = [
      ExplorerPath(0, [7, 7, 7, 7, 7], [7, 7, 7, 7, 7], false),
      ExplorerPath(1, [-7, -7, -7, -7, -7], [7, 7, 7, 7, 7], false),
    ];
    final index = RecordedPathPopulation.of(paths, ExplorerMetric.margin);
    final lane = RecordedPathLane(
      index,
      const Rect.fromLTWH(0, 0, 600, 280),
      index.domain,
    );
    final x = lane.x(1) * .8 + lane.x(2) * .2;
    final recorded = lane.probe(Offset(x, lane.y(7)), null)!;
    expect(recorded.station, 1);
    expect(recorded.ordinal, 0);
    expect(recorded.count, 1);
    expect(recorded.thin, isTrue);
    final hole = lane.probe(Offset(x, lane.y(3)), null)!;
    expect(hole.count, 0);
    expect(hole.ordinal, isNull);
    expect(lane.probe(Offset(-1, lane.y(7)), null), isNull);
    expect(lane.probe(Offset(601, lane.y(7)), null), isNull);
    final filtered = lane.probe(Offset(x, lane.y(7)), {1})!;
    expect(filtered.recorded.length, 1);
    expect(filtered.count, 0);
  });
  testWidgets('empty space returns zero and cannot open a neighboring game', (
    tester,
  ) async {
    final source = [
      ExplorerPath(0, [7, 7, 7, 7, 7], [7, 7, 7, 7, 7], false),
    ];
    final lane = RecordedPathLane(
      RecordedPathPopulation.of(source, ExplorerMetric.margin),
      const Rect.fromLTWH(0, 0, 600, 280),
      (-14, 14),
    );
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 600,
              height: 280,
              child: RecordedPathField(
                bundle: bundle,
                lanes: [lane],
                onOpen: (_) => opened++,
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tapAt(Offset(lane.x(5) - 1, lane.y(3)));
    await tester.pump();
    expect(find.text('No games landed here'), findsOneWidget);
    expect(opened, 0);
    await tester.tapAt(Offset(lane.x(5) - 1, lane.y(7)));
    await tester.pump();
    expect(find.text('1 game · open one'), findsOneWidget);
    expect(opened, 1);
    expect(tester.takeException(), isNull);
  });
  test('thresholds stay in this period and allow only sourced half points', () {
    final d = MarketDefinition.forQuestion(bundle, ExplorerQuestion.over)!;
    final full = RecordedThresholdScale(population, d);
    expect(full.contains(bundle.sourceLine), isTrue);
    expect(full.contains(47.25), isFalse);
    expect(full.contains(10000), isFalse);
    final quarter = MarketDefinition(
      gameId: d.gameId,
      family: d.family,
      period: MarketPeriod.q1,
      entity: d.entity,
      subject: d.subject,
      species: d.species,
      comparator: d.comparator,
      line: 0,
    );
    final q1 = RecordedThresholdScale(population, quarter);
    expect(q1.steps.every((v) => v == v.roundToDouble()), isTrue);
    final max = population.paths.map((p) => p.total.first).reduce(math.max);
    expect(q1.steps.last, max);
  });
  testWidgets(
    'threshold snaps during drag and stops at the retained boundary',
    (tester) async {
      final scale = RecordedThresholdScale(
        population,
        MarketDefinition.forQuestion(bundle, ExplorerQuestion.over)!,
      );
      double? value;
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: SizedBox(
              width: 400,
              child: RecordedThresholdControl(
                scale: scale,
                value: 47.5,
                onChanged: (v) => value = v,
              ),
            ),
          ),
        ),
      );
      final rect = tester.getRect(find.byType(Slider));
      final gesture = await tester.startGesture(rect.center);
      await gesture.moveTo(Offset(rect.right - 35, rect.center.dy));
      await tester.pump();
      expect(value, isNotNull);
      expect(scale.contains(value), isTrue, reason: 'Snaps before release');
      await gesture.moveTo(Offset(rect.right + 100, rect.center.dy));
      await tester.pump();
      expect(value, scale.steps.last);
      await gesture.up();
    },
  );
}
