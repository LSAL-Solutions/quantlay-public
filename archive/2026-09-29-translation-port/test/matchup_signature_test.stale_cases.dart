// matchup_signature_test.dart: lines 210-277
  testWidgets(
    'one direction, conditioned-only and unavailable geometry have explicit fallbacks',
    (tester) async {
      final b = await leadBundle(), a = ShapeAssets();
      a.replaceRecord(b.member.gameId, (j) {
        j['directions'].removeLast();
        j['reference'] = null;
      });
      final s = await saved(a, b);
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: MatchupView(
                data: Future.value(s),
                homeCode: b.homeCode,
                awayCode: b.awayCode,
                onInspect: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Reference comparison unavailable. This view shows only the saved record.',
        ),
        findsOneWidget,
      );
      expect(find.text('Replay change'), findsNothing);
      await tester.tap(
        find.text('${b.awayCode} offense vs ${b.homeCode} defense'),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('This direction has no verified shape record'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      final awayOnly = ShapeAssets();
      awayOnly.replaceRecord(
        b.member.gameId,
        (j) => j['directions'].removeAt(0),
      );
      final available = await saved(awayOnly, b);
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: MatchupView(
                key: const ValueKey('away-only'),
                data: Future.value(available),
                homeCode: b.homeCode,
                awayCode: b.awayCode,
                onInspect: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('${b.away}’s attack'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
