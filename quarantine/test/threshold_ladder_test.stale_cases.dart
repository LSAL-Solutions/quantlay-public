// Stale cases cut from test/threshold_ladder_test.dart on 2026-09-24 (stale-code quarantine).
// They need symbols from quarantined lib files: GameFinding (lib/features/explorer/game_finding.dart).
// Cases sat inside main(); they use main()-local helpers population, getSpread(), total() that stay in the live file.
// Original line ranges (1-based, in the unedited file, which is kept whole at
// quarantine/test/threshold_ladder_test.orig.dart): 727-883.
// To restore: paste each block back at its line, or restore the .orig.dart file.
// This snippet is not a standalone library and is not analyzed.

// ---- test/threshold_ladder_test.dart lines 727-883 ----

  testWidgets(
    'alternate rows show sportsbook prices and preserve the chosen line on feed updates',
    (tester) async {
      final c = ExplorerController(repository: testExplorerRepository());
      addTearDown(c.dispose);
      await c.load(leadGameId);
      await c.market.load();
      c.choose(ExplorerQuestion.homeBySeven);
      final d = getSpread();
      final at = DateTime.now();
      final offer = MarketOffer(
        id: 'book-eight',
        definition: d.at(7.5),
        source: 'Fixture sportsbook',
      );
      final older = MarketOffer(
        id: 'book-nine',
        definition: d.at(8.5),
        source: 'Saved sportsbook',
      );
      MarketCatalog catalog(String revision, MarketQuoteStatus status) =>
          MarketCatalog(
            gameId: d.gameId,
            revision: revision,
            asOf: at,
            offers: [offer, older],
            quotes: [
              MarketQuote(
                id: revision,
                offerId: offer.id,
                source: offer.source,
                american: 125,
                quotedAt: at,
                status: status,
              ),
              MarketQuote(
                id: 'old-price',
                offerId: older.id,
                source: older.source,
                american: -110,
                quotedAt: at.subtract(const Duration(minutes: 10)),
                status: MarketQuoteStatus.active,
              ),
            ],
          );
      c.market.acceptCatalog(catalog('open', MarketQuoteStatus.active));
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(child: GameFinding(controller: c)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Fixture sportsbook · +125'), findsOneWidget);
      expect(find.text('Saved sportsbook · saved −110'), findsOneWidget);
      final eight = find.byKey(const ValueKey('finding-threshold:quick:8'));
      await tester.ensureVisible(eight);
      await tester.tap(eight);
      await tester.pumpAndSettle();
      expect(c.selectedDefinition!.identity, offer.definition.identity);
      final count = c.fullCount;
      c.market.acceptCatalog(catalog('paused', MarketQuoteStatus.suspended));
      await tester.pumpAndSettle();
      expect(find.text('Fixture sportsbook · suspended'), findsOneWidget);
      expect(find.text('Fixture sportsbook · +125'), findsNothing);
      expect(c.selectedDefinition!.identity, offer.definition.identity);
      expect(c.fullCount, count);
      c.market.catalogUnavailable();
      await tester.pumpAndSettle();
      expect(
        find.text('Fixture sportsbook · price unavailable'),
        findsOneWidget,
      );
      expect(c.fullCount, count);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final reduced in [false, true]) {
    testWidgets(
      'alternate list moves the active filter and count, reduced motion=$reduced',
      (tester) async {
        tester.view.physicalSize = const Size(390, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final c = ExplorerController(repository: testExplorerRepository());
        addTearDown(c.dispose);
        await c.load(leadGameId);
        await c.market.load();
        c.choose(ExplorerQuestion.homeBySeven);
        await tester.pumpWidget(
          MaterialApp(
            theme: reduced ? QuantlayTheme.dark : QuantlayTheme.light,
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: Scaffold(
                body: SingleChildScrollView(child: GameFinding(controller: c)),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .getTopLeft(find.byKey(const ValueKey('finding-ladder:quick')))
              .dy,
          greaterThan(
            tester
                .getBottomLeft(find.byKey(const ValueKey('game-finding-count')))
                .dy,
          ),
        );
        String shown() => tester
            .widget<Text>(find.byKey(const ValueKey('game-finding-count')))
            .data!;
        expect(shown(), '2,500');
        await tester.ensureVisible(
          find.byKey(const ValueKey('finding-threshold:quick:8')),
        );
        await tester.tap(
          find.byKey(const ValueKey('finding-threshold:quick:8')),
        );
        final expected = population.paths
            .where((p) => p.margin.last >= 8)
            .length;
        expect(c.fullCount, expected);
        await tester.pump();
        if (reduced) {
          expect(shown(), grouped(expected));
        } else {
          expect(shown(), '2,500');
          await tester.pump(const Duration(milliseconds: 100));
          final interim = int.parse(shown().replaceAll(',', ''));
          expect(interim, greaterThan(expected));
          expect(interim, lessThan(2500));
        }
        await tester.pumpAndSettle();
        expect(shown(), grouped(expected));
        expect(c.market.applied!.clauses.single.definition.line, 7);
        expect(
          tester
              .widget<ListTile>(
                find.byKey(const ValueKey('finding-threshold:quick:8')),
              )
              .selected,
          isTrue,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
