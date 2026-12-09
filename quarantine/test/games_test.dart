import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/data.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/game_card.dart';
import 'package:quantlay/widgets/games.dart';
import 'package:quantlay/widgets/matchup_rail.dart';
import 'package:quantlay/widgets/matchup_row.dart';

Future<List<Game>> pumpGames(
  WidgetTester tester, {
  required double width,
  required bool compact,
}) async {
  final opened = <Game>[];
  tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(
    tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
  );
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 600);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: QuantlayTheme.dark,
      home: Scaffold(
        body: SingleChildScrollView(
          child: GamesSection(compact: compact, onOpen: opened.add),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return opened;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final font in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(font.$1)..addFont(rootBundle.load(font.$2))).load();
    }
  });

  test('uniform cards about 320 wide, with more of them as width grows', () {
    var previous = 0;
    for (final width in [292.0, 342.0, 500.0, 720.0, 1000.0, 1392.0, 1872.0]) {
      final extent = GamesSection.itemExtentFor(width);
      final card = extent - GamesSection.cardGap;
      final onScreen = (width / extent).floor();
      expect(
        onScreen,
        greaterThanOrEqualTo(previous),
        reason: 'the count never shrinks as width grows at $width',
      );
      previous = onScreen;
      if (width >= 700) {
        // The desktop regime: cards stay near the 320 specification.
        expect(card, greaterThan(290), reason: 'card width at $width');
        expect(card, lessThan(360), reason: 'card width at $width');
      } else {
        // Narrow: the card takes the width it has, less the glimpse.
        expect(card, greaterThan(180), reason: 'card width at $width');
      }
      // A glimpse of the next card, never a second full one.
      final remainder = width - extent * onScreen;
      expect(remainder, greaterThan(0), reason: 'a glimpse remains at $width');
      expect(remainder, lessThan(extent), reason: 'only a glimpse at $width');
    }
    expect(
      (1872 / GamesSection.itemExtentFor(1872)).floor(),
      greaterThan((720 / GamesSection.itemExtentFor(720)).floor()),
    );
  });

  testWidgets('the carousel holds every game and is not gated by a toggle', (
    tester,
  ) async {
    await pumpGames(tester, width: 1440, compact: false);
    expect(find.byKey(const ValueKey('games-carousel')), findsOneWidget);
    expect(find.text('SEE ALL 16'), findsOneWidget);
    // Lazily built, so only the visible items exist; the count is the item
    // count, not a windowed subset.
    final carousel = tester.widget<CarouselView>(find.byType(CarouselView));
    final profile = MatchupRailProfile.savedGames(1440);
    // Every game, plus the blank trailing allotments that let the last games
    // scroll into the readable slots; those draw nothing and are not games.
    expect(
      carousel.itemCount,
      games.length + profile.trailingSpacersFor(games.length),
    );
    expect(profile.trailingSpacersFor(games.length), greaterThan(0));
    expect(carousel.itemSnapping, isTrue);
    expect(
      carousel.flexWeights,
      profile.weights,
      reason: 'fitted readable cards, then edge tokens',
    );
    // Every slot is one real game: no filler, no repeated copy.
    final ids = tester
        .widgetList<MatchupRailItem>(find.byType(MatchupRailItem))
        .map((item) => item.gameKey)
        .toList();
    expect(ids.toSet().length, ids.length);
  });

  testWidgets('the arrows page the carousel and the readout follows', (
    tester,
  ) async {
    await pumpGames(tester, width: 1440, compact: false);
    expect(find.text('01 / 16'), findsOneWidget);
    await tester.tap(find.byTooltip('Next games'));
    await tester.pumpAndSettle();
    expect(find.text('01 / 16'), findsNothing);
    final forward = find.textContaining(' / 16');
    expect(forward, findsOneWidget);
    await tester.tap(find.byTooltip('Previous games'));
    await tester.pumpAndSettle();
    expect(find.text('01 / 16'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('browsing never changes the explicit game selection', (
    tester,
  ) async {
    final opened = await pumpGames(tester, width: 1440, compact: false);
    await tester.tap(find.byKey(ValueKey('game-${games.first.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next games'));
    await tester.pumpAndSettle();
    expect(opened, [games.first]);
    final selected = tester
        .widgetList<MatchupRailItem>(find.byType(MatchupRailItem))
        .where((item) => item.selected);
    expect(selected.every((item) => item.gameKey == games.first.id), true);
    await tester.tap(find.byTooltip('Previous games'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<MatchupRailItem>(find.byType(MatchupRailItem))
          .where((item) => item.selected)
          .single
          .gameKey,
      games.first.id,
    );
  });

  testWidgets('a card opens its game, and a peek carries the same name', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final opened = await pumpGames(tester, width: 1440, compact: false);
    await tester.tap(find.byKey(ValueKey('game-${games.first.id}')));
    await tester.pumpAndSettle();
    expect(opened, [games.first]);
    // Every built card carries its matchup for assistive technology.
    final name = 'Explore ${games.first.away} at ${games.first.home}';
    expect(find.bySemanticsLabel(name), findsOneWidget);
    handle.dispose();
  });

  testWidgets(
    'compact games show one readable matchup and a preview, then expand in the page',
    (tester) async {
      final opened = await pumpGames(tester, width: 390, compact: true);
      expect(find.byType(CarouselView), findsOneWidget);
      // One readable card and one edge token, fitted to the rail.
      final weights = tester
          .widget<CarouselView>(find.byType(CarouselView))
          .flexWeights!;
      expect(weights.length, 2, reason: '$weights');
      expect(weights.first, greaterThan(weights.last * 3), reason: '$weights');
      expect(find.byType(MatchupRow), findsNothing);
      await tester.ensureVisible(find.text('View all ${games.length} games'));
      await tester.tap(find.text('View all ${games.length} games'));
      await tester.pumpAndSettle();
      expect(find.byType(MatchupRow), findsNWidgets(games.length));
      final last = find.byKey(ValueKey('game-${games.last.id}'));
      await tester.ensureVisible(last);
      await tester.tap(last);
      await tester.pumpAndSettle();
      expect(opened, [games.last]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('the large arrangement keeps the full grid behind SEE ALL 16', (
    tester,
  ) async {
    await pumpGames(tester, width: 1440, compact: false);
    await tester.tap(find.text('SEE ALL 16'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('games-carousel')), findsNothing);
    expect(find.byType(GameCard), findsNWidgets(games.length));
    await tester.ensureVisible(find.text('SHOW LESS'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SHOW LESS'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('games-carousel')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
