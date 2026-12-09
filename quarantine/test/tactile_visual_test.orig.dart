import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/data.dart';
import 'package:quantlay/features/explorer/game_switcher.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/game_card.dart';
import 'package:quantlay/widgets/matchup_row.dart';
import 'package:quantlay/widgets/matchup_scene.dart';
import 'package:quantlay/widgets/navigation.dart';
import 'package:quantlay/widgets/tactile_finish.dart';

import 'theme_test.dart' show contrast;
import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final f in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(f.$1)..addFont(rootBundle.load(f.$2))).load();
    }
    await TeamMedia.load();
  });
  test('all team identities remain readable over the brightest finish', () {
    final finish = QuantlayTheme.light.extension<QuantlayTactile>()!;
    for (final team in QuantlayTeams.table.values) {
      var field = QuantlayMatchupStyle.field(team.primary);
      // Conservative: both light pools and the grain at their full opacity.
      for (final factor in [
        QuantlayTactile.mediaStrength,
        QuantlayTactile.mediaStrength,
        .4 * QuantlayTactile.mediaStrength,
      ]) {
        field = Color.alphaBlend(
          finish.light.withValues(alpha: finish.light.a * factor),
          field,
        );
      }
      // 4.0 under the user's 19 Sep ruling (team-field brush at .6).
      expect(
        contrast(QuantlayMatchupStyle.secondaryInk, field),
        greaterThanOrEqualTo(4.0),
        reason: team.abbreviation,
      );
      expect(
        TeamMedia.cached!.helmet(team.abbreviation, season: 2026, home: false),
        isNull,
      );
    }
  });
  test('home/away companions and player variants retain readable contrast', () {
    for (final team in QuantlayTeams.table.values) {
      for (final home in [true, false]) {
        for (var variant = 0; variant < 3; variant++) {
          final finish = QuantlayMatchupStyle.finish(
            team,
            home: home,
            variation: variant,
          );
          expect(
            contrast(finish.secondaryInk, finish.field),
            greaterThanOrEqualTo(4.5),
            reason: '${team.abbreviation}: $home / $variant',
          );
        }
      }
      // The away-pale / home-deep polarity is gone on purpose. It forced every away
      // half to HSL lightness .73 and clamped every home half into [.20,.255], which
      // collapsed 32 teams onto 8 deep tones and 5 pale ones and parked both inside the
      // site's own neutral band. A team now carries the same plaster on either side, and
      // the side is read from the HOME/AWAY label, the position and the logo.
      // The laws that replaced it are in test/team_plaster_test.dart.
    }
  });
  testWidgets('matchup remains bounded during a collapsing carousel slot', (
    tester,
  ) async {
    for (final width in [0.0, 1.5, 2.0, 40.0, 90.0, 140.0]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                height: 88,
                child: MatchupScene(
                  away: QuantlayTeams.of('New York Jets'),
                  home: QuantlayTeams.of('Tennessee'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'slot width $width');
    }
  });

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
}
