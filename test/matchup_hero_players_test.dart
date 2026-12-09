import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/homepage/players_in_view.dart';
import 'package:quantlay/model/team_media.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/matchup_scene.dart';

Future<void> pumpHero(
  WidgetTester tester, {
  required double width,
  double scale = 1,
  PlayersInView? players,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width + 48, 400);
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
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            height: 216,
            child: MatchupFrame(
              gameKey: '2026_01_DEN_KC',
              prominence: MatchupProminence.featured,
              mediaHeight: 216,
              child: MatchupScene(
                away: QuantlayTeams.of('Denver'),
                home: QuantlayTeams.of('Kansas City'),
                details: true,
                season: 2026,
                players: players ?? PlayersInView.fixture('DEN', 'KC'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder tiles() => find.byWidgetPredicate(
  (w) =>
      w.key is ValueKey<String> &&
      (w.key as ValueKey<String>).value.startsWith('hero-player-'),
);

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

  testWidgets('a wide hero seats three players a side beside each identity', (
    tester,
  ) async {
    await pumpHero(tester, width: 1000);
    expect(tiles(), findsNWidgets(6));
    expect(find.text('Record —'), findsNothing);
    expect(find.text('AWAY'), findsOneWidget);
    expect(find.text('HOME'), findsOneWidget);
    expect(find.text('Receiver'), findsOneWidget, reason: 'surname only');
    expect(find.text('Wideout'), findsOneWidget);
    // The lock is never decorative: no coverage data, no lock.
    expect(find.byIcon(Icons.lock_outline), findsNothing);
    expect(find.byIcon(Icons.lock), findsNothing);
    // Involvement and line icons carry their meaning.
    expect(find.byIcon(Icons.track_changes), findsNWidgets(4));
    expect(find.byIcon(Icons.straighten), findsNWidgets(2));
    // Sample values say so to assistive technology.
    expect(find.bySemanticsLabel(RegExp('sample value')), findsWidgets);
    // The featured tile stands at the outer edge of its half.
    final away = tester.getRect(
      find.byKey(const ValueKey('hero-player-sample-DEN-0')),
    );
    final awayNext = tester.getRect(
      find.byKey(const ValueKey('hero-player-sample-DEN-1')),
    );
    expect(away.left, lessThan(awayNext.left));
    final home = tester.getRect(
      find.byKey(const ValueKey('hero-player-sample-KC-0')),
    );
    final homeNext = tester.getRect(
      find.byKey(const ValueKey('hero-player-sample-KC-1')),
    );
    expect(home.left, greaterThan(homeNext.left));
    // The mark sits beside the name, not stranded at the seam.
    final logo = tester.getRect(find.byType(Image).first);
    final code = tester.getRect(find.text('DEN'));
    expect((logo.center.dy - code.center.dy).abs(), lessThan(24));
    expect(logo.right, lessThan(code.left));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a narrow hero keeps identity and leaves the strip whole', (
    tester,
  ) async {
    await pumpHero(tester, width: 342);
    expect(tiles().evaluate().length, lessThanOrEqualTo(2));
    expect(find.text('DEN'), findsOneWidget);
    expect(find.text('KC'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('large text never spills a portrait or a figure', (tester) async {
    await pumpHero(tester, width: 1000, scale: 2);
    expect(find.text('DEN'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('without players the hero is identity alone, no record line', (
    tester,
  ) async {
    await pumpHero(
      tester,
      width: 1000,
      players: const PlayersInView(away: [], home: [], basis: ''),
    );
    expect(tiles(), findsNothing);
    expect(find.text('Record —'), findsNothing);
    expect(find.text('Denver Broncos'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
