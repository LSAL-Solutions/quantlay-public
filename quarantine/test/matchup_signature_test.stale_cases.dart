// Stale cases cut from test/matchup_signature_test.dart on 2026-09-24 (stale-code quarantine).
// They need symbols from quarantined lib files: illustrativeMatchupSignature (lib/dev/matchup_signature_fixture.dart), MatchupExperience (lib/features/matchup_signature/matchup_experience.dart).
// Cases sat inside main(); they use main()-level helpers ShapeAssets, saved(), leadBundle() that stay in the live file.
// Original line ranges (1-based, in the unedited file, which is kept whole at
// quarantine/test/matchup_signature_test.orig.dart): 81-84, 112-152, 263-323, 392-558.
// To restore: paste each block back at its line, or restore the .orig.dart file.
// This snippet is not a standalone library and is not analyzed.

// ---- test/matchup_signature_test.dart lines 81-84 ----
  test('equal decimal changes break ties by source order, not floating-point noise', () {
    final s = illustrativeMatchupSignature();
    expect(s.choices(s.direction('home')!).first, 1);
  });

// ---- test/matchup_signature_test.dart lines 112-152 ----
  test('brief and unsent analyst context preserve the selected quantity but invalidate across games', () async {
    final a = ShapeAssets(),
        c = ExplorerController(
          repository: ExplorerRepository(assets: ShapeAssets()),
        );
    await c.load(leadGameId);
    final s = await saved(a, c.bundle!), d = s.direction('home')!;
    final e = MatchupEvidence(s, d, s.choices(d).first),
        brief = GameBriefController()..bind(c.bundle!.snapshotKey),
        analyst = WorkspaceAnalyst(c);
    c.choose(ExplorerQuestion.homeWin);
    c.nextPath();
    final ordinal = c.selectedOrdinal;
    brief.showMatchup(e);
    brief.close();
    expect(brief.matchup, same(e));
    expect(analyst.selectMatchup(e), isTrue);
    expect(analyst.history, isEmpty);
    expect(analyst.draft.text, 'Explain this matchup signature');
    expect(c.question, ExplorerQuestion.homeWin);
    expect(c.selectedOrdinal, ordinal);
    await analyst.submit(analyst.draft.text);
    expect(analyst.answer!.matchup, same(e));
    expect(analyst.answer!.conclusion, contains('not native tensor'));
    analyst.draft.text = 'My own unfinished question';
    expect(analyst.selectMatchup(e), isTrue);
    expect(analyst.draft.text, 'My own unfinished question');
    final study = illustrativeMatchupSignature();
    expect(
      analyst.selectMatchup(MatchupEvidence(study, study.directions.first, 1)),
      isFalse,
    );
    await c.load('2026_01_NE_SEA');
    brief.bind(c.bundle!.snapshotKey);
    expect(brief.matchup, isNull);
    expect(analyst.selectedMatchup, isNull);
    expect(analyst.selectMatchup(e), isFalse);
    analyst.dispose();
    brief.dispose();
    c.dispose();
  });

// ---- test/matchup_signature_test.dart lines 263-323 ----
  for (final reduced in [false, true]) {
    testWidgets(
      'both directions, selected difference, single replay, 320px and large type; reduced=$reduced',
      (tester) async {
        tester.view.physicalSize = const Size(320, 1100);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final s = illustrativeMatchupSignature();
        MatchupEvidence? inspected;
        await tester.pumpWidget(
          MaterialApp(
            theme: QuantlayTheme.dark,
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(320, 1100),
                textScaler: TextScaler.linear(1.7),
                disableAnimations: reduced,
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: MatchupView(
                      data: Future.value(s),
                      homeCode: 'KC',
                      awayCode: 'DEN',
                      onInspect: (e) => inspected = e,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Kansas City’s attack'), findsOneWidget);
        await tester.tap(find.text('DEN offense vs KC defense'));
        await tester.pumpAndSettle();
        expect(find.text('Denver’s attack'), findsOneWidget);
        final chip = find.text('5 · Turnover');
        await tester.ensureVisible(chip);
        await tester.tap(chip);
        await tester.pump();
        final inspect = find.text('Inspect matchup');
        await tester.ensureVisible(inspect);
        await tester.tap(inspect);
        await tester.pump();
        expect(inspected!.axis, 4);
        expect(inspected!.direction.id, 'away');
        final replay = find.text('Replay change');
        await tester.ensureVisible(replay);
        await tester.tap(replay);
        await tester.pump();
        if (!reduced) expect(tester.binding.hasScheduledFrame, isTrue);
        await tester.pumpAndSettle();
        expect(tester.binding.hasScheduledFrame, isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  }

// ---- test/matchup_signature_test.dart lines 392-558 ----

  testWidgets(
    'illustrative mechanisms keep direction choices and never become saved evidence, at 320px with large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final b = await leadBundle();
      final s = await saved(ShapeAssets(), b);
      MatchupEvidence? inspected;
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 1000),
              textScaler: TextScaler.linear(1.7),
              disableAnimations: true,
            ),
            child: Scaffold(
              body: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: MatchupExperience(
                    data: Future.value(s),
                    homeCode: b.homeCode,
                    awayCode: b.awayCode,
                    home: b.home,
                    away: b.away,
                    onInspect: (e) => inspected = e,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MatchupStoryPreview), findsOneWidget);
      expect(
        find.byKey(const ValueKey('matchup-preview-label')),
        findsOneWidget,
      );
      expect(find.text('Less room for the deep ball.'), findsOneWidget);
      final coverage = find.byKey(const ValueKey('story-mechanism-1'));
      await tester.ensureVisible(coverage);
      await tester.tap(coverage);
      await tester.pumpAndSettle();
      expect(find.text('Tighter windows over the middle.'), findsOneWidget);
      final reverse = find.text('DEN offense vs KC defense');
      await tester.ensureVisible(reverse);
      await tester.tap(reverse);
      await tester.pumpAndSettle();
      expect(find.text('Denver offense'), findsOneWidget);
      expect(find.text('Less room for the deep ball.'), findsOneWidget);
      final forward = find.text('KC offense vs DEN defense');
      await tester.ensureVisible(forward);
      await tester.tap(forward);
      await tester.pumpAndSettle();
      expect(find.text('Tighter windows over the middle.'), findsOneWidget);
      final replay = find.text('Replay change');
      await tester.ensureVisible(replay);
      await tester.tap(replay);
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(inspected, isNull);
      final savedMode = find.text('Saved inputs');
      await tester.ensureVisible(savedMode);
      await tester.tap(savedMode);
      await tester.pumpAndSettle();
      expect(find.byType(MatchupStoryPreview), findsNothing);
      expect(find.text('Kansas City’s attack'), findsOneWidget);
      final inspect = find.text('Inspect matchup');
      await tester.ensureVisible(inspect);
      await tester.tap(inspect);
      await tester.pumpAndSettle();
      expect(inspected!.signature.sample, isFalse);
      expect(inspected!.snapshotKey, b.snapshotKey);
      final previewMode = find.text('Illustrative preview');
      await tester.ensureVisible(previewMode);
      await tester.tap(previewMode);
      await tester.pumpAndSettle();
      expect(find.text('Tighter windows over the middle.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('preview is absent when development previews are disabled', (
    tester,
  ) async {
    final b = await leadBundle();
    final s = await saved(ShapeAssets(), b);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: MatchupExperience(
              data: Future.value(s),
              homeCode: b.homeCode,
              awayCode: b.awayCode,
              home: b.home,
              away: b.away,
              onInspect: (_) {},
              showPreview: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MatchupStoryPreview, skipOffstage: false), findsNothing);
    expect(find.text('Illustrative preview'), findsNothing);
    expect(find.text('Kansas City’s attack'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'longer mechanism explanations remeasure an equal-height desktop panel',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final b = await leadBundle();
      final data = Future.value(await saved(ShapeAssets(), b));
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, repaint) => AlignedWorkspaceRow(
                  spans: const [3, 2],
                  gap: 32,
                  children: [
                    WorkspacePanel(
                      padding: 32,
                      child: MatchupExperience(
                        data: data,
                        homeCode: b.homeCode,
                        awayCode: b.awayCode,
                        home: b.home,
                        away: b.away,
                        onInspect: (_) {},
                        onContentChanged: () => repaint(() {}),
                      ),
                    ),
                    const SizedBox(height: 360),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final i in [1, 2, 0]) {
        final button = find.byKey(ValueKey('story-mechanism-$i'));
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );
