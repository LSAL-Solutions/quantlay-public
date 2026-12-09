import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/homepage/featured_game_header.dart';
import 'package:quantlay/features/homepage/featured_weather_player.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/live/live_field.dart';
import 'package:quantlay/features/venue/game_horizon.dart';
import 'package:quantlay/features/venue/kickoff_weather.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';
import 'game_horizon_test.dart' show weatherJson;
import 'live_feed_test.dart' show envelope, score;

/// A game in play's scene (owner 2026-10-17, the live scene's specs:
/// "denote home team and whatever else info is useful"): the field under
/// the game's sky, each end zone its own team's, the ball where it lies.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the ball, the line to gain and the drive, each side going its way', () {
    // The away side attacks the home end zone, on the right.
    const away = LiveSpot(away: 'DEN', home: 'KC', offense: 'DEN', yardline100: 5, toGo: 5, driveYards: 66);
    expect(away.ball, 95);
    expect(away.gain, isNull, reason: 'the goal line is the line to gain');
    expect(away.start, 29);
    // The home side attacks the away end zone, on the left.
    const home = LiveSpot(away: 'DEN', home: 'KC', offense: 'KC', yardline100: 34, toGo: 7, driveYards: 41);
    expect(home.ball, 34);
    expect(home.gain, 27);
    expect(home.start, 75);
    // No spot, no ball.
    expect(const LiveSpot(away: 'DEN', home: 'KC').ball, isNull);
  });

  late ExplorerBundle game;
  setUpAll(() async {
    game = await testExplorerRepository().load('2026_01_DEN_KC');
  });

  testWidgets('in play, a phone game page\'s scene holds the field: the clock, '
      'the weather now, and the down and distance over the ball', (tester) async {
    final kickoff = DateTime.utc(2026, 9, 6, 20, 25);
    final json = weatherJson(game, 'clear', windUnit: 'mph', wind: 10);
    json['kickoffAt'] = kickoff.toIso8601String();
    (json['payload'] as Map)['gameWindow'] = [
      for (var i = 0; i < 4; i++)
        {
          'start': kickoff.add(Duration(hours: i)).toIso8601String(),
          'end': kickoff.add(Duration(hours: i + 1)).toIso8601String(),
          'conditionCode': 'clear',
          'temperature': 57 - i,
          'precipitation': 0,
          'isDay': true,
        },
    ];
    final weather = GameHorizon.forGame(game, reading: KickoffWeather(json), kickoff: kickoff);
    final now = kickoff.add(const Duration(minutes: 170));
    final feed = LiveFeedRepository(clock: () => now);
    addTearDown(feed.dispose);
    final at = now.toIso8601String();
    feed.accept({
      ...envelope(at: at, scores: [{...score(), 'status': 'Q4 · 7:18', 'updatedAt': at}]),
      'live': {
        '2026_01_DEN_KC': {
          'stateRevision': 3,
          'phase': 'live',
          'period': 4,
          'clockSeconds': 438,
          'possession': 'away',
          'down': 3,
          'toGo': 5,
          'yardline100': 5,
          'updatedAt': at,
        },
      },
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: QuantlayLiveScope(
          repository: feed,
          child: MediaQuery(
            data: const MediaQueryData(size: Size(390, 844), disableAnimations: true),
            child: Scaffold(
              body: SizedBox(
                width: 390,
                child: FeaturedWeatherPlayer(
                  bundle: game,
                  weather: weather,
                  prepareAssets: (_, _) async {},
                  builder: (context, frame, _) => CardWeatherScene(
                    bundle: game,
                    weather: weather,
                    frame: frame,
                    bleed: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 3));
    expect(tester.getSize(find.byType(CardWeatherScene)).height, QuantlayHeroHeaderTheme.liveHeight);
    expect(find.byKey(const ValueKey('live-field')), findsOneWidget);
    expect(find.text('LIVE · Q4 · 7:18'), findsOneWidget);
    // The board in the middle says where the game stands.
    expect(find.text('3RD & GOAL'), findsOneWidget);
    expect(find.textContaining('KC 5 · '), findsOneWidget);
    // Not the scene before kickoff: no big temperature, no quarters.
    expect(find.byKey(const ValueKey('card-scene-temperature')), findsNothing);
    expect(find.byKey(const ValueKey('card-scene-timeline')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('the stadium (owner 2026-10-21: "something like this, the camera moves as they move down field")', () {
    test('under the lights the stadium takes its night colours whatever the theme', () {
      expect(QuantlayLiveFieldTokens.night.bloom.a, greaterThan(0));
      expect(QuantlayLiveFieldTokens.light.bloom.a, 0);
      expect(QuantlayLiveFieldTokens.night.shade.a, 0, reason: 'no shadow across the turf at night');
    });

    const leaders = [
      [LiveBoardPage(eyebrow: 'DEN · PASSING', title: 'B. NIX', line: '18/27 · 211 YDS · 1 TD')],
      [LiveBoardPage(eyebrow: 'LIVE · Q3 · 4:12', title: '2ND & 6', live: true)],
      <LiveBoardPage>[],
    ];
    Future<void> show(WidgetTester tester, LiveSpot spot, {bool still = false}) => tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: MediaQuery(
          data: MediaQueryData(size: const Size(390, 272), disableAnimations: still),
          child: Scaffold(
            body: SizedBox(
              width: 390,
              height: 272,
              child: LiveField(spot: spot, boards: leaders, down: 2, night: true, surface: LiveSurface.wet),
            ),
          ),
        ),
      ),
    );

    testWidgets('the boards stand in their own places: an empty one keeps its place, the others say their piece', (tester) async {
      await show(tester, const LiveSpot(away: 'DEN', home: 'KC', offense: 'DEN', yardline100: 38, toGo: 6), still: true);
      expect(find.text('B. NIX'), findsOneWidget);
      expect(find.text('2ND & 6'), findsOneWidget);
      expect(find.byKey(const ValueKey('live-board-2')), findsNothing);
      final left = tester.getRect(find.byKey(const ValueKey('live-board-0')));
      final middle = tester.getRect(find.byKey(const ValueKey('live-board-1')));
      expect(middle.center.dx, closeTo(195, 1), reason: 'the game in the middle, whatever stands either side');
      expect(middle.width, closeTo(left.width, .5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a new spot glides the camera down the field; under reduced motion it cuts', (tester) async {
      const first = LiveSpot(away: 'DEN', home: 'KC', offense: 'DEN', yardline100: 60, toGo: 10);
      const then = LiveSpot(away: 'DEN', home: 'KC', offense: 'DEN', yardline100: 20, toGo: 4, driveYards: 40);
      await show(tester, first, still: true);
      await show(tester, then, still: true);
      expect(tester.binding.transientCallbackCount, 0, reason: 'nothing left to move');
      await show(tester, first);
      await tester.pump(const Duration(seconds: 2));
      await show(tester, then);
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.binding.transientCallbackCount, greaterThan(0), reason: 'the camera on its way');
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('at the half there is no ball to spot: the field waits, empty', (tester) async {
      await show(tester, const LiveSpot(away: 'DEN', home: 'KC'), still: true);
      expect(find.byKey(const ValueKey('live-field')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
