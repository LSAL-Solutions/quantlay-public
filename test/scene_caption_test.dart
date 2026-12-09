import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/homepage/featured_game_header.dart';
import 'package:quantlay/features/homepage/featured_weather_player.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/venue/game_horizon.dart';
import 'package:quantlay/features/venue/kickoff_weather.dart';
import 'package:quantlay/features/venue/scene_caption.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';
import 'game_horizon_test.dart' show weatherJson;
import 'live_feed_test.dart' show envelope, score;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExplorerBundle game, indoor, retractable;
  setUpAll(() async {
    final repository = testExplorerRepository();
    game = await repository.load('2026_01_DEN_KC');
    indoor = await repository.load('2026_01_ARI_LAC');
    retractable = await repository.load('2026_01_BAL_IND');
  });

  final kickoff = DateTime.utc(2026, 9, 6, 20, 25);
  GameHorizon reading(
    String code, {
    bool day = true,
    Map<String, Object> current = const {},
    List<(String, num, num)>? hours,
  }) {
    final json = weatherJson(game, code, isDay: day, windUnit: 'mph');
    json['kickoffAt'] = kickoff.toIso8601String();
    final payload = json['payload'] as Map;
    payload['current'] = <String, dynamic>{
      ...payload['current'] as Map,
      ...current,
    };
    if (hours != null) {
      payload['gameWindow'] = [
        for (final (i, (code, temperature, mm)) in hours.indexed)
          {
            'start': kickoff.add(Duration(hours: i)).toIso8601String(),
            'end': kickoff.add(Duration(hours: i + 1)).toIso8601String(),
            'conditionCode': code,
            'temperature': temperature,
            'precipitation': mm,
            'isDay': day,
          },
      ];
    }
    return GameHorizon.forGame(
      game,
      reading: KickoffWeather(json),
      kickoff: kickoff,
    );
  }

  test('the scene says the kickoff reading, its band and its wind', () {
    final clear = SceneCaption.of(
      reading('clear', current: {'windSpeed': 6, 'windDirection': 180}),
    );
    expect(clear.temperature, '61°');
    expect(clear.conditions, 'CLEAR · WIND 6 MPH S');
    expect(clear.place, startsWith('ARROWHEAD · '));
    expect(clear.changes, isFalse);
    final rain = SceneCaption.of(
      reading(
        'rain',
        current: {
          'windSpeed': 14,
          'windDirection': 315,
          'precipitationLevel': 'moderate',
        },
      ),
    );
    expect(rain.conditions, 'RAIN · MODERATE · WIND 14 MPH NW');
    expect(
      SceneCaption.of(reading('clear', day: false)).conditions,
      'CLEAR NIGHT',
    );
  });

  test('a closed roof says where, no weather and no indoor temperature', () {
    final dome = SceneCaption.of(GameHorizon.forGame(indoor));
    expect(dome.temperature, isNull);
    expect(dome.headline, 'Indoors');
    expect(dome.conditions, 'ROOF CLOSED · NO WEATHER');
    final none = SceneCaption.of(GameHorizon.forGame(game));
    expect(none.temperature, isNull);
    expect(none.conditions, 'WEATHER UNAVAILABLE');
  });

  test('a roof no source has called open or closed: its scene draws the '
      'weather outside and says whose it is; nothing else does', () {
    GameHorizon under({String? roof}) {
      final json = weatherJson(retractable, 'clear', roof: roof);
      json['kickoffAt'] = kickoff.toIso8601String();
      (json['payload'] as Map)['gameWindow'] = [
        for (var i = 0; i < 4; i++)
          {
            'start': kickoff.add(Duration(hours: i)).toIso8601String(),
            'end': kickoff.add(Duration(hours: i + 1)).toIso8601String(),
            'conditionCode': 'clear',
            'temperature': 61 - i,
            'precipitation': 0,
            'isDay': true,
          },
      ];
      return GameHorizon.forGame(
        retractable,
        reading: KickoffWeather(json),
        kickoff: kickoff,
      );
    }

    final unsure = under();
    // What sums the game's weather up keeps the quiet band.
    expect(unsure.scene, HorizonScene.neutral);
    expect(SceneCaption.of(unsure).temperature, isNull);
    final outside = unsure.outside!;
    expect(outside.scene, HorizonScene.clear);
    expect(outside.roofUnconfirmed, isTrue);
    expect(outside.periods, hasLength(4));
    final caption = SceneCaption.of(outside);
    expect(caption.temperature, '61°');
    expect(caption.conditions, startsWith('ROOF UNCONFIRMED · OUTSIDE · CLEAR'));
    expect(caption.quarters, hasLength(4));
    // A roof a source has called, a fixed roof or open air has no outside.
    expect(under(roof: 'open').outside, isNull);
    expect(under(roof: 'closed').outside, isNull);
    expect(GameHorizon.forGame(indoor).outside, isNull);
    expect(reading('clear').outside, isNull);
  });

  test(
    'every forecast lays out the four quarters; only one that turns names its turn',
    () {
      final turning = SceneCaption.of(
        reading(
          'clear',
          hours: [
            ('clear', 61, 0),
            ('clear', 58, 0),
            ('rain', 52, 2),
            ('rain', 49, 3),
          ],
        ),
      );
      expect(turning.conditions, 'CLEAR AT KICKOFF');
      expect(turning.change, 'RAIN FROM THE THIRD QUARTER');
      expect(turning.quarters.map((q) => q.label), ['KO', 'Q2', 'Q3', 'Q4']);
      expect(turning.quarters.map((q) => q.temperature), [
        '61°',
        '61°',
        '58°',
        '52°',
      ]);
      expect(turning.quarters.map((q) => q.wet), [false, false, false, true]);
      final steady = SceneCaption.of(
        reading(
          'clear',
          hours: [
            ('clear', 61, 0),
            ('clear', 60, 0),
            ('clear', 59, 0),
            ('clear', 58, 0),
          ],
        ),
      );
      expect(steady.changes, isFalse);
      expect(steady.change, isNull);
      // Every outdoor game shows its quarters (owner 2026-10-08: "they all
      // should"), the same sky across them.
      expect(steady.quarters.map((q) => q.label), ['KO', 'Q2', 'Q3', 'Q4']);
      expect(steady.quarters.map((q) => q.wet), [false, false, false, false]);
    },
  );

  test('in play, the scene names the turn the game is in: "Rain started" '
      '(6b)', () {
    final turning = reading(
      'clear',
      hours: [
        ('clear', 61, 0),
        ('clear', 58, 0),
        ('rain', 52, 2),
        ('rain', 49, 3),
      ],
    );
    final periods = turning.periods;
    final rain = periods.firstWhere((p) => p.scene == HorizonScene.rain);
    final now = SceneCaption.during(turning, rain, moment: 'Q3 · 12:15');
    expect(now.temperature, '52°');
    expect(now.change, 'RAIN SINCE Q3');
    expect(now.place, 'LIVE · Q3 · 12:15');
    // In the kickoff's weather there is no turn to name.
    final first = SceneCaption.during(turning, periods.first, moment: 'Q1');
    expect(first.change, isNull);
    // Rain at kickoff that stops is named too.
    final drying = reading(
      'rain',
      current: {'precipitationLevel': 'light'},
      hours: [
        ('rain', 55, 2),
        ('rain', 54, 2),
        ('clear', 53, 0),
        ('clear', 52, 0),
      ],
    );
    final dry = drying.periods.firstWhere((p) => p.scene != HorizonScene.rain);
    expect(
      SceneCaption.during(drying, dry, moment: 'Q3').change,
      'RAIN ENDED IN Q3',
    );
  });

  test('a fan names the stadium and the wind by its compass point', () {
    expect(SceneCaption.shortStadium('Arrowhead Stadium'), 'Arrowhead');
    expect(SceneCaption.shortStadium('Lambeau Field'), 'Lambeau');
    expect(SceneCaption.shortStadium('Caesars Superdome'), 'Caesars Superdome');
    expect(SceneCaption.compass(0), 'N');
    expect(SceneCaption.compass(200), 'S');
    expect(SceneCaption.compass(350), 'N');
  });

  for (final dark in [false, true]) {
    testWidgets('the card scene prints its strip for every forecast, its turn '
        'only when it turns '
        '(${dark ? 'dark' : 'light'})', (tester) async {
      Future<void> show(GameHorizon weather, ExplorerBundle bundle) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? QuantlayTheme.dark : QuantlayTheme.light,
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(800, 600),
                disableAnimations: true,
              ),
              child: Scaffold(
                body: SizedBox(
                  width: 390,
                  child: FeaturedWeatherPlayer(
                    bundle: bundle,
                    weather: weather,
                    prepareAssets: (_, _) async {},
                    builder: (context, frame, _) => CardWeatherScene(
                      bundle: bundle,
                      weather: weather,
                      frame: frame,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 1));
      }

      await show(
        reading(
          'clear',
          hours: [
            ('clear', 61, 0),
            ('clear', 58, 0),
            ('rain', 52, 2),
            ('rain', 49, 3),
          ],
        ),
        game,
      );
      expect(find.byKey(const ValueKey('card-scene-quarters')), findsOneWidget);
      expect(find.byKey(const ValueKey('card-scene-change')), findsOneWidget);
      expect(
        tester.getSize(find.byType(CardWeatherScene)).height,
        CardWeatherScene.forecastHeight,
      );
      // A steady forecast: its quarters, no turn, its place at the top.
      await show(
        reading(
          'clear',
          hours: [
            ('clear', 61, 0),
            ('clear', 60, 0),
            ('clear', 59, 0),
            ('clear', 58, 0),
          ],
        ),
        game,
      );
      expect(find.byKey(const ValueKey('card-scene-quarters')), findsOneWidget);
      expect(find.byKey(const ValueKey('card-scene-change')), findsNothing);
      expect(find.byKey(const ValueKey('card-scene-place')), findsOneWidget);
      expect(
        tester.getSize(find.byType(CardWeatherScene)).height,
        CardWeatherScene.forecastHeight,
      );
      // No forecast over the game: one scene.
      await show(reading('clear', current: {'windSpeed': 6}), game);
      expect(find.byKey(const ValueKey('card-scene-quarters')), findsNothing);
      expect(find.text('61°'), findsOneWidget);
      expect(
        tester.getSize(find.byType(CardWeatherScene)).height,
        CardWeatherScene.height,
      );
      await show(GameHorizon.forGame(indoor), indoor);
      expect(
        find.byKey(const ValueKey('card-scene-temperature')),
        findsNothing,
      );
      expect(find.text('ROOF CLOSED · NO WEATHER'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a phone game page\'s scene bleeds: the page\'s row at its '
      'head, the quarters along a timeline, no strip', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            disableAnimations: true,
          ),
          child: Scaffold(
            body: SizedBox(
              width: 390,
              child: Builder(
                builder: (context) {
                  final weather = reading(
                    'clear',
                    hours: [
                      ('clear', 61, 0),
                      ('clear', 60, 0),
                      ('clear', 59, 0),
                      ('clear', 58, 0),
                    ],
                  );
                  return FeaturedWeatherPlayer(
                    bundle: game,
                    weather: weather,
                    prepareAssets: (_, _) async {},
                    builder: (context, frame, _) => CardWeatherScene(
                      bundle: game,
                      weather: weather,
                      frame: frame,
                      bleed: true,
                      head: (context, start, end) => Text(
                        'Week 6',
                        key: const ValueKey('scene-head'),
                        style: TextStyle(color: start),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(
      tester.getSize(find.byType(CardWeatherScene)).height,
      QuantlayHeroHeaderTheme.bleedHeight,
    );
    expect(find.byKey(const ValueKey('scene-head')), findsOneWidget);
    // The head sits at the top, the temperature under it.
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('scene-head'))).dy,
      lessThan(
        tester
            .getTopLeft(find.byKey(const ValueKey('card-scene-temperature')))
            .dy,
      ),
    );
    expect(find.byKey(const ValueKey('card-scene-timeline')), findsOneWidget);
    expect(find.byKey(const ValueKey('card-scene-quarters')), findsNothing);
    for (final label in ['KO', 'Q2', 'Q3', 'Q4']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('card-scene-place')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('in play, the card scene is the game\'s present and fades as '
      'the game reaches new weather', (tester) async {
    final turning = reading(
      'clear',
      hours: [
        ('clear', 61, 0),
        ('clear', 58, 0),
        ('rain', 52, 2),
        ('rain', 49, 3),
      ],
    );
    var now = kickoff.add(const Duration(minutes: 30));
    var status = 'Q1 · 3:20';
    final feed = LiveFeedRepository(clock: () => now);
    addTearDown(feed.dispose);
    void tick() {
      final at = now.toIso8601String();
      feed.accept(
        envelope(
          at: at,
          scores: [
            {...score(), 'status': status, 'updatedAt': at},
          ],
        ),
      );
    }

    tick();
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: QuantlayLiveScope(
          repository: feed,
          child: MediaQuery(
            data: const MediaQueryData(size: Size(800, 600)),
            child: Scaffold(
              body: SizedBox(
                width: 390,
                child: FeaturedWeatherPlayer(
                  bundle: game,
                  weather: turning,
                  prepareAssets: (_, _) async {},
                  builder: (context, frame, _) => CardWeatherScene(
                    bundle: game,
                    weather: turning,
                    frame: frame,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 3));
    // Clear in the first hour: one sky, the game's own clock, no strip.
    expect(find.text('61°'), findsOneWidget);
    expect(find.textContaining('CLEAR'), findsOneWidget);
    expect(find.text('LIVE · Q1 · 3:20'), findsOneWidget);
    expect(find.byKey(const ValueKey('card-scene-quarters')), findsNothing);
    expect(
      tester.getSize(find.byType(CardWeatherScene)).height,
      CardWeatherScene.height,
    );

    // A later reading inside the same weather is silent.
    now = kickoff.add(const Duration(minutes: 80));
    status = 'Q2 · 9:40';
    tick();
    await tester.pump();
    expect(find.text('58°'), findsOneWidget);
    expect(find.byKey(const ValueKey('sky-crossfade-from')), findsNothing);

    // Reaching new weather fades the old sky into the new.
    now = kickoff.add(const Duration(minutes: 135));
    status = 'Q3 · 12:15';
    tick();
    await tester.pump();
    expect(find.text('52°'), findsOneWidget);
    expect(find.textContaining('RAIN ·'), findsOneWidget);
    // The board's note, "Rain started": the badge names the turn.
    expect(find.text('RAIN SINCE Q3'), findsOneWidget);
    expect(find.text('LIVE · Q3 · 12:15'), findsOneWidget);
    expect(find.byKey(const ValueKey('sky-crossfade-from')), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.byKey(const ValueKey('sky-crossfade-from')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
