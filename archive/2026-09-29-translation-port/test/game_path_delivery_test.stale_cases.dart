// game_path_delivery_test.dart: lines 90-138
  testWidgets(
    'the existing card figure grows in place and keeps its printed forecast',
    (tester) async {
      final f = DeliveryFixture(),
          c = ExplorerController(repository: testExplorerRepository());
      final game = f.member['gameId'] as String;
      c.registerDeliveries({game: f.entry('none', 0)}, f.read);
      await c.load(game);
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
      await tester.pump(const Duration(milliseconds: 50));
      final plot = find.byKey(const ValueKey('featured-outcome-field'));
      final initial = tester.renderObject(plot);
      final answer = find.byKey(const ValueKey('featured-answer-column'));
      List<String> printed() => tester
          .widgetList<Text>(
            find.descendant(of: answer, matching: find.byType(Text)),
          )
          .map((t) => t.data ?? t.textSpan!.toPlainText())
          .toList();
      final before = printed();
      expect(c.bundle!.paths, isEmpty);
      await c.pathDelivery!.accept(f.entry('building', 4));
      await tester.pump();
      expect(tester.renderObject(plot), same(initial));
      expect(printed(), before);
      expect(c.bundle!.paths.length, 4);
      await c.pathDelivery!.accept(f.entry('ready', 8));
      await tester.pump();
      expect(tester.renderObject(plot), same(initial));
      expect(printed(), before);
      expect(c.bundle!.paths.length, 8);
      expect(find.textContaining('Paths  '), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );
