// motion_test.dart: lines 201-266
  for (final reduced in [false, true]) {
    testWidgets('edge sheet enters and exits on one clock; reduced=$reduced', (
      tester,
    ) async {
      tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: reduced);
      addTearDown(
        tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final brief = GameBriefController();
      var open = false;
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          home: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return GameBriefPresence(
                open: open,
                builder: (animation) => GameBriefSheet(
                  controller: brief,
                  animation: animation,
                  title: 'Evidence',
                  onClose: () {},
                  onEdit: () {},
                  onMarket: () {},
                  child: const Text('Saved result'),
                ),
              );
            },
          ),
        ),
      );
      final panel = find.byKey(const ValueKey('game-brief-sheet'));
      update(() => open = true);
      await tester.pump();
      await tester.pump(Duration(milliseconds: reduced ? 30 : 80));
      final entering = tester.getRect(panel);
      await tester.pumpAndSettle();
      final settled = tester.getRect(panel);
      if (reduced) {
        expect(entering.left, settled.left);
      } else {
        expect(entering.left, greaterThan(settled.left));
      }
      update(() => open = false);
      await tester.pump();
      await tester.pump(Duration(milliseconds: reduced ? 30 : 60));
      expect(
        panel,
        findsOneWidget,
        reason: 'the panel remains mounted throughout its exit',
      );
      if (!reduced)
        expect(tester.getRect(panel).left, greaterThan(settled.left));
      update(() => open = true);
      await tester.pumpAndSettle();
      expect(tester.getRect(panel), settled);
      update(() => open = false);
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      expect(tester.takeException(), isNull);
      brief.dispose();
    });
  }
