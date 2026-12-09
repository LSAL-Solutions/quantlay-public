// recorded_path_treatment_test.dart: lines 116-136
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
// recorded_path_treatment_test.dart: lines 137-171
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
