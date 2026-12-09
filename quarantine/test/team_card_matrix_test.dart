import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/data.dart';
import 'package:quantlay/model/team_media.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/game_card.dart';
import 'package:quantlay/widgets/games.dart';
import 'package:quantlay/widgets/matchup_geometry.dart';
import 'package:quantlay/widgets/matchup_rail.dart';
import 'package:quantlay/widgets/matchup_row.dart';
import 'package:quantlay/widgets/matchup_scene.dart';

/// The §10 review matrix: readable cards at 268, 320 and 380 logical pixels
/// for each assigned family, long names, a missing-mark fallback, both
/// selected states and 100% / 200% text — through the shipping widgets.
/// Not an assertion; a capture to look at.
///   flutter test test/team_card_matrix_test.dart
const widths = [268.0, 320.0, 380.0];

/// One fixture per assigned family, with a long name and a missing mark.
final specimens = <(String, Game, MatchupContourFamily?)>[
  ('arch', games.firstWhere((g) => g.id == 'den-kc'), null),
  ('arch · long', games.firstWhere((g) => g.id == 'nyg-was'), null),
  ('asymmetric', games.firstWhere((g) => g.id == 'sf-la'), null),
  ('asymmetric · long', games.firstWhere((g) => g.id == 'lac-lv'), null),
  ('chamfer (override)', games.firstWhere((g) => g.id == 'lac-lv'), MatchupContourFamily.chamfer),
  ('arch · no mark', const Game('den-kc', 'Nowhere Nomads', 'Kansas City', 'KC', 58, 'Sun 4:25 ET'), null),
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

  for (final path in ['frame', 'rail']) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('matrix $path ${scale}x', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(1500, scale == 1 ? 5200 : 7600);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        const key = ValueKey('matrix');
        final theme = QuantlayTheme.dark;
        Widget card(Game game, double width, bool selected, MatchupContourFamily? family) {
          if (path == 'frame') {
            return Builder(
              builder: (context) => SizedBox(
                width: width,
                height: GameCard.heightFor(context, width, items: [game]),
                child: GameCard(game: game, selected: selected, onOpen: (_) {}, family: family),
              ),
            );
          }
          final away = QuantlayTeams.of(game.away), home = QuantlayTeams.of(game.home);
          return Builder(
            builder: (context) {
              final text = context.qlText;
              const media = 160.0;
              return SizedBox(
                width: width,
                height: media + GamesSection.captionHeightFor(context, width, [game]),
                child: MatchupRailItem(
                  gameKey: game.id,
                  away: away,
                  home: home,
                  awayCode: MatchupRailItem.codeOf(away),
                  homeCode: MatchupRailItem.codeOf(home),
                  openness: 1,
                  selected: selected,
                  onTap: () {},
                  mediaHeight: media,
                  glyphSize: 68,
                  semanticsLabel: '${game.away} at ${game.home}',
                  caption: Padding(
                    padding: QuantlayMatchupShapes.captionInset,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${game.away} at ${game.home}', style: text.titleLarge),
                        const SizedBox(height: 6),
                        Text(game.time, style: text.bodySmall),
                        const SizedBox(height: 6),
                        Text(GameCard.readoutFor(game), style: text.bodySmall),
                        if (selected) Text('Selected', style: text.labelSmall),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        }
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: theme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('$path · ${scale}x text', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 12),
                        for (final (label, game, family) in specimens) ...[
                          Text(label, style: theme.textTheme.labelMedium),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 16,
                            runSpacing: 16,
                            crossAxisAlignment: WrapCrossAlignment.start,
                            children: [
                              for (final w in widths) card(game, w, false, family),
                              card(game, 320, true, family),
                            ],
                          ),
                          const SizedBox(height: 18),
                        ],
                        if (path == 'frame') ...[
                          Text('phone rows (MatchupRow) at 350', style: theme.textTheme.labelMedium),
                          const SizedBox(height: 6),
                          for (final (_, game, _) in specimens.take(4))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: SizedBox(
                                width: 350,
                                child: MatchupRow(game: game, selected: game.id == 'sf-la', onOpen: (_) {}),
                              ),
                            ),
                          const SizedBox(height: 18),
                          Text('featured banner (details) at 900 and 390', style: theme.textTheme.labelMedium),
                          const SizedBox(height: 6),
                          for (final w in [900.0, 390.0])
                            for (final id in ['den-kc', 'sf-la'])
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: SizedBox(
                                  width: w,
                                  height: 180,
                                  child: MatchupFrame(
                                    gameKey: id,
                                    prominence: MatchupProminence.featured,
                                    mediaHeight: 180,
                                    child: MatchupScene(
                                      away: QuantlayTeams.of(games.firstWhere((g) => g.id == id).away),
                                      home: QuantlayTeams.of(games.firstWhere((g) => g.id == id).home),
                                      details: true,
                                      season: 2026,
                                    ),
                                  ),
                                ),
                              ),
                        ],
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
        await tester.runAsync(() async {
          final boundary = tester.renderObject(find.byKey(key)) as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final tag = Platform.environment['MATRIX_TAG'] ?? 'after';
          final out = File('docs/evidence/team-card/matrix-$path-${scale.toInt()}x-$tag.png');
          out.writeAsBytesSync(bytes!.buffer.asUint8List());
          // ignore: avoid_print
          print('MATRIX ${out.path}');
        });
      });
    }
  }
}
