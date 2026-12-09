import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/data.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/game_card.dart';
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

  for (final reduced in [false, true]) {
    testWidgets(
      'selection adds the perimeter and moves nothing; reduced=$reduced',
      (tester) async {
        tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(disableAnimations: reduced);
        addTearDown(
          tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        const game = Game(
          '2026_01_DEN_KC',
          'Denver',
          'Kansas City',
          'KC',
          50,
          'Saved snapshot',
        );
        final selection = ValueNotifier(false);
        addTearDown(selection.dispose);
        final opened = <Game>[];
        await tester.pumpWidget(
          MaterialApp(
            theme: QuantlayTheme.dark,
            home: Scaffold(
              body: SingleChildScrollView(
                child: Center(
                  child: SizedBox(
                    width: 320,
                    child: Builder(
                      builder: (context) => SizedBox(
                        height: GameCard.heightFor(context, 320, items: [game]),
                        child: ValueListenableBuilder<bool>(
                          valueListenable: selection,
                          builder: (context, selected, _) => GameCard(
                            game: game,
                            selected: selected,
                            onOpen: opened.add,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final frame = find.byType(MatchupFrame);
        final material = find
            .descendant(of: frame, matching: find.byType(Material))
            .first;
        final title = find.text('Denver at Kansas City');
        final image = find.byType(Image).first;
        final away = find.text('DEN');
        final cardRect = tester.getRect(frame),
            titleRect = tester.getRect(title),
            imageRect = tester.getRect(image),
            awayRect = tester.getRect(away);
        MatchupContourBorder shape() =>
            tester.widget<Material>(material).shape! as MatchupContourBorder;
        final resting = shape();
        expect(resting.side.width, lessThanOrEqualTo(1));
        selection.value = true;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 90));
        await tester.pumpAndSettle();
        // Version 3: selection is the perimeter and the reserved label. The
        // contour, the media, the marks and the caption do not move — inside
        // a rail the scroll owns the shape, and outside one nothing competes.
        final selected = shape();
        expect(selected.side.width, 2);
        expect(selected.family, resting.family);
        expect(selected.mediaHeight, resting.mediaHeight);
        expect(tester.getRect(frame), cardRect);
        expect(tester.getRect(title), titleRect);
        expect(tester.getRect(image), imageRect);
        expect(tester.getRect(away), awayRect);
        expect(opened, isEmpty);
        final pointer = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await pointer.addPointer(location: const Offset(1, 1));
        await pointer.moveTo(tester.getCenter(material));
        await tester.pumpAndSettle();
        // Hover is a tone on the surface, never a shape.
        expect(shape(), selected, reason: 'hover keeps the contour');
        expect(tester.getRect(title), titleRect);
        expect(tester.getRect(image), imageRect);
        await pointer.moveTo(const Offset(1, 1));
        await tester.pumpAndSettle();
        await pointer.removePointer();
        selection.value = false;
        await tester.pumpAndSettle();
        expect(shape().side.width, lessThanOrEqualTo(1));
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final ink = tester.widget<InkWell>(
          find.byKey(const ValueKey('game-2026_01_DEN_KC')),
        );
        expect(ink.statesController!.value, contains(WidgetState.focused));
        expect(selection.value, isFalse);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(opened, [game]);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('every family keeps identity, marks and caption inside the path, '
      'at readable widths and 200%', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const game = Game(
      '2026_01_ARI_LAC',
      'Arizona',
      'Los Angeles Chargers',
      'ARI',
      52,
      'Saved 1 Sep 2026',
    );
    for (final scale in [1.0, 2.0]) {
      for (final width in [268.0, 320.0, 380.0]) {
        for (final family in MatchupContourFamily.values) {
          tester.view.physicalSize = Size(width + 40, 1400);
          await tester.pumpWidget(
            MaterialApp(
              theme: QuantlayTheme.light,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(scale),
                  disableAnimations: true,
                ),
                child: child!,
              ),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Center(
                    child: SizedBox(
                      width: width,
                      child: Builder(
                        builder: (context) => SizedBox(
                          height: GameCard.heightFor(
                            context,
                            width,
                            items: [game],
                          ),
                          child: GameCard(
                            game: game,
                            selected: true,
                            onOpen: (_) {},
                            family: family,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final material = find
              .descendant(
                of: find.byType(MatchupFrame),
                matching: find.byType(Material),
              )
              .first;
          final m = tester.widget<Material>(material),
              box = tester.getRect(material);
          final path = m.shape!.getOuterPath(Offset.zero & box.size);
          final tag = '$family @$width ×$scale';
          // Identity is whole: the code and its role, both sides, never
          // scaled or clipped — and the marks, whenever they are shown.
          for (final finder in [
            find.text('AWAY'),
            find.text('HOME'),
            find.text('ARI'),
            find.text('LAC'),
            find.text('Arizona at Los Angeles Chargers'),
            find.text(GameCard.readoutFor(game)),
            find.text('Saved 1 Sep 2026'),
            find.text('Selected'),
            find.byType(Image),
          ]) {
            for (final element in finder.evaluate()) {
              final rect = tester
                  .getRect(find.byWidget(element.widget))
                  .shift(-box.topLeft)
                  .deflate(.5);
              for (final p in [
                rect.topLeft,
                rect.topRight,
                rect.bottomLeft,
                rect.bottomRight,
              ]) {
                expect(
                  path.contains(p),
                  isTrue,
                  reason: '$tag: ${element.widget.runtimeType} at $p',
                );
              }
            }
          }
          for (final code in ['ARI', 'LAC']) {
            expect(find.text(code), findsOneWidget, reason: '$tag: $code');
          }
          expect(tester.takeException(), isNull, reason: tag);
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
