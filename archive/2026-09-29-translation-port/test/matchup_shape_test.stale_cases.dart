// matchup_shape_test.dart: lines 87-140

  testWidgets(
    'featured hero aligns team identities around the central finding',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final controller = ExplorerController(
        repository: testExplorerRepository(),
      );
      await controller.load(leadGameId);
      for (final width in [1440.0, 390.0]) {
        tester.view.physicalSize = Size(width, 1100);
        await tester.pumpWidget(
          MaterialApp(
            theme: QuantlayTheme.light,
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ReturningHome(
                  controller: controller,
                  onExplore: () {},
                  stories: const [],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final title = tester.getRect(find.byType(ReturningHome));
        final frame = tester.getRect(
          find.byKey(const ValueKey('featured-game-hero')),
        );
        expect(frame.left, title.left);
        expect(frame.right, title.right);
        final away = tester.getRect(
          find.byKey(const ValueKey('featured-team-DEN')),
        );
        final home = tester.getRect(
          find.byKey(const ValueKey('featured-team-KC')),
        );
        expect(away.width, closeTo(home.width, .001));
        expect(away.top, home.top);
        expect(away.left - frame.left, closeTo(frame.right - home.right, .001));
        final finding = tester.getRect(
          find.byKey(const ValueKey('featured-win-finding')),
        );
        expect(finding.center.dx, closeTo(frame.center.dx, .001));
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );
