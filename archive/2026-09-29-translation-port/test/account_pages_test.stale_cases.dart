// account_pages_test.dart: lines 73-114
  testWidgets('preferences change real odds and respect system motion', (
    tester,
  ) async {
    final prefs = ReaderPreferences(stored: '{}', write: (_, _) => true);
    addTearDown(prefs.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: ReaderPreferencesScope(
          controller: prefs,
          child: ReaderMotion(
            preferences: prefs,
            child: const Scaffold(body: EquivalentOdds(chance: .4)),
          ),
        ),
      ),
    );
    expect(find.textContaining('equivalent odds'), findsNothing);
    prefs.setEquivalentOdds(true);
    prefs.setReducedMotion(true);
    await tester.pump();
    expect(find.text('+150 equivalent odds · not a price'), findsOneWidget);
    expect(
      MediaQuery.disableAnimationsOf(
        tester.element(find.byType(EquivalentOdds)),
      ),
      true,
    );
    prefs.setReducedMotion(false);
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    await tester.pump();
    expect(
      MediaQuery.disableAnimationsOf(
        tester.element(find.byType(EquivalentOdds)),
      ),
      true,
    );
  });
