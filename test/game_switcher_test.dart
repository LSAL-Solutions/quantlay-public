import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/game_switcher.dart';
import 'package:quantlay/features/homepage/slate_schedule.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/venue/venue.dart' show Venues;
import 'package:quantlay/layout/compact_layout.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';

Map<String, dynamic> scoreRow(
  ExplorerBundle b,
  int index, {
  bool live = false,
}) {
  final start = index == 0
      ? DateTime.utc(2026, 9, 11, 0, 20)
      : index < 9
      ? DateTime.utc(2026, 9, 13, 17)
      : index < 12
      ? DateTime.utc(2026, 9, 13, 20, 5)
      : index == 12
      ? DateTime.utc(2026, 9, 13, 20, 25)
      : index == 13
      ? DateTime.utc(2026, 9, 14, 0, 20)
      : DateTime.utc(2026, 9, 15, 0, 15);
  return {
    'gameId': b.member.gameId,
    'season': b.season,
    'home': b.homeCode,
    'away': b.awayCode,
    'awayScore': live ? 10 : null,
    'homeScore': live ? 7 : null,
    'phase': live ? 'live' : 'pregame',
    'status': live ? 'Q3' : 'Scheduled',
    'source': 'Explicit schedule fixture',
    'url': 'https://example.org/schedule',
    'updatedAt': '2026-09-13T18:00:00Z',
    'resultDetails': {
      'season': b.season,
      'week': b.week,
      'home': b.homeCode,
      'away': b.awayCode,
      'kickoff': start.toIso8601String(),
    },
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<ExplorerBundle> bundles;
  late List<Map<String, dynamic>> rows;
  setUpAll(() async {
    for (final font in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(font.$1)..addFont(rootBundle.load(font.$2))).load();
    }
    await TeamMedia.load();
    final repository = testExplorerRepository();
    bundles = await Future.wait([
      for (final member in await repository.catalog())
        repository.load(member.gameId),
    ]);
  });
  setUp(() {
    rows = [
      for (final (i, b) in bundles.indexed)
        scoreRow(b, i, live: i == 3 || i == 12),
    ];
  });

  List<LiveScore> scores() => rows.map(LiveScore.fromJson).toList();
  LiveFeedRepository feed() {
    final f = LiveFeedRepository();
    f.accept({
      'object': 'QuantlayLiveFeedV1',
      'healthy': true,
      'freshForSeconds': 120,
      'lastSuccessAt': '2026-09-13T18:00:00Z',
      'scores': rows,
      'prices': [],
      'reports': [],
    });
    addTearDown(f.dispose);
    return f;
  }

  test('one Eastern calendar: chronological slots, category counts, separate late kickoffs', () {
    final s = SlateSchedule(bundles.reversed.toList(), scores());
    expect(s.games.map((g) => g.id), bundles.map((b) => b.member.gameId));
    expect(
      {for (final f in s.filters) f.label: f.count},
      {
        'All': 16,
        'Thu': 1,
        'Sun early': 8,
        'Sun late': 4,
        'SNF': 1,
        'MNF': 2,
        'Live': 2,
      },
    );
    final slots = s.slots(liveFirst: false);
    expect(slots.map((s) => s.label), [
      'Thu 8:20 PM',
      'Sun 1:00 PM',
      'Sun 4:05 PM',
      'Sun 4:25 PM',
      'Sun 8:20 PM',
      'Mon 8:15 PM',
    ]);
    expect(SlateSchedule.eastern(DateTime.utc(2026, 1, 4, 18)).hour, 13);
    expect(SlateSchedule.eastern(DateTime.utc(2026, 9, 13, 17)).hour, 13);
  });

  test('live-first pins once; finals return to their scheduled slot', () {
    var s = SlateSchedule(bundles, scores());
    final pinned = s.slots();
    expect(pinned.first.live, isTrue);
    expect(pinned.first.games, hasLength(2));
    expect(
      pinned.expand((s) => s.games).map((g) => g.id).toSet(),
      hasLength(16),
    );
    expect(pinned.expand((s) => s.games), hasLength(16));
    rows[3]['phase'] = 'finalScore';
    rows[3]['status'] = 'Final';
    s = SlateSchedule(bundles, scores());
    expect(s.slots().first.games, hasLength(1));
    expect(
      s
          .slots()
          .singleWhere((s) => s.label == 'Sun 1:00 PM')
          .games
          .map((g) => g.id),
      contains(bundles[3].member.gameId),
    );
  });

  test('missing, conflicting, postponed and wrong-week schedules never borrow issue dates', () {
    expect(SlateSchedule(bundles, []).slots().single.label, 'Time TBC');
    (rows[0]['resultDetails'] as Map)['week'] = 2;
    rows[1]['phase'] = 'postponed';
    (rows[2]['resultDetails'] as Map)['kickoff'] = '2026-09-13T17:00:00';
    rows.add(Map<String, dynamic>.from(rows[4]));
    final s = SlateSchedule(bundles, scores());
    expect(s.games.where((g) => g.kickoff == null), hasLength(4));
    expect(s.slots().last.label, 'Time TBC');
    expect(s.games, hasLength(16));
  });

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    double width = 1440,
    double scale = 1,
    LiveFeedRepository? source,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 1000);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: TextScaler.linear(scale),
          ),
          child: child!,
        ),
        home: QuantlayLiveScope(
          repository: source ?? feed(),
          child: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  Finder item(String id) =>
      find.byKey(ValueKey('slate-finder-slot-game-$id'));

  testWidgets('each game stands raised off the tray, its shadow unclipped and in its room', (tester) async {
    await pump(
      tester,
      GameSwitcher(bundles: bundles, selectedGameId: bundles[3].member.gameId, onSelect: (_) {}),
      width: 390,
    );
    final surfaces = QuantlayTheme.dark.extension<QuantlaySurfaces>()!;
    final carousel = find.byKey(const ValueKey('slate-finder-games'));
    expect(tester.widget<CarouselView>(carousel).itemClipBehavior, Clip.none);
    final room = surfaces.tileLiftRoom;
    expect(room.bottom, greaterThan(room.top));
    final shown = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('slate-finder-slot-game-'),
    );
    expect(shown, findsAtLeastNWidgets(2));
    for (final slot in shown.evaluate().take(3).map((e) => find.byWidget(e.widget))) {
      final tile = find.descendant(of: slot, matching: find.byType(AnimatedContainer)).first;
      final decoration = tester.widget<AnimatedContainer>(tile).decoration! as ShapeDecoration;
      expect(decoration.shadows, surfaces.tileLift);
      // The carousel clips: the shadow keeps inside it, above and below the tile.
      final box = tester.getRect(carousel), at = tester.getRect(tile);
      expect(at.top - box.top, greaterThanOrEqualTo(room.top));
      expect(box.bottom - at.bottom, greaterThanOrEqualTo(room.bottom));
    }
  });

  for (final (width, scale) in [
    (1440.0, 1.0),
    (834.0, 1.0),
    (390.0, 1.0),
    (320.0, 2.0),
  ]) {
    testWidgets('the strip and its finder show the week at $width / $scale', (
      tester,
    ) async {
      final source = feed();
      await pump(
        tester,
        GameSwitcher(
          bundles: bundles,
          selectedGameId: bundles[3].member.gameId,
          onSelect: (_) {},
        ),
        width: width,
        scale: scale,
        source: source,
      );
      // Every width shows the week as the strip of tiles, the reader's game
      // among them (owner 2026-10-13: "they all adopt the new rail").
      expect(find.byKey(const ValueKey('slate-finder-games')), findsOneWidget);
      expect(item(bundles[3].member.gameId), findsOneWidget);
      // The top bar's search mark opens the week as rows grouped under
      // kickoff headers, narrowing as the reader types; clearing restores
      // the week. The finder in front holds the mark's action.
      expect(QCompactFinder.open.value, isNotNull);
      QCompactFinder.open.value!();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('slate-finder-list')), findsOneWidget);
      expect(
        find.byKey(ValueKey('slate-finder-${bundles.first.member.gameId}')),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('slate-finder-search')),
        bundles[3].awayCode.toLowerCase(),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey('slate-finder-${bundles[3].member.gameId}')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('slate-finder-count')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('slate-finder-clear')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey('slate-finder-${bundles.first.member.gameId}')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('each tile carries its day once it is more than initials, not only the first of a day', (
    tester,
  ) async {
    await pump(
      tester,
      GameSwitcher(
        bundles: bundles,
        selectedGameId: bundles[3].member.gameId,
        onSelect: (_) {},
      ),
      width: 1440,
    );
    final stamps = [
      for (final d in SlateSchedule.days) d.toUpperCase(),
    ];
    final shown = [
      for (final s in stamps)
        (s, find.descendant(
          of: find.byKey(const ValueKey('slate-finder-games')),
          matching: find.text(s),
        ).evaluate().length),
    ].where((e) => e.$2 > 0).toList();
    // More tiles carry a day than there are days among them; the small tile
    // at the strip's end is the initials alone.
    expect(shown.fold<int>(0, (n, e) => n + e.$2), greaterThan(shown.length));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'keyboard moves games and slots without activation; Enter opens exact forecast',
    (tester) async {
      final opened = <ExplorerMember>[];
      await pump(
        tester,
        GameSwitcher(
          bundles: bundles,
          selectedGameId: bundles[3].member.gameId,
          onSelect: opened.add,
        ),
      );
      // The strip's game, its own focus beneath its key (the tile strip at
      // every width, owner 2026-10-13).
      final firstFocus = tester.widget<Focus>(
        find
            .descendant(
              of: find.byKey(
                ValueKey('slate-finder-slot-game-${bundles[3].member.gameId}'),
              ),
              matching: find.byType(Focus),
            )
            .first,
      );
      firstFocus.focusNode!.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(opened, isEmpty);
      // Enter opens the game the arrow moved to: the next along the strip,
      // not the one it started on.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(opened.single.gameId, isNot(bundles[3].member.gameId));
      // Shift moves a kickoff at a time: the game it opens is in another
      // slot than the one before it.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(opened, hasLength(2));
      expect(opened.last.gameId, isNot(opened.first.gameId));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'the band keeps the current game in the strip and opens the one tapped',
    (tester) async {
      final source = feed();
      final taps = <ExplorerMember>[];
      Future<void> show(String selected, {bool enabled = true}) => pump(
        tester,
        GamesBand(
          bundles: bundles,
          selectedGameId: selected,
          enabled: enabled,
          onSelect: taps.add,
        ),
        source: source,
      );
      await show(leadGameId);
      expect(item(leadGameId), findsOneWidget);
      final current = bundles[3].member.gameId;
      await show(current);
      final frame = tester.getRect(
        find.byKey(const ValueKey('slate-finder-games')),
      );
      final card = tester.getRect(item(current));
      expect(card.left, greaterThanOrEqualTo(frame.left - 1));
      expect(card.right, lessThanOrEqualTo(frame.right + 1));
      final other = bundles[4].member.gameId;
      await tester.tap(item(other));
      await tester.pumpAndSettle();
      expect(taps.single.gameId, other);
      await show(current, enabled: false);
      await tester.tap(item(other), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(taps, hasLength(1));
    },
  );

  testWidgets(
    'with no game open (the week) the strip marks none; a game\'s own page '
    'marks its game alone',
    (tester) async {
      final source = feed();
      Iterable<Semantics> marked() => find
          .byWidgetPredicate(
            (w) =>
                w is Semantics &&
                w.key is ValueKey<String> &&
                (w.key! as ValueKey<String>).value.startsWith(
                  'slate-finder-slot-game-',
                ) &&
                w.properties.selected == true,
          )
          .evaluate()
          .map((e) => e.widget as Semantics);
      // Nothing open: not even the game the week leads with is marked
      // (owner 2026-10-17: "this week page lands with the tile selected
      // which it should not").
      await pump(
        tester,
        GamesBand(bundles: bundles, selectedGameId: null, onSelect: (_) {}),
        source: source,
      );
      expect(marked(), isEmpty);
      final current = bundles[3].member.gameId;
      await pump(
        tester,
        GamesBand(bundles: bundles, selectedGameId: current, onSelect: (_) {}),
        source: source,
      );
      expect(
        marked().map((s) => (s.key! as ValueKey<String>).value),
        ['slate-finder-slot-game-$current'],
      );
    },
  );

  group('a tapped game opens to its full tile where it stands', () {
    // The tiles on a phone's strip, left to right: id and width. The strip
    // draws the games on screen and a little beyond; only those within the
    // line count.
    List<({String id, double left, double width})> strip(WidgetTester t) {
      final frame = t.getRect(find.byKey(const ValueKey('slate-finder-games')));
      final tiles = <({String id, double left, double width})>[];
      for (final e in find
          .byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                (w.key! as ValueKey<String>).value.startsWith(
                  'slate-finder-slot-game-',
                ),
          )
          .evaluate()) {
        final id = (e.widget.key! as ValueKey<String>).value.substring(
          'slate-finder-slot-game-'.length,
        );
        final r = t.getRect(find.byKey(e.widget.key!));
        if (r.width > 1 && r.left >= frame.left - 1 && r.left < frame.right - 1) {
          tiles.add((id: id, left: r.left, width: r.width));
        }
      }
      return tiles..sort((a, b) => a.left.compareTo(b.left));
    }

    Future<void> phone(WidgetTester tester, {List<ExplorerMember>? taps}) =>
        pump(
          tester,
          GamesBand(
            bundles: bundles,
            selectedGameId: bundles.first.member.gameId,
            onSelect: (m) => taps?.add(m),
          ),
          width: 390,
        );

    testWidgets('the third tile takes the large share, the same games stay', (
      tester,
    ) async {
      final taps = <ExplorerMember>[];
      await phone(tester, taps: taps);
      final before = strip(tester);
      expect(before.length, greaterThanOrEqualTo(3));
      // As it was: large, then medium, then small.
      expect(before[0].width, greaterThan(before[1].width));
      expect(before[1].width, greaterThan(before[2].width));

      await tester.tap(item(before[2].id));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final after = strip(tester);
      // The tap still opens the game.
      expect(taps.single.gameId, before[2].id);
      // The same games are in view, in the same order, from the same edge.
      expect([for (final t in after.take(3)) t.id], [
        for (final t in before.take(3)) t.id,
      ]);
      expect(after[0].left, closeTo(before[0].left, 1));
      // The tapped tile is as wide as the strip's large one was; the ones
      // ahead of it gave way.
      expect(after[2].width, closeTo(before[0].width, 1.5));
      expect(after[0].width, lessThan(after[2].width));
      expect(after[1].width, lessThan(after[2].width));
      expect(after[0].width, lessThan(after[1].width));
    });

    testWidgets('the second tile: the ones on either side give way', (
      tester,
    ) async {
      await phone(tester);
      final before = strip(tester);
      await tester.tap(item(before[1].id));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final after = strip(tester);
      expect([for (final t in after.take(3)) t.id], [
        for (final t in before.take(3)) t.id,
      ]);
      expect(after[1].width, closeTo(before[0].width, 1.5));
      expect(after[0].width, lessThan(after[1].width));
      expect(after[2].width, lessThan(after[1].width));
    });

    testWidgets('the first tile again restores the strip as it was', (
      tester,
    ) async {
      await phone(tester);
      final before = strip(tester);
      await tester.tap(item(before[2].id));
      await tester.pumpAndSettle();
      final moved = strip(tester);
      await tester.tap(item(moved[0].id));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final again = strip(tester);
      expect([for (final t in again.take(3)) t.id], [
        for (final t in before.take(3)) t.id,
      ]);
      for (var i = 0; i < 3; i++) {
        expect(again[i].width, closeTo(before[i].width, 1.5), reason: '$i');
      }
    });

    testWidgets('a tile that is already large stays as it is', (tester) async {
      await phone(tester);
      final before = strip(tester);
      await tester.tap(item(before[0].id));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final after = strip(tester);
      for (var i = 0; i < 3; i++) {
        expect(after[i].id, before[i].id);
        expect(after[i].width, closeTo(before[i].width, 1.5), reason: '$i');
      }
    });

    // Owner 2026-10-21: "when I click it goes to the page and the nav starts
    // over, so I have to scroll to the current spot".
    Future<void> chosen(WidgetTester tester, String id) => pump(
      tester,
      GamesBand(bundles: bundles, selectedGameId: id, onSelect: (_) {}),
      width: 390,
    );

    testWidgets('a game chosen elsewhere comes into view, leading the strip', (tester) async {
      await phone(tester);
      final far = bundles[10].member.gameId;
      expect(strip(tester).map((t) => t.id), isNot(contains(far)));
      await chosen(tester, far);
      expect(tester.takeException(), isNull);
      expect(strip(tester).first.id, far);
    });

    // Owner 2026-10-22: "you removed the selection expansion": a game chosen
    // elsewhere opens as a tapped one does, and the strip stays put.
    // Owner 2026-10-23: the strip "is not showing the new rounded edges" off
    // the iOS app's glass (the web, a page with no sky).
    testWidgets('the selected game has a panel\'s corners, the others pills', (tester) async {
      await phone(tester);
      final tiles = strip(tester);
      ShapeBorder? border(String id) => tester
          .widget<InkWell>(find.descendant(of: item(id), matching: find.byType(InkWell)).first)
          .customBorder;
      final md = QuantlayTheme.dark.extension<QuantlayShapes>()!.md;
      final chosen = border(tiles.first.id)! as RoundedRectangleBorder;
      expect(chosen.borderRadius, BorderRadius.circular(md));
      final other = border(tiles[1].id);
      expect(other is RoundedRectangleBorder && other.borderRadius == BorderRadius.circular(md), isFalse);
    });

    testWidgets('a game chosen that is already in view opens where it stands', (tester) async {
      await phone(tester);
      final before = strip(tester);
      await chosen(tester, before[1].id);
      expect(tester.takeException(), isNull);
      final after = strip(tester);
      expect([for (final t in after.take(3)) t.id], [
        for (final t in before.take(3)) t.id,
      ]);
      expect(after[0].left, closeTo(before[0].left, 1));
      expect(after[1].width, closeTo(before[0].width, 1.5));
      expect(after[0].width, lessThan(after[1].width));
      expect(after[2].width, lessThan(after[1].width));
    });

    testWidgets('a strip that starts on a chosen game opens it', (tester) async {
      await phone(tester);
      final third = strip(tester)[2].id;
      // A new strip, as when the app opens straight onto a game.
      await pump(tester, const SizedBox.shrink(), width: 390);
      await chosen(tester, third);
      expect(tester.takeException(), isNull);
      final tiles = strip(tester);
      final open = tiles.firstWhere((t) => t.id == third);
      for (final t in tiles.where((t) => t.id != third)) {
        expect(open.width, greaterThan(t.width), reason: t.id);
      }
    });

    testWidgets('the strip still scrolls to the last game of the week', (
      tester,
    ) async {
      await phone(tester);
      final before = strip(tester);
      await tester.tap(item(before[2].id));
      await tester.pumpAndSettle();
      final last = bundles.last.member.gameId;
      for (var i = 0; i < 60 && strip(tester).every((t) => t.id != last); i++) {
        // A long swipe, several games at a time: the week is long.
        await tester.drag(
          find.byKey(const ValueKey('slate-finder-games')),
          const Offset(-1200, 0),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(strip(tester).map((t) => t.id), contains(last));
    });

    // A swipe moves about as many games wherever the large share stands: the
    // carousel steps by its first place's share, which a tile opened further
    // along makes small (owner 2026-10-15: "it scrolls really fast at
    // times").
    testWidgets('a swipe on the strip as it was moves a game or two', (
      tester,
    ) async {
      await phone(tester);
      final before = strip(tester);
      await tester.drag(
        find.byKey(const ValueKey('slate-finder-games')),
        const Offset(-300, 0),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect([before[1].id, before[2].id], contains(strip(tester).first.id));
    });

    testWidgets('and the same swipe, with the third tile opened, the same', (
      tester,
    ) async {
      await phone(tester);
      final before = strip(tester);
      await tester.tap(item(before[2].id));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const ValueKey('slate-finder-games')),
        const Offset(-300, 0),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // Unscaled it would carry the strip about five games on.
      expect([before[1].id, before[2].id], contains(strip(tester).first.id));
    });

    testWidgets('a swipe puts the strip back, large games first', (tester) async {
      await phone(tester);
      final before = strip(tester);
      await tester.tap(item(before[2].id));
      await tester.pumpAndSettle();
      // Opened where it stood: the large share is the third place's.
      final opened = strip(tester);
      expect(opened[2].width, greaterThan(opened[1].width));
      await tester.drag(
        find.byKey(const ValueKey('slate-finder-games')),
        const Offset(-300, 0),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // Rested: the strip as it was, so its whole length can be reached.
      final after = strip(tester);
      expect(after[0].width, greaterThan(after[1].width));
      expect(after[1].width, greaterThan(after[2].width));
    });
  });

  // The finder's rows use their width (owner 2026-10-15: "we are wasting a
  // lot of real estate here"): the matchup by name, then where it is played
  // or how it stands, the network at the end when the feed has one.
  testWidgets('a finder row names its teams and its ground, or its score', (
    tester,
  ) async {
    await pump(
      tester,
      GameSwitcher(
        bundles: bundles,
        selectedGameId: bundles.first.member.gameId,
        onSelect: (_) {},
      ),
      width: 390,
    );
    QCompactFinder.open.value!();
    await tester.pumpAndSettle();
    // A game to come: its teams by name and the home club's ground.
    final upcoming = bundles[1].member;
    final row = find.byKey(ValueKey('slate-finder-${upcoming.gameId}'));
    expect(row, findsOneWidget);
    expect(find.descendant(of: row, matching: find.text(upcoming.title)), findsOneWidget);
    expect(
      find.descendant(
        of: row,
        matching: find.text(Venues.of(upcoming.home)!.stadium),
      ),
      findsOneWidget,
    );
    // A game under way: its score and state in the ground's place.
    final live = bundles[3].member;
    final playing = find.byKey(ValueKey('slate-finder-${live.gameId}'));
    expect(find.descendant(of: playing, matching: find.text('10–7 · Q3')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
