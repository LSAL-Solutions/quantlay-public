import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/data.dart';
import 'package:quantlay/model/team_media.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/games.dart';
import 'package:quantlay/widgets/matchup_geometry.dart';
import 'package:quantlay/widgets/matchup_rail.dart';

/// The outline at a progress, for a square item with a 64 token.
MatchupOutline outlineAt(
  double openness, {
  MatchupEdgeGlyph glyph = MatchupEdgeGlyph.x,
  MatchupContourFamily family = MatchupContourFamily.arch,
  Size box = const Size(320, 260),
  double media = 176,
}) => MatchupGeometry.outline(
  box: box,
  glyphSize: 64,
  glyphCentre: Offset(box.width / 2, media / 2),
  glyph: glyph,
  family: family,
  openness: openness,
  mediaHeight: media,
);

/// Samples of a closed path, for checking it stays a simple loop.
List<Offset> samplePath(Path path, {int count = 240}) {
  final out = <Offset>[];
  for (final metric in path.computeMetrics()) {
    for (var i = 0; i < count; i++) {
      final position = metric
          .getTangentForOffset(metric.length * i / count)
          ?.position;
      if (position != null) out.add(position);
    }
  }
  return out;
}

bool _crosses(Offset a, Offset b, Offset c, Offset d) {
  double side(Offset p, Offset q, Offset r) =>
      (q.dx - p.dx) * (r.dy - p.dy) - (q.dy - p.dy) * (r.dx - p.dx);
  final d1 = side(a, b, c), d2 = side(a, b, d);
  final d3 = side(c, d, a), d4 = side(c, d, b);
  return ((d1 > 0) != (d2 > 0)) && ((d3 > 0) != (d4 > 0));
}

/// Whether a closed sample loop crosses itself.
bool selfIntersects(List<Offset> loop) {
  final n = loop.length;
  for (var i = 0; i < n; i++) {
    for (var j = i + 2; j < n; j++) {
      if (i == 0 && j == n - 1) continue;
      if (_crosses(loop[i], loop[(i + 1) % n], loop[j], loop[(j + 1) % n])) {
        return true;
      }
    }
  }
  return false;
}

Future<void> pumpRail(
  WidgetTester tester, {
  required double width,
  List<Game>? items,
  required List<Game> opened,
}) async {
  tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(
    tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
  );
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 900);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: QuantlayTheme.dark,
      home: Scaffold(
        body: SingleChildScrollView(
          child: GamesSection(
            compact: false,
            items: items ?? games,
            onOpen: opened.add,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

List<MatchupRailItem> itemsOf(WidgetTester tester) =>
    tester.widgetList<MatchupRailItem>(find.byType(MatchupRailItem)).toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final font in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(font.$1)..addFont(rootBundle.load(font.$2))).load();
    }
    await TeamMedia.load();
  });

  test('every game keeps one glyph and one family, from its id alone', () {
    // Reproducible, and independent of order, selection and time.
    for (final game in games) {
      final glyph = QuantlayMatchupShapes.glyphFor(game.id);
      final family = matchupFamilyFor(game.id);
      for (var i = 0; i < 4; i++) {
        expect(QuantlayMatchupShapes.glyphFor(game.id), glyph);
        expect(matchupFamilyFor(game.id), family);
      }
    }
    // The fixture demonstrates both glyphs.
    final assigned = games.map((g) => QuantlayMatchupShapes.glyphFor(g.id));
    expect(assigned.toSet(), MatchupEdgeGlyph.values.toSet());
    // The two mappings are salted apart: neither is the other's shadow.
    // Over a synthetic slate every (glyph, family) pairing occurs.
    final pairs = {
      for (var i = 0; i < 64; i++)
        (QuantlayMatchupShapes.glyphFor('g$i'), matchupFamilyFor('g$i')),
    };
    expect(pairs.length, 4, reason: 'not a single joint mapping');
  });

  test('a slot reads its presentation from the extent it occupies', () {
    final wide = MatchupRailProfile.savedGames(1800);
    expect(wide.opennessFor(wide.readableExtent), 1);
    expect(
      wide.opennessFor(wide.readableExtent + 40),
      1,
      reason: 'a wider readable slot is still readable',
    );
    expect(wide.opennessFor(wide.edgeExtent), 0);
    expect(
      wide.opennessFor(wide.edgeExtent + 1),
      0,
      reason: 'a pixel of carousel rounding is not travel',
    );
    final mid = MatchupRailProfile.savedGames(700);
    expect(mid.compactExtent, isNotNull);
    expect(
      mid.opennessFor(mid.compactExtent!),
      closeTo(MatchupRailProfile.compactAnchor, 1e-9),
    );
    // Monotone from token to readable.
    var previous = -1.0;
    for (var e = mid.edgeExtent; e <= mid.readableExtent; e += 4) {
      final value = mid.opennessFor(e);
      expect(value, greaterThanOrEqualTo(previous));
      previous = value;
    }
    // A unit profile reads the same way.
    final switcher = MatchupRailProfile.switcher(1000);
    expect(switcher.opennessFor(switcher.readableExtent), 1);
    expect(switcher.opennessFor(switcher.edgeExtent), 0);
  });

  test('the Saved games rail is fitted to its width, never proportioned', () {
    // A wide rail adds readable neighbours within the cap and keeps its
    // edges close to their glyphs.
    final p1800 = MatchupRailProfile.savedGames(1800);
    expect(p1800.extents.length, 6, reason: '${p1800.extents}');
    expect(
      p1800.extents.take(4).every((e) => e >= 300 && e <= 400),
      isTrue,
      reason: '${p1800.extents}',
    );
    expect(
      p1800.extents.skip(4).every((e) => (e - p1800.edgeExtent).abs() <= 24),
      isTrue,
    );
    expect(p1800.glyphSize, inInclusiveRange(112, 136));
    final p1200 = MatchupRailProfile.savedGames(1200);
    expect(p1200.extents.length, 4, reason: '${p1200.extents}');
    expect(p1200.extents.take(3).every((e) => e >= 300 && e <= 400), isTrue);
    // A medium rail: readable neighbours first, a compact identity only
    // where the room beyond the cap holds one.
    final p768 = MatchupRailProfile.savedGames(768);
    expect(p768.extents.where((e) => e >= 290).length, greaterThan(1));
    expect(p768.extents.last, closeTo(p768.edgeExtent, 24));
    final p700 = MatchupRailProfile.savedGames(700);
    expect(p700.compactExtent, inInclusiveRange(136, 180));
    // Narrow rails keep the token while the card can be read, then give
    // the whole rail to one card.
    final p358 = MatchupRailProfile.savedGames(358);
    expect(p358.extents.length, 2, reason: '${p358.extents}');
    expect(p358.extents.first, inInclusiveRange(240, 320));
    expect(p358.glyphSize, inInclusiveRange(56, 72));
    final p272 = MatchupRailProfile.savedGames(272);
    expect(p272.extents.length, 1, reason: 'no edge below the narrow minimum');
    // Every composition fills its rail exactly, either side of each class.
    for (final w in [
      288.0,
      358.0,
      599.0,
      600.0,
      768.0,
      1024.0,
      1099.0,
      1100.0,
      1232.0,
      1800.0,
    ]) {
      final p = MatchupRailProfile.savedGames(w);
      final used =
          p.extents.fold(0.0, (a, b) => a + b) + p.gap * p.extents.length;
      expect(used, lessThanOrEqualTo(w + .01), reason: '$w');
      expect(w - used, lessThan(150), reason: 'modest whitespace at $w');
      expect(p.railWidthFor(games.length, w), closeTo(used, .01));
      expect(p.weights.length, p.extents.length);
      expect(
        p.extents.length == 1 || p.readableExtent <= MatchupRailProfile.cap,
        isTrue,
        reason: 'cap at $w: ${p.extents}',
      );
      expect(p.railWidthFor(2, w), lessThanOrEqualTo(w));
    }
    // A short slate keeps its own room: two games are two cards, not two
    // banners.
    expect(
      p1800.railWidthFor(2, 1800),
      closeTo(2 * (p1800.extents.first + p1800.gap), .01),
    );
    // Large text raises the floor: fewer cards, never narrower ones.
    final big = MatchupRailProfile.savedGames(1200, textScale: 2);
    expect(big.readableExtent, greaterThanOrEqualTo(p1200.readableExtent));
    expect(big.extents.length, lessThanOrEqualTo(p1200.extents.length));
  });

  test('the X opens outward and the O closes, without ever tangling', () {
    for (final glyph in MatchupEdgeGlyph.values) {
      for (final family in MatchupContourFamily.values) {
        for (final openness in [0.0, .25, .5, .75, 1.0]) {
          final outline = outlineAt(openness, glyph: glyph, family: family);
          final loop = samplePath(outline.outer, count: 160);
          expect(loop, isNotEmpty, reason: '$glyph $family @$openness');
          expect(
            selfIntersects(loop),
            isFalse,
            reason: 'no self-intersection: $glyph $family @$openness',
          );
          final bounds = outline.outer.getBounds();
          expect(bounds.width, greaterThan(8), reason: 'never collapses');
          expect(bounds.height, greaterThan(8));
        }
      }
    }
  });

  test('the O has a hole at the edge and none once it is open', () {
    expect(outlineAt(0, glyph: MatchupEdgeGlyph.o).hole, isNotNull);
    final holes = [
      for (final openness in [0.0, .15, .3, .45])
        outlineAt(
              openness,
              glyph: MatchupEdgeGlyph.o,
            ).hole?.getBounds().width ??
            0,
    ];
    for (var i = 1; i < holes.length; i++) {
      expect(holes[i], lessThan(holes[i - 1]), reason: 'the hole closes');
    }
    expect(outlineAt(.75, glyph: MatchupEdgeGlyph.o).hole, isNull);
    expect(outlineAt(1, glyph: MatchupEdgeGlyph.o).hole, isNull);
    // The X never has one.
    for (final openness in [0.0, .5, 1.0]) {
      expect(outlineAt(openness, glyph: MatchupEdgeGlyph.x).hole, isNull);
    }
  });

  test('the X is a surface with four arms and four recesses, not a letter', () {
    final closed = MatchupGeometry.xVertices(0);
    expect(closed, MatchupGeometry.xPolygon);
    const centre = Offset(.5, .5);
    // Four arms reach the bound; four recesses sit well inside it.
    final reach = closed.map((v) => (v - centre).distance).toList();
    final arms = reach.where((r) => r > .45).length;
    final recesses = reach.where((r) => r < .3).length;
    expect(arms, 8, reason: 'four arms, two corners each');
    expect(recesses, 4);
    // Opening moves each recess to the middle of its own side.
    final open = MatchupGeometry.xVertices(1);
    expect(open[1], const Offset(.5, 0));
    expect(open[4], const Offset(1, .5));
    expect(open[7], const Offset(.5, 1));
    expect(open[10], const Offset(0, .5));
    // And it is convex by then: no recess remains.
    final openReach = open.map((v) => (v - centre).distance);
    expect(openReach.reduce(math.min), greaterThan(.45));
  });

  test('the readable recipes are three visibly different contours', () {
    const size = Size(320, 260);
    final arch = MatchupContour.readable(
      MatchupContourFamily.arch,
      size,
      mediaHeight: 176,
    );
    final asymmetric = MatchupContour.readable(
      MatchupContourFamily.asymmetric,
      size,
      mediaHeight: 176,
    );
    final chamfer = MatchupContour.readable(
      MatchupContourFamily.chamfer,
      size,
      mediaHeight: 176,
    );
    // An arch: equal, broad top corners.
    expect(arch.radii[0], arch.radii[1]);
    expect(arch.radii[0], greaterThan(size.width * .4));
    expect(arch.radii[2], lessThan(arch.radii[0] / 3));
    // Asymmetric: one broad top corner, the opposite lower one next.
    expect(asymmetric.radii[0], closeTo(size.width * .32, .01));
    expect(asymmetric.radii[2], closeTo(size.width * .18, .01));
    expect(asymmetric.radii[1], lessThan(asymmetric.radii[2] / 2));
    // Chamfer: opposing cuts rather than radii.
    expect(chamfer.cuts[0], greaterThan(0));
    expect(chamfer.cuts[2], chamfer.cuts[0]);
    expect(chamfer.cuts[1], 0);
    expect(chamfer.radii[0], 0);
  });

  testWidgets('the rail settles into readable cards and real edge tokens', (
    tester,
  ) async {
    final opened = <Game>[];
    await pumpRail(tester, width: 1280, opened: opened);
    final items = itemsOf(tester);
    expect(items.length, greaterThanOrEqualTo(4));
    final settled = items.map((i) => i.openness).toList();
    expect(settled.first, 1, reason: 'the leading matchup is readable');
    expect(settled[1], 1, reason: 'and so is its readable neighbour');
    expect(
      settled.where((o) => o == 0).length,
      greaterThanOrEqualTo(2),
      reason: 'two edge tokens',
    );
    // Each token is one real game and names both teams.
    for (final item in items.where((i) => i.openness == 0)) {
      expect(games.any((g) => g.id == item.gameKey), isTrue);
      expect(find.text(item.awayCode), findsWidgets);
      expect(find.text('at ${item.homeCode}'), findsWidgets);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a token activates its own game, hole and all', (tester) async {
    final opened = <Game>[];
    await pumpRail(tester, width: 1280, opened: opened);
    final token = itemsOf(tester).lastWhere((i) => i.openness == 0);
    final game = games.firstWhere((g) => g.id == token.gameKey);
    final rect = tester.getRect(find.byKey(ValueKey('game-${game.id}')));
    expect(rect.width, greaterThanOrEqualTo(48));
    expect(rect.height, greaterThanOrEqualTo(48));
    // The centre is the O's hole and the X's crossing; it belongs to the
    // same target either way.
    await tester.tapAt(rect.center);
    await tester.pumpAndSettle();
    expect(opened, [game], reason: 'exactly one activation, of that game');
    // Targets do not overlap.
    final rects = itemsOf(tester)
        .map((i) => tester.getRect(find.byKey(ValueKey('game-${i.gameKey}'))))
        .toList();
    for (var i = 0; i < rects.length; i++) {
      for (var j = i + 1; j < rects.length; j++) {
        expect(
          rects[i].overlaps(rects[j]),
          isFalse,
          reason: 'targets $i and $j overlap',
        );
      }
    }
  });

  testWidgets('browsing changes no game, and the assignment survives it', (
    tester,
  ) async {
    final opened = <Game>[];
    await pumpRail(tester, width: 1280, opened: opened);
    final before = {
      for (final item in itemsOf(tester))
        item.gameKey: QuantlayMatchupShapes.glyphFor(item.gameKey),
    };
    for (var i = 0; i < 6; i++) {
      await tester.tap(find.byTooltip('Next games'));
      await tester.pumpAndSettle();
    }
    expect(opened, isEmpty, reason: 'browsing is not selecting');
    for (final item in itemsOf(tester)) {
      final was = before[item.gameKey];
      if (was != null) {
        expect(QuantlayMatchupShapes.glyphFor(item.gameKey), was);
      }
    }
    // The last game can be read.
    for (var i = 0; i < games.length; i++) {
      await tester.tap(find.byTooltip('Next games'));
      await tester.pumpAndSettle();
    }
    final last = itemsOf(tester).where((i) => i.gameKey == games.last.id);
    expect(last, isNotEmpty);
    expect(last.first.openness, 1, reason: 'the last game reads fully');
    expect(opened, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('one and two game slates keep the grammar', (tester) async {
    for (final count in [1, 2]) {
      final opened = <Game>[];
      await pumpRail(
        tester,
        width: 1280,
        items: games.take(count).toList(),
        opened: opened,
      );
      final items = itemsOf(tester);
      expect(items.length, count, reason: '$count games');
      expect(items.first.openness, 1);
      expect(
        items.map((i) => i.gameKey).toSet().length,
        count,
        reason: 'no duplicate to fill a slot',
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'a narrow rail at 200% text simplifies to one readable card, nothing lost',
    (tester) async {
      final opened = <Game>[];
      tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const ui.Size(320, 1400);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: GamesSection(compact: false, onOpen: opened.add),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final items = itemsOf(tester);
      // Below the narrow minimum at this text size there is no room for a
      // token beside a readable card: the rail is one card, and the arrows and
      // See all still browse the week.
      expect(items.length, greaterThanOrEqualTo(1));
      expect(items.first.openness, 1);
      expect(items.every((i) => i.openness == 1), isTrue, reason: 'no token');
      // The readable card still holds its whole title, unclipped.
      expect(
        find.text('${games.first.away} at ${games.first.home}'),
        findsOneWidget,
      );
      expect(find.byTooltip('Next games'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'a token sits on the media boundary, its label on the caption line',
    (tester) async {
      final opened = <Game>[];
      await pumpRail(tester, width: 1280, opened: opened);
      final profile = MatchupRailProfile.savedGames(1280);
      final items = itemsOf(tester);
      final token = items.firstWhere((i) => i.openness == 0);
      final card = items.first;
      expect(card.openness, 1);
      // Slot extents are the fitted ones.
      final tokenRect = tester.getRect(
        find.byKey(ValueKey('game-${token.gameKey}')),
      );
      final cardRect = tester.getRect(
        find.byKey(ValueKey('game-${card.gameKey}')),
      );
      expect(tokenRect.width, closeTo(profile.edgeExtent, 2.5));
      expect(cardRect.width, closeTo(profile.readableExtent, 2.5));
      // The token's label opens on the same line as the neighbouring caption's
      // title: the media boundary plus the captions' own inset.
      final label = tester.getRect(find.text(token.awayCode));
      final title = tester.getRect(
        find.text('${games.first.away} at ${games.first.home}'),
      );
      expect(label.top, closeTo(title.top, 1.5));
      expect(
        label.top,
        closeTo(
          cardRect.top +
              GamesSection.mediaHeightFor(1280) +
              QuantlayMatchupShapes.captionInset.top,
          1.5,
        ),
      );
      // The label is centred under a glyph that keeps to the start of a slot.
      expect(
        label.center.dx,
        closeTo(tokenRect.left + profile.edgeExtent / 2, 2),
      );
      expect(opened, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}
