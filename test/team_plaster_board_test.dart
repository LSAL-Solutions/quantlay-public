import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/model/team_media.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/matchup_scene.dart';

/// Renders the review board: every team's anchor, the pigment it is laid in, and the
/// finished textured card it produces — through the shipping widget, in both themes.
/// Not an assertion; run it to look at the palette.
///   flutter test test/team_plaster_board_test.dart
const board = <(String, String, String, String, String)>[
    ('ARI', 'Arizona', '#97233F', '#A5454E', 'Foxy'),
    ('ATL', 'Atlanta', '#A71930', '#8D2E2E', 'Toro Rosso'),
    ('BAL', 'Baltimore', '#241773', '#242A46', 'Nightlife'),
    ('BUF', 'Buffalo', '#00338D', '#234E89', 'Cobalt'),
    ('CAR', 'Carolina', '#0085CA', '#ADC7DE', 'Illusion'),
    ('CHI', 'Chicago', '#0B162A', '#234E89', 'Cobalt'),
    ('CIN', 'Cincinnati', '#FB4F14', '#B25A42', 'Hopper'),
    ('CLE', 'Cleveland', '#311D00', '#E1BD8F', 'Academy'),
    ('DAL', 'Dallas', '#041E42', '#234E89', 'Cobalt'),
    ('DEN', 'Denver', '#00234C', '#ADC7DE', 'Illusion'),
    ('DET', 'Detroit', '#004E89', '#234E89', 'Cobalt'),
    ('GB', 'Green Bay', '#203731', '#203731', 'Packers Green (team-derived)'),
    ('HOU', 'Houston', '#03202F', '#14566B', 'Kimono'),
    ('IND', 'Indianapolis', '#002C5F', '#ADC7DE', 'Illusion'),
    ('JAX', 'Jacksonville', '#006778', '#14566B', 'Kimono'),
    ('KC', 'Kansas City', '#E31837', '#A5454E', 'Foxy'),
    ('LAC', 'Los Angeles Chargers', '#007BC7', '#234E89', 'Cobalt'),
    ('LAR', 'Los Angeles', '#003594', '#234E89', 'Cobalt'),
    ('LV', 'Las Vegas', '#A5ACAF', '#B9B5BD', 'Magic Potion'),
    ('MIA', 'Miami', '#005778', '#14566B', 'Kimono'),
    ('MIN', 'Minnesota', '#4F2683', '#4F2683', 'Vikings Purple (team-derived)'),
    ('NE', 'New England', '#002244', '#ADC7DE', 'Illusion'),
    ('NO', 'New Orleans', '#9F8958', '#EBBA44', 'Roma'),
    ('NYG', 'New York Giants', '#0B2265', '#242A46', 'Nightlife'),
    ('NYJ', 'New York Jets', '#003F2D', '#AFC5B7', 'Gypsy Eyes'),
    ('PHI', 'Philadelphia', '#004C54', '#C6E7E8', 'Playa'),
    ('PIT', 'Pittsburgh', '#FFB612', '#E3B64C', 'Dylan'),
    ('SEA', 'Seattle', '#69BE28', '#546C45', 'Pioneer'),
    ('SF', 'San Francisco', '#AA0000', '#BB7C68', 'Copper Rose'),
    ('TB', 'Tampa Bay', '#D50A0A', '#B25A42', 'Hopper'),
    ('TEN', 'Tennessee', '#4495D2', '#ADC7DE', 'Illusion'),
    ('WAS', 'Washington', '#5A1414', '#8D2E2E', 'Toro Rosso'),
];

/// One real fixture per team, so all 32 appear exactly once and the pairings shown are
/// the ones that actually meet on screen.
const fixtures = <(String, String)>[
  ('Chicago', 'Carolina'),
  ('Cleveland', 'Jacksonville'),
  ('Dallas', 'New York Giants'),
  ('Denver', 'Kansas City'),
  ('New England', 'Seattle'),
  ('San Francisco', 'Los Angeles'),
  ('Tampa Bay', 'Cincinnati'),
  ('New Orleans', 'Arizona'),
  ('Pittsburgh', 'New York Jets'),
  ('Miami', 'Indianapolis'),
  ('Los Angeles Chargers', 'Houston'),
  ('Minnesota', 'Green Bay'),
  ('Detroit', 'Philadelphia'),
  ('Tennessee', 'Buffalo'),
  ('Washington', 'Atlanta'),
  ('Baltimore', 'Los Angeles'),
];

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

  for (final dark in [true, false]) {
    testWidgets('plaster board ${dark ? 'dark' : 'light'}', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1500, 3100);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      const key = ValueKey('plaster-board');
      final theme = dark ? QuantlayTheme.dark : QuantlayTheme.light;

      Widget chip(Color c, String caption, {double w = 86}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: w,
            height: 30,
            decoration: BoxDecoration(
              color: c,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(height: 2),
          SizedBox(
            width: w,
            child: Text(
              caption,
              style: TextStyle(
                fontSize: 8.5,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: theme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Team plaster — ${dark ? 'dark' : 'light'} theme',
                        style: theme.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'anchor (published team colour)  →  pigment (Portola shade)  →  '
                        'base / lighter / deeper, then the finished card',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 16),
                      // Finished cards: one real fixture per team.
                      Wrap(
                        spacing: 14,
                        runSpacing: 14,
                        children: [
                          for (final f in fixtures)
                            SizedBox(
                              width: 340,
                              height: 104,
                              child: MatchupFrame(
                                gameKey: '${f.$1}-${f.$2}',
                                prominence: MatchupProminence.compact,
                                mediaHeight: 104,
                                child: MatchupScene(
                                  away: QuantlayTeams.of(f.$1),
                                  home: QuantlayTeams.of(f.$2),
                                  season: 2026,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      Text('Provenance', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 18,
                        runSpacing: 12,
                        children: [
                          for (final t in board)
                            Builder(
                              builder: (context) {
                                final p = QuantlayTeamPlasters.of(t.$1)!;
                                return SizedBox(
                                  width: 340,
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      SizedBox(
                                        width: 34,
                                        child: Text(
                                          t.$1,
                                          style: theme.textTheme.labelMedium,
                                        ),
                                      ),
                                      chip(
                                        Color(
                                          int.parse(
                                                t.$3.substring(1),
                                                radix: 16,
                                              ) |
                                              0xff000000,
                                        ),
                                        'anchor ${t.$3}',
                                        w: 52,
                                      ),
                                      const SizedBox(width: 5),
                                      chip(
                                        Color(
                                          int.parse(
                                                t.$4.substring(1),
                                                radix: 16,
                                              ) |
                                              0xff000000,
                                        ),
                                        t.$5,
                                        w: 62,
                                      ),
                                      const SizedBox(width: 5),
                                      chip(p.deeper, 'deeper', w: 46),
                                      chip(p.base, 'BASE', w: 52),
                                      chip(p.lighter, 'lighter', w: 46),
                                    ],
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    ],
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
          for (final k in ['logo', 'logoDark']) {
            await precacheImage(AssetImage(m[k]['path'] as String), context);
          }
        }
      });
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.runAsync(() async {
        final boundary =
            tester.renderObject(find.byKey(key)) as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final out = File(
          'docs/evidence/team-plaster-board-${dark ? 'dark' : 'light'}.png',
        );
        out.writeAsBytesSync(bytes!.buffer.asUint8List());
        // ignore: avoid_print
        print('BOARD ${out.path} ${out.lengthSync()} bytes');
      });
    });
  }
}
