// Moved 2026-09-29 (the translation-layer port, README section 10): the What if half of "mobile navigation, the
// games band, and local questions work" in test/widget_test.dart (lines 124-181 of widget_test.orig.dart). More no
// longer holds What if (retired to the game page's What if sheet); the live case keeps the dock, Games, the tap-outside
// rule, the brand and More. Kept whole for reference; it does not compile against the live tree.

  testWidgets('mobile navigation, the games band, and local questions work', (
    tester,
  ) async {
    await openPage(tester, 390);
    // The dock starts collapsed: the Ask pill opens it.
    await tester.tap(find.byKey(const ValueKey('compact-ask-survivor-action')));
    await tester.pumpAndSettle();
    // Games opens the explorer from the dock, the one navigation here.
    await tester.tap(find.byKey(const ValueKey('compact-tab-games')));
    await tester.pumpAndSettle();
    final explorerRoute = find.byKey(const ValueKey('workspace-scroll'));
    expect(explorerRoute, findsOneWidget);
    // A tap outside the open dock only closes it; it never lands on what
    // lies beneath, so the brand takes a second tap.
    await tester.tap(find.byKey(const ValueKey('brand-home')));
    await tester.pumpAndSettle();
    expect(explorerRoute, findsOneWidget);
    expect(find.byKey(const ValueKey('compact-dock-barrier')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('brand-home')));
    await tester.pumpAndSettle();
    expect(explorerRoute, findsNothing);
    // No feed here, so no week entry: the page claims no state for the week
    // and draws no week block of its own; the hero still holds its game.
    expect(find.byType(WeekGamesSection), findsNothing);
    expect(find.byType(WeekCutoverStrip), findsNothing);
    // What if sits behind More, whose tab wears the marks behind it.
    await tester.tap(find.byKey(const ValueKey('compact-ask-survivor-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('compact-tab-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('compact-more-2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('what-if-page')), findsOneWidget);
    expect(find.text('Build around\nyour team.'), findsOneWidget);
    expect(find.text('PRO / MAX'), findsOneWidget);
    // The dock stays open across the page change; its grabber closes it.
    await tester.tap(find.byKey(const ValueKey('compact-dock-grabber')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('compact-dock-barrier')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('game-tool-chat')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('what-if-composer')),
      'KC',
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Send question'));
    await tester.tap(find.byTooltip('Send question'));
    await tester.pumpAndSettle();
    expect(find.text('Kansas City · my view'), findsOneWidget);
    await tester.tap(find.byTooltip('Close chat'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('brand-home')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('what-if-page')), findsNothing);
    expect(tester.takeException(), isNull);
  });
