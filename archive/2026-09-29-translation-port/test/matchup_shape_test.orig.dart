
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/data.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/matchup_geometry.dart';
import 'package:quantlay/widgets/matchup_scene.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/homepage/returning_home.dart';

import 'support/explorer_fixture.dart';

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

  testWidgets(
    'featured hero aligns team identities around the central finding',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final controller = ExplorerController(
        repository: testExplorerRepository(),
      );
      await controller.load(leadGameId);
      for (final width in [1440.0, 390.0]) {
        tester.view.physicalSize = Size(width, 1100);
        await tester.pumpWidget(
          MaterialApp(
            theme: QuantlayTheme.light,
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ReturningHome(
                  controller: controller,
                  onExplore: () {},
                  stories: const [],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final title = tester.getRect(find.byType(ReturningHome));
        final frame = tester.getRect(
          find.byKey(const ValueKey('featured-game-hero')),
        );
        expect(frame.left, title.left);
        expect(frame.right, title.right);
        final away = tester.getRect(
          find.byKey(const ValueKey('featured-team-DEN')),
        );
        final home = tester.getRect(
          find.byKey(const ValueKey('featured-team-KC')),
        );
        expect(away.width, closeTo(home.width, .001));
        expect(away.top, home.top);
        expect(away.left - frame.left, closeTo(frame.right - home.right, .001));
        final finding = tester.getRect(
          find.byKey(const ValueKey('featured-win-finding')),
        );
        expect(finding.center.dx, closeTo(frame.center.dx, .001));
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );
}
