
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/data.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/matchup_geometry.dart';
import 'package:quantlay/widgets/matchup_scene.dart';


void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final f in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('Newsreader', 'assets/fonts/Newsreader.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(f.$1)..addFont(rootBundle.load(f.$2))).load();
    }
  });

  test('versioned game shapes use reproducible FNV-1a assignments', () {
    expect(QuantlayMatchupShapes.stableHash('hello'), 0x4f9f2cab);
    expect(QuantlayMatchupShapes.stableHash('2:2026_01_DEN_KC'), 0x4bb785a6);
    expect(QuantlayMatchupShapes.stableHash('2:2026_01_ARI_LAC'), 0x45559e45);
    expect(
      QuantlayMatchupShapes.variantFor('2026_01_DEN_KC'),
      MatchupSilhouette.roundOpposite,
    );
    expect(
      QuantlayMatchupShapes.variantFor('2026_01_ARI_LAC'),
      MatchupSilhouette.offsetCap,
    );
    final before = {
      for (final g in games) g.id: QuantlayMatchupShapes.variantFor(g.id),
    };
    final after = {
      for (final g in games.reversed)
        g.id: QuantlayMatchupShapes.variantFor(g.id),
    };
    expect(after, before);
  });

  /// Points along a path, for comparing two evaluations of one contour.
  List<Offset> sample(Path path, {int count = 64}) => [
    for (final metric in path.computeMetrics())
      for (var i = 0; i < count; i++)
        metric.getTangentForOffset(metric.length * i / count)!.position,
  ];

  test('the frame draws the rail\'s readable endpoint: one definition', () {
    // Version 3: the card and the carousel evaluate the same contour. The
    // frame's shape is the geometry at openness 1, and that endpoint does not
    // depend on which edge glyph the game contracts into.
    const size = Size(320, 335);
    for (final family in MatchupContourFamily.values) {
      final border = MatchupContourBorder(family: family, mediaHeight: 195);
      final frame = sample(border.getOuterPath(Offset.zero & size));
      for (final glyph in MatchupEdgeGlyph.values) {
        final rail = sample(
          MatchupGeometry.outline(
            box: size,
            glyphSize: 64,
            glyphCentre: const Offset(160, 97),
            glyph: glyph,
            family: family,
            openness: 1,
            mediaHeight: 195,
          ).outer,
        );
        expect(rail.length, frame.length, reason: '$family $glyph');
        for (var i = 0; i < rail.length; i++) {
          expect(
            (rail[i] - frame[i]).distance,
            lessThan(.5),
            reason: '$family $glyph point $i',
          );
        }
      }
    }
  });

}
