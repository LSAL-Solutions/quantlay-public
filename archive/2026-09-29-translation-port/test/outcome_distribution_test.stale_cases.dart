// outcome_distribution_test.dart: lines 17-24 (helper; only the case at lines 123-137 used it)
class _DelayedPopulation extends ExplorerTestAssets {
  final waiting = Completer<void>();
  @override
  Future<ByteData> load(String key) async {
    if (key.startsWith('assets/markets/')) await waiting.future;
    return super.load(key);
  }
}
// outcome_distribution_test.dart: lines 38-76
  test(
    'core and tails partition every full-population outcome exactly',
    () async {
      final c = ExplorerController(repository: testExplorerRepository());
      addTearDown(c.dispose);
      await c.load(leadGameId);
      await c.market.load();
      for (final q in ExplorerQuestion.values) {
        c.choose(q);
        final d = OutcomeDistributionData.fromController(c);
        final scores =
            c.market.population!.paths
                .map((p) => p.values(d.metric).last)
                .toList()
              ..sort();
        expect(d.baseline.count, scores.length);
        expect(d.baseline.coreLow, scores[(scores.length * .05).ceil() - 1]);
        expect(d.baseline.coreHigh, scores[(scores.length * .95).ceil() - 1]);
        expect(d.baseline.coreCount + d.baseline.tailCount, scores.length);
        expect(d.tails.first.count, d.baseline.lowerTailCount);
        expect(d.tails.last.count, d.baseline.upperTailCount);
        expect(d.selected.count, c.fullCount);
        for (final question in [...d.tails, ...d.extremes]) {
          final expected = c.market.population!.paths
              .where(
                (p) => question.definition.matches(
                  c.market.population!.value(question.definition, p.ordinal)!,
                ),
              )
              .map((p) => p.ordinal)
              .toList();
          expect(question.count, expected.length);
          expect(await question.apply(c), isTrue);
          expect(c.selectablePaths, expected);
          expect(c.fullCount, question.count);
        }
      }
    },
  );
// outcome_distribution_test.dart: lines 123-137
  test('a delayed tail click cannot replace a newer hero question', () async {
    final assets = _DelayedPopulation();
    final c = ExplorerController(
      repository: ExplorerRepository(assets: assets),
    );
    addTearDown(c.dispose);
    await c.load(leadGameId);
    final question = OutcomeDistributionData.fromController(c).tails.last;
    final pending = question.apply(c);
    c.choose(ExplorerQuestion.awayWin);
    assets.waiting.complete();
    expect(await pending, isFalse);
    expect(c.question, ExplorerQuestion.awayWin);
    expect(c.market.hasApplied, isFalse);
  });
// outcome_distribution_test.dart: lines 139-150
  test(
    'a pending question cannot apply after the controller is disposed',
    () async {
      final c = ExplorerController(repository: testExplorerRepository());
      await c.load(leadGameId);
      await c.market.load();
      final pending = OutcomeDistributionData.fromController(c).tails.first
          .apply(c);
      c.dispose();
      expect(await pending, isFalse);
    },
  );
// outcome_distribution_test.dart: lines 152-201 (the live ExplorerRepository.sharedScoreScale, driven through the archived OutcomeDistribution)
  testWidgets('week scale is shared by charts and survives a game change', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 1400);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = testExplorerRepository();
    final first = ExplorerController(repository: repo);
    final second = ExplorerController(repository: repo);
    await first.load(leadGameId);
    await second.load(leadGameId);
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                OutcomeDistribution(controller: first),
                OutcomeDistribution(controller: second),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('distribution-scale')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Same scale across Week 1'));
    await tester.pumpAndSettle();
    expect(repo.sharedScoreScale.value, isTrue);
    expect(find.text('Week 1 scale'), findsNWidgets(2));
    final other = (await repo.catalog()).firstWhere(
      (m) => m.gameId != leadGameId,
    );
    await second.load(other.gameId);
    await tester.pumpAndSettle();
    expect(find.text('Week 1 scale'), findsNWidgets(2));
    await tester.tap(find.byKey(const ValueKey('distribution-scale')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('This game’s core'));
    await tester.pumpAndSettle();
    expect(repo.sharedScoreScale.value, isFalse);
    expect(find.text('This game’s core'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
// outcome_distribution_test.dart: lines 203-294
  for (final (width, scale) in [(880.0, 1.0), (420.0, 1.0), (320.0, 2.0)]) {
    testWidgets('distribution adapts and filters paths at $width / $scale', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 1200);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final semantics = tester.ensureSemantics();
      final c = ExplorerController(repository: testExplorerRepository());
      await c.load(leadGameId);
      await c.market.load();
      addTearDown(c.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: width == 420 ? QuantlayTheme.dark : QuantlayTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: OutcomeDistribution(controller: c),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ScorePercentileLadder), findsOneWidget);
      final details = find.byKey(const ValueKey('distribution-core-details'));
      if (width / scale < 560) {
        expect(
          find.byKey(const ValueKey('distribution-core-plot')),
          findsNothing,
        );
        await tester.tap(find.text('See the core & tails'));
        await tester.pumpAndSettle();
      } else {
        expect(details, findsNothing);
      }
      expect(
        find.byKey(const ValueKey('distribution-core-plot')),
        findsOneWidget,
      );
      final data = OutcomeDistributionData.fromController(c);
      final namedAction = tester.widget<Semantics>(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.label ==
                  '${data.tails.last.label}, ${grouped(data.tails.last.count)} saved games',
        ),
      );
      expect(namedAction.properties.onTap, isNotNull);
      expect(namedAction.properties.enabled, isTrue);
      final tile = find.byKey(const ValueKey('distribution-upper-tail'));
      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(c.fullCount, data.baseline.upperTailCount);
      expect(
        c.market.result!.matching.every(
          (i) =>
              c.market.population!.paths[i].margin.last >
              data.baseline.coreHigh!,
        ),
        isTrue,
      );
      expect(find.text('Percentiles of matching games'), findsOneWidget);
      // Chart interactions and assistive increments operate on actual score bins.
      final plot = find.byKey(const ValueKey('distribution-core-plot'));
      await tester.ensureVisible(plot);
      await tester.tap(plot);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(
        c.market.applied!.clauses.single.definition.comparator,
        MarketComparator.equals,
      );
      final selected = c.market.applied!.clauses.single.definition.line!
          .toInt();
      expect(c.fullCount, data.baseline.counts[selected]);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  }
