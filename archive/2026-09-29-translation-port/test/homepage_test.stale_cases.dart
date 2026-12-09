// homepage_test.dart: lines 22-42
  test(
    'historical panels retain their sources and never claim input inclusion',
    () async {
      final assets = ExplorerTestAssets(), b = await leadBundle();
      final repo = HomepageRepository(assets: assets),
          stories = await repo.stories(b);
      expect(stories, hasLength(3));
      expect(stories[0].data[0].value, closeTo(86 / 354 * 100, 1e-10));
      expect(stories[0].data[1].value, closeTo(90 / 444 * 100, 1e-10));
      expect(stories[0].source, contains('2025 season'));
      expect(stories[0].detail, contains('not a predicted'));
      expect(stories[1].data.first.value, 108);
      expect(stories[1].playerIds, isNotEmpty);
      expect(stories[2].kind, AnalysisKind.unavailable);
      expect(stories[2].data, isEmpty);
      expect(await loadFeaturedGame(repo, testExplorerRepository()), isNull);
      for (final s in stories) {
        expect(s.snapshotKey, b.snapshotKey);
      }
    },
  );
// homepage_test.dart: lines 194-223
  testWidgets(
    'prepared Ask Quantlay opens the exact question without a fabricated free-text answer',
    (tester) async {
      final c = ExplorerController(repository: testExplorerRepository());
      await c.load(leadGameId);
      var opened = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          home: Scaffold(
            body: AskQuantlay(
              controller: c,
              prepared: ExplorerQuestion.homeBySeven,
              initial: 'KC by 3+',
              onExplore: () => opened = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(c.activated, isFalse);
      expect(find.textContaining('3,363 of 8,192'), findsOneWidget);
      await tester.tap(find.text('See the matching games'));
      expect(opened, isTrue);
      expect(c.question, ExplorerQuestion.homeBySeven);
      expect(c.userQuestionCount, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
    },
  );

// ---- Second split (README section 10: tests of the pages retired in
// sections 5-9). Line ranges are in homepage_test.orig.dart, the untouched
// pre-port original; in brackets, the same lines in
// test/homepage_test.dart as it stood after the first split.
// homepage_test.dart: lines 153-193 [131-171]
  testWidgets(
    'one clock coordinates the explorer motion, settles, and reduced motion jumps',
    (tester) async {
      final c = ExplorerController(repository: testExplorerRepository());
      await c.load(leadGameId);
      final probe = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          home: CoordinatedExplorer(
            controller: c,
            detailOpen: false,
            child: SizedBox(key: probe),
          ),
        ),
      );
      await tester.pumpAndSettle();
      ExplorerMotion motion() => ExplorerMotion.maybeOf(probe.currentContext!)!;
      c.choose(ExplorerQuestion.homeBySeven, userInitiated: true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 140));
      expect(motion().expression, closeTo(.5, .02));
      c.choose(ExplorerQuestion.over, userInitiated: true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(motion().progress, 1);
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pump();
      c.choose(ExplorerQuestion.awayWin, userInitiated: true);
      await tester.pump();
      expect(motion().progress, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
    },
  );
