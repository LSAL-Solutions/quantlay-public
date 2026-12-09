// review_settlement_test.dart: lines 132-162
  test(
    'scope intersects an additive team union and personal choices persist',
    () async {
      final catalog = await testExplorerRepository().catalog();
      final a = catalog.first, b = catalog.last;
      final store = <String, String>{};
      final p = ReviewPreferences(
        read: (k) => store[k],
        write: (k, v) {
          store[k] = v;
          return true;
        },
      );
      p.teams.addAll([a.awayCode, b.homeCode]);
      expect(p.matches(a, null), isTrue);
      expect(p.matches(b, null), isTrue);
      p.scope = ReviewScope.saved;
      p.toggle(p.saved, a.gameId);
      expect(p.matches(a, null), isTrue);
      expect(p.matches(b, null), isFalse);
      p.toggle(p.following, b.homeCode);
      p.scope = ReviewScope.following;
      expect(p.matches(b, null), isTrue);
      final restored = ReviewPreferences(
        read: (k) => store[k],
        write: (_, _) => true,
      );
      expect(restored.saved, {a.gameId});
      expect(restored.following, {b.homeCode});
    },
  );
// review_settlement_test.dart: lines 217-325 (uses review_test.dart's feedWith() and pumpReviewPage(), now in review_test.stale_cases.dart)
  for (final width in [1440.0, 390.0, 320.0]) {
    testWidgets(
      'populated settlement treatment fits $width with real controls',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 1000);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final b = await leadBundle();
        final repo = ReviewRepository(
          explorer: testExplorerRepository(),
          receipts: [publication(b.member.digest)],
          read: (_) => null,
          write: (_, _) => true,
        );
        // The feed's week entry names the game settled: What happened's
        // one source for its state.
        final feed = fixture.feedWith(leadGameId, 'settled');
        addTearDown(feed.dispose);
        await fixture.pumpReviewPage(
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
            home: QuantlayLiveScope(
              repository: feed,
              child: ReviewPage(
                repository: repo,
                actuals: [
                  finalWith([observation()]),
                ],
                initialGameId: leadGameId,
              ),
            ),
          ),
        );
        // Compact: the masthead is the title row; its score and status
        // controls follow the reshaped settlement card.
        final compact = width < 768;
        final header = find.byType(
          compact ? QCompactPageHeader : QPageMasthead,
        );
        expect(header, findsOneWidget);
        expect(
          find.byType(compact ? QPageMasthead : QCompactPageHeader),
          findsNothing,
        );
        expect(
          find.descendant(of: header, matching: find.text('What happened')),
          findsOneWidget,
        );
        // The kicker is the week's (its control when the season has more
        // than one); the game's state is the chip's.
        expect(
          find.descendant(of: header, matching: find.text('WEEK 1 · 2026')),
          findsOneWidget,
        );
        if (compact) {
          expect(find.text('DEN 20 · KC 31'), findsOneWidget);
          // Settled: one chip in the same place on every card, naming the
          // tier — the opening card, the controls, the range and the
          // evidence card.
          expect(find.text('VERIFIED'), findsNWidgets(4));
          expect(find.text('SETTLED'), findsNothing);
          expect(find.text('FINAL RECORDED'), findsNothing);
          expect(find.byKey(const ValueKey('compact-hero')), findsOneWidget);
          // The opening card's action names the card it opens.
          expect(
            find.widgetWithText(FilledButton, 'What resolved'),
            findsOneWidget,
          );
        } else {
          expect(
            find.descendant(of: header, matching: find.text('DEN 20 · KC 31')),
            findsOneWidget,
          );
          expect(
            find.descendant(of: header, matching: find.text('VERIFIED')),
            findsOneWidget,
          );
          expect(find.text('FINAL RECORDED'), findsNothing);
        }
        expect(find.byType(PlayerSettlementRange), findsOneWidget);
        expect(find.text('Fixture Receiver'), findsOneWidget);
        expect(find.text('HAPPENED'), findsOneWidget);
        expect(find.text('100th'), findsOneWidget);
        expect(tester.takeException(), isNull);
        final saved = find.text('Save this game');
        await tester.ensureVisible(saved);
        await tester.pumpAndSettle();
        await tester.tap(saved);
        await tester.pumpAndSettle();
        final scope = find.byKey(const ValueKey('review-scope:saved'));
        await tester.ensureVisible(scope);
        await tester.pumpAndSettle();
        await tester.tap(scope);
        await tester.pumpAndSettle();
        expect(find.text('Saved by me · 1'), findsOneWidget);
        expect(find.byType(PlayerSettlementRange), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
