// partial_card_delivery_test.dart: lines 117-191
  testWidgets(
    'existing answer and graph remain mounted as weighted paths arrive',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final f = PartialDeliveryFixture();
      final c = ExplorerController(repository: testExplorerRepository());
      addTearDown(c.dispose);
      c.registerDeliveries({'2026_03_LA_DEN': f.entry('building', 0)}, f.read);
      await c.load('2026_03_LA_DEN');
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: AnimatedBuilder(
                animation: c,
                builder: (context, _) => FeaturedOutcomeField(controller: c),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final plot = find.byKey(const ValueKey('featured-outcome-field'));
      final answer = find.byKey(const ValueKey('featured-answer-column'));
      final initial = tester.renderObject(plot);
      expect(
        tester.getRect(answer).right,
        lessThanOrEqualTo(tester.getRect(plot).left),
      );
      List<String> printed() => tester
          .widgetList<Text>(
            find.descendant(of: answer, matching: find.byType(Text)),
          )
          .map((w) => w.data ?? '')
          .toList();
      final before = printed();
      expect(
        before,
        containsAll([
          'Every saved way this game could go',
          '4',
          'simulated games',
        ]),
      );
      await c.pathDelivery!.accept(f.entry('building', 1));
      await tester.pump();
      expect(tester.renderObject(plot), same(initial));
      expect(printed(), before);
      await c.pathDelivery!.accept(f.entry('ready', 2));
      await tester.pump();
      expect(tester.renderObject(plot), same(initial));
      expect(printed(), before);
      expect(c.bundle, isNull);
      expect(c.partialSummary!.paths.map((p) => p.ordinal), [1, 3]);
      c.choose(ExplorerQuestion.homeWin);
      await tester.pump();
      expect(printed(), contains('5.00–85.00%'));
      expect(c.matching, [1]);
      final read = GameCardRead(c.cardIdentity!);
      expect(
        read.home + read.away + read.ties + read.unresolved,
        closeTo(4, 1e-12),
      );
      expect(read.percentile(ExplorerMetric.total, .5), isNull);
      expect(
        c.partialSummary!.checkpointReadout(3, 7, ExplorerMetric.margin),
        '—',
      );
      expect(tester.takeException(), isNull);
    },
  );
