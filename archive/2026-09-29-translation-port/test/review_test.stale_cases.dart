// review_test.dart: lines 79-88 (helper; only these cases and review_settlement_test.dart's moved case used it)
/// What happened waits on the season's schedule, an asset the test binding
/// decodes off its fake clock (a large file goes to an isolate): the page is
/// pumped once in real time, then settled.
Future<void> pumpReviewPage(WidgetTester tester, Widget app) async {
  await tester.runAsync(() async {
    await tester.pumpWidget(app);
    await Future<void>.delayed(const Duration(seconds: 1));
  });
  await tester.pumpAndSettle();
}
// review_test.dart: lines 90-111 (helper; only review_settlement_test.dart's moved case used it)
/// A feed whose week entry holds [gameId] in [state] (QuantlayWeekEntryV1).
LiveFeedRepository feedWith(String gameId, String state) =>
    LiveFeedRepository(clock: () => kickoff.add(const Duration(hours: 5)))
      ..accept({
        'object': 'QuantlayLiveFeedV1',
        'lastSuccessAt': kickoff.add(const Duration(hours: 5)).toIso8601String(),
        'freshForSeconds': 120,
        'healthy': true,
        'reports': [],
        'scores': [],
        'prices': [],
        'week': {
          'object': 'QuantlayWeekEntryV1',
          'season': 2026,
          'week': 1,
          'state': 'in_play',
          'finals': {'linked': state == 'settled' ? 1 : 0, 'of': 1},
          'games': [
            {'gameId': gameId, 'state': state, 'saved': true, 'final': true},
          ],
        },
      });
// review_test.dart: lines 592-642
  for (final width in [1440.0, 390.0, 320.0]) {
    testWidgets('review matched/unmatched responsive ${width.toInt()}', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 1100);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final b = await leadBundle();
      final repo = ReviewRepository(
        explorer: testExplorerRepository(),
        receipts: [receipt(b.member.digest)],
        read: (_) => null,
        write: (_, _) => true,
      );
      await pumpReviewPage(
        tester,
        MaterialApp(
          theme: width == 390 ? QuantlayTheme.dark : QuantlayTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: TextScaler.linear(width == 320 ? 2 : 1),
            ),
            child: child!,
          ),
          home: ReviewPage(
            repository: repo,
            actuals: [actual()],
            initialGameId: leadGameId,
          ),
        ),
      );
      expect(find.text('What happened'), findsWidgets);
      expect(find.byKey(const ValueKey('review-range')), findsOneWidget);
      await tester.ensureVisible(find.text('Score margin'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Score margin'));
      await tester.pumpAndSettle();
      expect(find.text('KC − DEN points'), findsWidgets);
      await tester.ensureVisible(find.text('View quarter details'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View quarter details'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Quarter scores are not fully sourced'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }
// review_test.dart: lines 643-697
  testWidgets(
    'compact outlying actual stays on the chart when the measure changes',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final b = await leadBundle();
      final repo = ReviewRepository(
        explorer: testExplorerRepository(),
        receipts: [receipt(b.member.digest)],
        read: (_) => null,
        write: (_, _) => true,
      );
      await pumpReviewPage(
        tester,
        MaterialApp(
          theme: QuantlayTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: TextScaler.linear(2),
            ),
            child: child!,
          ),
          home: ReviewPage(
            repository: repo,
            actuals: [actual(home: 85, away: 10)],
            initialGameId: leadGameId,
          ),
        ),
      );
      for (final measure in ['Total points', 'Score margin']) {
        await tester.ensureVisible(find.text(measure));
        await tester.pumpAndSettle();
        await tester.tap(find.text(measure));
        await tester.pumpAndSettle();
        final range = tester.widget<ReviewRange>(find.byType(ReviewRange));
        expect(range.actual, greaterThan(range.distribution.quantile(.9)));
        expect(
          range.distribution.domain(range.actual).$2,
          greaterThan(range.actual),
        );
        final label = find.text('Actual ${range.actual}');
        await tester.ensureVisible(label);
        await tester.pumpAndSettle();
        final rect = tester.getRect(label);
        expect(rect.left, greaterThanOrEqualTo(16));
        expect(rect.right, lessThanOrEqualTo(374));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.bottom, lessThanOrEqualTo(844));
        expect(tester.takeException(), isNull);
      }
    },
  );
