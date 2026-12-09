import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/game_switcher.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/matchup_scene.dart';

import 'theme_test.dart' show contrast;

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
}
