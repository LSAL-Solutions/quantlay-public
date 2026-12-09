import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/reading/player_lines.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';

// A player's page on a phone (owner 2026-10-02, a reader's feedback: they
// scrolled down and forgot whose page it was): his own header on his team's
// field closes into a band that still names him as the page scrolls (owner
// 2026-10-17: "like what happened on the game page"), his lines' chips pinned
// beneath it; the header never repeats the chosen line.
void main() {
  late GameReading reading;
  late ReadingPlayer player;
  late List<ReadingProp> lines;

  setUpAll(() async {
    // The site's own faces, so widths are the phone's, not the test font's.
    await (FontLoader('Archivo')..addFont(rootBundle.load('assets/fonts/Archivo.ttf'))).load();
    await (FontLoader('Newsreader')..addFont(rootBundle.load('assets/fonts/Newsreader.ttf'))).load();
    reading = GameReading.decode(
      jsonDecode(File('test/fixtures/live/reading_2026_04_ATL_NO.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    player = reading.props
        .map((p) => p.player)
        .firstWhere((pl) => playerLinesOf(reading, pl).length > 1);
    lines = playerLinesOf(reading, player);
  });

  Future<void> pump(WidgetTester tester, ReadingProp prop) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final explorer = ExplorerController(repository: testExplorerRepository());
    addTearDown(explorer.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        home: Scaffold(
          body: PlayerLinesPage(
            reading: reading,
            player: player,
            prop: prop,
            explorer: explorer,
            onSelect: (_) {},
            onBack: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder chip(ReadingProp line) => find.byKey(ValueKey('player-line-${line.id}'));

  Finder hero() => find.byKey(const ValueKey('player-hero'));
  double bandOpacity(WidgetTester tester) => tester
      .widget<Opacity>(
        find.ancestor(of: find.byKey(const ValueKey('player-hero-band')), matching: find.byType(Opacity)).first,
      )
      .opacity;

  testWidgets('the chosen line shows once: its chip, not the header too', (tester) async {
    await pump(tester, lines.first);
    expect(find.text(lineLabel(lines.first)), findsOneWidget);
    expect(find.descendant(of: hero(), matching: find.text(lineLabel(lines.first))), findsNothing);
    expect(find.byKey(const ValueKey('player-hero-name')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const ValueKey('player-hero-name'))).data, player.name);
    // The game he plays tonight, under his name.
    expect(find.descendant(of: hero(), matching: find.textContaining('${reading.away} at ${reading.home}')), findsOneWidget);
  });

  testWidgets('scrolled down, his header closes into a band that names him, the chips pinned under it', (tester) async {
    await pump(tester, lines.first);
    final whole = tester.getSize(hero()).height;
    expect(bandOpacity(tester), 0);
    final chipTop = tester.getRect(chip(lines.first)).top;

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1500));
    await tester.pumpAndSettle();
    final pinned = tester.getRect(chip(lines.first));
    expect(pinned.top, lessThan(chipTop), reason: 'the chips moved up under the bar');
    expect(pinned.top, greaterThanOrEqualTo(0), reason: 'and stayed on the page');
    expect(tester.hitTestOnBinding(pinned.center).path.any((e) => e.target is RenderObject), isTrue);
    // Closed into the game's band height, his name in it.
    expect(tester.getSize(hero()).height, QuantlayHeroHeaderTheme.bandHeight);
    expect(tester.getSize(hero()).height, lessThan(whole));
    expect(bandOpacity(tester), 1);
    expect(
      find.descendant(of: find.byKey(const ValueKey('player-hero-band')), matching: find.text(player.name)),
      findsOneWidget,
    );
    expect(pinned.top, greaterThanOrEqualTo(QuantlayHeroHeaderTheme.bandHeight));
    // The pinned rows keep the page's own surface (no scrolled-under tint beside the scene's band), with no rule
    // under them (owner 2026-10-17, the polish pass).
    final scheme = Theme.of(tester.element(chip(lines.first))).colorScheme;
    final chips = tester.widget<ColoredBox>(find.byKey(const ValueKey('player-page-chips')));
    expect(chips.color, scheme.surface);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, 3000));
    await tester.pumpAndSettle();
    expect(tester.getSize(hero()).height, whole);
    expect(bandOpacity(tester), 0);
    expect(tester.getRect(chip(lines.first)).top, chipTop);
  });

  testWidgets('a chip still chooses its line while pinned', (tester) async {
    String? chosen;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final explorer = ExplorerController(repository: testExplorerRepository());
    addTearDown(explorer.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        home: Scaffold(
          body: PlayerLinesPage(
            reading: reading,
            player: player,
            prop: lines.first,
            explorer: explorer,
            onSelect: (id) => chosen = id,
            onBack: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1500));
    await tester.pumpAndSettle();
    await tester.tap(chip(lines[1]));
    expect(chosen, lines[1].id);
  });
}
