// Stale cases cut from test/tactile_visual_test.dart on 2026-09-24 (stale-code quarantine).
// They need symbols from quarantined lib files: GameCard (lib/widgets/game_card.dart), MatchupRow (lib/widgets/matchup_row.dart).
// Cases sat inside main(). Their golden images moved to quarantine/test/goldens/tactile_*.png (failure diffs to quarantine/test/failures/).
// Original line ranges (1-based, in the unedited file, which is kept whole at
// quarantine/test/tactile_visual_test.orig.dart): 103-246.
// To restore: paste each block back at its line, or restore the .orig.dart file.
// This snippet is not a standalone library and is not analyzed.

// ---- test/tactile_visual_test.dart lines 103-246 ----

  for (final dark in [false, true]) {
    for (final phone in [false, true]) {
      testWidgets(
        'tactile ${dark ? 'dark' : 'light'} ${phone ? 'phone' : 'desktop'}',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(
            phone ? 390 : 1200,
            phone ? 1050 : 950,
          );
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(disableAnimations: true);
          addTearDown(
            tester
                .binding
                .platformDispatcher
                .clearAccessibilityFeaturesTestValue,
          );
          final repository = testExplorerRepository();
          final catalog = await repository.catalog();
          final pair = catalog.firstWhere((m) => m.gameId == '2026_01_NYJ_TEN');
          final game = Game(
            pair.gameId,
            pair.away,
            pair.home,
            'TEN',
            50,
            'Saved snapshot',
          );
          final switcherBundles = await Future.wait([
            for (final m in [pair, ...catalog.where((m) => m != pair)])
              repository.load(m.gameId),
          ]);
          const key = ValueKey('tactile-specimen');
          await tester.pumpWidget(
            RepaintBoundary(
              key: key,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: dark ? QuantlayTheme.dark : QuantlayTheme.light,
                home: Scaffold(
                  body: SingleChildScrollView(
                    child: Builder(
                      builder: (context) => Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 24,
                          children: [
                            QuantlayNavigation(
                              selected: 1,
                              onSelect: (_) {},
                              placement: phone
                                  ? QuantlayNavigationPlacement.bar
                                  : QuantlayNavigationPlacement.tray,
                            ),
                            SizedBox(
                              height: phone ? 190 : 180,
                              child: MatchupFrame(
                                gameKey: pair.gameId,
                                prominence: MatchupProminence.featured,
                                mediaHeight: phone ? 190 : 180,
                                child: MatchupScene(
                                  away: QuantlayTeams.of(pair.away),
                                  home: QuantlayTeams.of(pair.home),
                                  season: pair.season,
                                  details: true,
                                ),
                              ),
                            ),
                            Text(
                              'Saved 1 Sep 2026 · 15:09 UTC · fixed personnel',
                              style: context.qlText.labelSmall,
                            ),
                            if (phone)
                              MatchupRow(
                                game: game,
                                selected: true,
                                onOpen: (_) {},
                              )
                            else
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 20,
                                children: [
                                  for (final m in [pair, catalog.first])
                                    SizedBox(
                                      width: 320,
                                      height: GameCard.heightFor(context, 320),
                                      child: GameCard(
                                        game: Game(
                                          m.gameId,
                                          m.away,
                                          m.home,
                                          m.homeCode,
                                          50,
                                          'Saved snapshot',
                                        ),
                                        selected: m == pair,
                                        onOpen: (_) {},
                                      ),
                                    ),
                                ],
                              ),
                            GameSwitcher(
                              bundles: switcherBundles,
                              selectedGameId: pair.gameId,
                              onSelect: (_) {},
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.runAsync(() async {
            final context = tester.element(find.byType(Scaffold));
            for (final m in TeamMedia.cached!.teams.values) {
              await precacheImage(
                AssetImage(m['logoDark']['path'] as String),
                context,
              );
            }
          });
          await tester.pumpAndSettle();
          expect(find.text('Record —'), findsNothing);
          expect(find.byType(TactileFinish), findsWidgets);
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byKey(key),
            matchesGoldenFile(
              'goldens/tactile_${dark ? 'dark' : 'light'}_${phone ? 'phone' : 'desktop'}.png',
            ),
          );
        },
      );
    }
  }
