// featured_questions_test.dart: lines 126-157

  test(
    'questions retain exact counts without renormalizing saved win chances',
    () async {
      final c = ExplorerController(repository: testExplorerRepository());
      addTearDown(c.dispose);
      await c.load(leadGameId);
      final b = c.bundle!, identity = b.snapshotKey;
      c.choose(ExplorerQuestion.over);
      expect(FeaturedSelection(c).count, b.countFor(ExplorerQuestion.over));
      final saved = SideCounts.saved(b);
      expect(FeaturedSelection(c).winChances.total, b.populationCount);
      expect(FeaturedSelection(c).winChances.home, saved.home);
      await c.market.load();
      for (final question in ExplorerQuestion.values) {
        c.choose(question, userInitiated: true);
        final state = FeaturedSelection(c);
        final paths = c.market.population!.paths
            .where((p) => b.matches(p, question))
            .toList();
        expect(state.count, paths.length);
        expect(state.winChances.total, b.populationCount);
        expect(state.winChances.away, saved.away);
        expect(state.winChances.home, saved.home);
        expect(state.winChances.ties, saved.ties);
        expect(state.highlighted, b.shownFor(question).toSet());
        expect(c.bundle!.snapshotKey, identity);
      }
      c.clearFilters();
      expect(FeaturedSelection(c).winChances.ties, greaterThan(0));
    },
  );
// featured_questions_test.dart: lines 199-264

  test('record publishes no calibration until pregame evidence and the final agree', () async {
    final repo = testExplorerRepository();
    final empty = await ForecastRecord.load(explorer: repo);
    expect(empty.saved.length, 16);
    expect(empty.matched, isEmpty);
    expect(empty.proof, contains('Calibration awaits verified results'));
    final b = await repo.load(leadGameId);
    final event = ReviewEventIdentity(
      provider: 'Test fixture',
      eventId: 'fixture',
      league: 'NFL',
      season: b.season,
      seasonType: 2,
      week: b.week,
      home: b.homeCode,
      away: b.awayCode,
      kickoff: DateTime.utc(2026, 9, 12),
    );
    final actual = FinalObservation(
      gameId: b.member.gameId,
      home: b.homeCode,
      away: b.awayCode,
      homeScore: 28,
      awayScore: 21,
      source: 'Test fixture',
      url: 'https://example.org/final',
      updatedAt: DateTime.utc(2026, 9, 13),
      revision: 'fixture',
      identity: event,
      includesOvertime: true,
    );
    final receipt = ReviewForecastReceipt(
      id: 'fixture',
      digest: b.member.digest,
      gameId: b.member.gameId,
      event: event,
      publishedAt: DateTime.utc(2026, 9, 2),
      informationCutoff: b.issueAt,
      publicationEvidence: 'https://example.org/pregame',
    );
    final verified = CompletedReview(
      actual: actual,
      bundle: b,
      receipt: receipt,
    );
    final unverified = CompletedReview(actual: actual, bundle: b);
    final record = ForecastRecord(
      saved: empty.saved,
      reviews: [verified, verified, unverified],
    );
    expect(
      record.matched.length,
      1,
      reason: 'Deduplicate events and reject unverified results',
    );
    expect(record.proof, contains('44.8%'));
    expect(record.proof, contains('100.0%'));
    expect(record.proof, contains('1 verified forecast'));
    final absent = ReviewRepository(
      explorer: repo,
      read: (_) => null,
      write: (_, _) => true,
    );
    expect((await absent.load(actual)).matched, isFalse);
  });
// featured_questions_test.dart: lines 267-345
    testWidgets('hero questions filter in place at $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = ExplorerController(repository: testExplorerRepository());
      await c.load(leadGameId);
      final snapshot = c.bundle!.snapshotKey;
      var opened = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          home: Scaffold(
            body: SingleChildScrollView(
              child: ListenableBuilder(
                listenable: c,
                builder: (context, _) => FeaturedGameHero(
                  controller: c,
                  onExplore: () => opened++,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final q in [
        ExplorerQuestion.homeBySeven,
        ExplorerQuestion.over,
        ExplorerQuestion.awayWin,
        ExplorerQuestion.homeWin,
        ExplorerQuestion.all,
      ]) {
        final menu = find.byKey(const ValueKey('featured-question-menu'));
        if (width < 600) {
          expect(menu, findsOneWidget);
          await tester.ensureVisible(menu);
          await tester.tap(menu);
          await tester.pumpAndSettle();
        } else {
          expect(menu, findsNothing);
        }
        final choice = find.byKey(ValueKey('featured-question-${q.name}'));
        await tester.ensureVisible(choice);
        await tester.tap(choice);
        await tester.pumpAndSettle();
        expect(c.question, q);
        if (width < 600) {
          expect(choice, findsNothing, reason: 'Selection closes the menu');
          final label = switch (q) {
            ExplorerQuestion.homeBySeven => '${c.bundle!.homeCode} by 3+',
            ExplorerQuestion.over => 'Total over 42.5',
            ExplorerQuestion.awayWin => '${c.bundle!.awayCode} wins',
            ExplorerQuestion.homeWin => '${c.bundle!.homeCode} wins',
            _ => 'All games',
          };
          expect(
            find.descendant(of: menu, matching: find.text(label)),
            findsOneWidget,
          );
        }
        expect(c.bundle!.snapshotKey, snapshot);
        expect(FeaturedSelection(c).count, c.bundle!.countFor(q));
        expect(opened, 0);
        expect(find.byType(FeaturedGameHero), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      if (width < 600) {
        final menu = find.byKey(const ValueKey('featured-question-menu'));
        await tester.tap(menu);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(MenuItemButton), findsNothing);
        expect(c.question, ExplorerQuestion.all);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
    });
