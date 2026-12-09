// Stale cases cut from test/matchup_rail_test.dart on 2026-09-24 (stale-code quarantine).
// They need symbols from quarantined lib files: GamesSection (lib/widgets/games.dart).
// Lines 67-101 are the top-level helpers pumpRail() and itemsOf(), used only by the moved cases; the rest sat inside main().
// Original line ranges (1-based, in the unedited file, which is kept whole at
// quarantine/test/matchup_rail_test.orig.dart): 67-101, 334-528.
// To restore: paste each block back at its line, or restore the .orig.dart file.
// This snippet is not a standalone library and is not analyzed.

// ---- test/matchup_rail_test.dart lines 67-101 ----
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


// ---- test/matchup_rail_test.dart lines 334-528 ----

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
