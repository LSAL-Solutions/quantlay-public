// population_typography_test.dart: lines 328-364
    testWidgets('real question controls inherit count weighting at $width', (
      t,
    ) async {
      t.view.physicalSize = Size(width, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final c = ExplorerController(repository: testExplorerRepository());
      await c.load(leadGameId);
      await t.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(body: GameQuestionControls(controller: c)),
        ),
      );
      await t.pumpAndSettle();
      if (width < 600) {
        await t.tap(find.byKey(const ValueKey('featured-question-menu')));
        await t.pumpAndSettle();
      }
      final b = c.bundle!;
      final label = t.widgetList<Text>(find.text('${b.awayCode} wins')).first;
      expect(
        axis(label.style!, 'wght'),
        closeTo(
          200 + 600 * b.countFor(ExplorerQuestion.awayWin) / b.populationCount,
          .001,
        ),
      );
      expect(
        find.text(grouped(b.countFor(ExplorerQuestion.awayWin))),
        findsWidgets,
      );
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      c.dispose();
    });
