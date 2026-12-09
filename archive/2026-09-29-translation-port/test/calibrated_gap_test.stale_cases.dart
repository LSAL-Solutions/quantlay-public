// calibrated_gap_test.dart: lines 228-264

  testWidgets('mock comparison shows its state history and sample labels', (
    tester,
  ) async {
    final slate = await mockStateGapSlate(
      ExplorerRepository(assets: ExplorerTestAssets()),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                CalibratedGapReason(gap: slate.winner!, compact: true),
                WhyThisGameDetails(bundle: slate.winner!.bundle, slate: slate),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('SAMPLE DATA · STATE-CONDITIONED HISTORY + QUOTES'),
      findsOneWidget,
    );
    expect(find.textContaining('Sample ·'), findsOneWidget);
    expect(find.textContaining('verified forecasts'), findsNothing);
    expect(find.textContaining('maximum error'), findsNothing);
    expect(
      find.text('HISTORICAL RANGE FOR THIS STATE · SAMPLE'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
// calibrated_gap_test.dart: lines 453-474

  testWidgets('fallback is explicit and Why this game opens the shared sheet', (
    tester,
  ) async {
    final b = await leadBundle();
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(body: WhyThisGameButton(bundle: b)),
      ),
    );
    await tester.tap(find.text('Why this game →'));
    await tester.pumpAndSettle();
    expect(find.text('Why this game'), findsOneWidget);
    expect(find.textContaining('No state-conditioned history'), findsOneWidget);
    expect(find.textContaining('+14'), findsNothing);
    expect(find.textContaining('214'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Close dialog'));
    await tester.pumpAndSettle();
    expect(find.text('Why this game'), findsNothing);
  });
// calibrated_gap_test.dart: lines 475-533

  testWidgets(
    'state reason and shortlist use exact history, quote arithmetic and inspectable rows',
    (tester) async {
      final (a, r) = await fixture();
      // Only this synthetic UI fixture receives a long validity interval.
      final time = DateTime.now().toUtc();
      r['asOf'] = time.toIso8601String();
      r['validUntil'] = time.add(const Duration(minutes: 1)).toIso8601String();
      offer(r, leadGameId, 'one', american: 900);
      offer(r, '2026_01_BUF_HOU', 'two');
      for (final game in r['games'] as List) {
        game['catalog']['asOf'] = time.toIso8601String();
        for (final quote in game['catalog']['quotes'] as List) {
          quote['quotedAt'] = time.toIso8601String();
        }
      }
      final slate = (await load(a, r, at: time))!;
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  CalibratedGapReason(gap: slate.winner!),
                  WhyThisGameDetails(
                    bundle: slate.winner!.bundle,
                    slate: slate,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          '${slate.winner!.percentileLabel} ${slate.winner!.percentileContext} · inside',
        ),
        findsOneWidget,
      );
      expect(find.text(slate.winner!.sentence), findsNWidgets(2));
      expect(find.text('IN STATE RANGE'), findsNWidgets(2));
      await tester.ensureVisible(find.text('BUF at HOU'));
      await tester.tap(find.text('BUF at HOU'));
      await tester.pumpAndSettle();
      expect(find.text(slate.shortlist.last.sentence), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(minutes: 2));
      expect(
        find.textContaining('weekly comparison has expired'),
        findsOneWidget,
      );
      expect(find.text('IN STATE RANGE'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
