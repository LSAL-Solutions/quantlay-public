import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/backend/backend_feed.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/homepage/featured_game_header.dart';
import 'package:quantlay/features/homepage/featured_weather_player.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/venue/game_hero_header.dart' show ScheduledGameIdentity;
import 'package:quantlay/features/venue/game_horizon.dart';
import 'package:quantlay/features/venue/kickoff_weather.dart';
import 'package:quantlay/features/venue/venue.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/model/team_media.dart';

import 'support/explorer_fixture.dart';

Map<String, dynamic> weatherJson(
  GameIdentity b,
  String code, {
  String? roof,
  bool? isDay = true,
  double? wind,
  String? windUnit,
}) => {
  'gameId': b.member.gameId,
  'forecastDigest': b.member.digest,
  'stadium': Venues.of(b.home)!.stadium,
  'source': 'Test-only game forecast',
  'sourceUrl': 'https://example.com/test-weather',
  'issuedAt': '2026-09-01T12:00:00Z',
  'validAt': '2026-09-06T20:25:00Z',
  'roofStatus': ?roof,
  'payload': {
    'version': '3.1',
    'id': 'test-weather',
    'updatedAt': '2026-09-01T12:00:00Z',
    'units': {'temperature': 'fahrenheit', 'wind': ?windUnit},
    'location': {'name': Venues.of(b.home)!.city},
    'current': {
      'temperature': 61,
      'tempMin': 55,
      'tempMax': 65,
      'conditionCode': code,
      'windSpeed': ?wind,
    },
    'forecast': [
      {'label': 'Sun', 'tempMin': 55, 'tempMax': 65, 'conditionCode': code},
    ],
    'time': {'localTimeOfDay': .68, 'isDay': ?isDay},
  },
};

/// The feed's weather, answered when the test says.
class DeferredWeatherSource implements LiveFeedSource {
  final replies = <Completer<Map<String, dynamic>?>>[];
  @override
  Future<Map<String, dynamic>> snapshot() => throw UnimplementedError();
  @override
  Future<Future<void> Function()> watch(VoidCallback changed, ValueChanged<bool> connected) async => () async {};
  @override
  Future<Map<String, dynamic>?> weather(String gameId) {
    final reply = Completer<Map<String, dynamic>?>();
    replies.add(reply);
    return reply.future;
  }
}

/// A snapshot naming each game's weather reading by its revision.
Map<String, dynamic> weatherIndex(Map<String, String> revisions) => BackendFeedSource.envelope(
  season: 2026, week: 1, games: const [], finals: const [], states: const [], news: const [], saved: const {},
  weeks: const [], weather: [for (final e in revisions.entries) {'game_id': e.key, 'reading_id': e.value}],
  now: DateTime.utc(2026, 9, 1),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExplorerBundle game, indoor, retractable;
  setUpAll(() async {
    final repository = testExplorerRepository();
    game = await repository.load('2026_01_DEN_KC');
    indoor = await repository.load('2026_01_ARI_LAC');
    retractable = await repository.load('2026_01_BAL_IND');
    for (final font in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('Newsreader', 'assets/fonts/Newsreader.ttf'),
    ]) {
      await (FontLoader(font.$1)..addFont(rootBundle.load(font.$2))).load();
    }
  });

  test(
    'conditions, daylight, wind and roof select the eight scene families',
    () {
      for (final (code, expected) in [
        ('clear', HorizonScene.clear),
        ('partly-cloudy', HorizonScene.overcast),
        ('overcast', HorizonScene.overcast),
        ('rain', HorizonScene.rain),
        ('thunderstorm', HorizonScene.rain),
        ('snow', HorizonScene.snow),
        ('fog', HorizonScene.fog),
        ('windy', HorizonScene.wind),
      ]) {
        expect(
          GameHorizon.forGame(
            game,
            reading: KickoffWeather(weatherJson(game, code)),
          ).scene,
          expected,
        );
      }
      expect(
        GameHorizon.forGame(
          game,
          reading: KickoffWeather(weatherJson(game, 'clear', isDay: false)),
        ).scene,
        HorizonScene.night,
      );
      expect(
        GameHorizon.forGame(
          game,
          reading: KickoffWeather(
            weatherJson(game, 'rain', isDay: false, wind: 40, windUnit: 'mph'),
          ),
        ).scene,
        HorizonScene.rain,
      );
      for (final (wind, unit) in [
        (20.0, 'mph'),
        (32.2, 'km/h'),
        (9.0, 'm/s'),
      ]) {
        expect(
          GameHorizon.forGame(
            game,
            reading: KickoffWeather(
              weatherJson(game, 'clear', wind: wind, windUnit: unit),
            ),
          ).scene,
          HorizonScene.wind,
        );
      }
      expect(
        GameHorizon.forGame(
          game,
          reading: KickoffWeather(weatherJson(game, 'clear', wind: 80)),
        ).scene,
        HorizonScene.clear,
        reason: 'No guessed wind units',
      );
      expect(GameHorizon.forGame(indoor).scene, HorizonScene.dome);
      expect(
        GameHorizon.forGame(
          retractable,
          reading: KickoffWeather(weatherJson(retractable, 'rain')),
        ).scene,
        HorizonScene.neutral,
      );
      expect(
        GameHorizon.forGame(
          retractable,
          reading: KickoffWeather(
            weatherJson(retractable, 'rain', roof: 'closed'),
          ),
        ).scene,
        HorizonScene.dome,
      );
      expect(
        GameHorizon.forGame(
          retractable,
          reading: KickoffWeather(
            weatherJson(retractable, 'rain', roof: 'open'),
          ),
        ).scene,
        HorizonScene.rain,
      );
    },
  );

  test(
    'missing, unbound and incomplete context cannot invent game conditions',
    () {
      final neutral = GameHorizon.forGame(game);
      expect(neutral.scene, HorizonScene.neutral);
      expect(neutral.conditions, 'Weather unavailable');
      expect(neutral.kickoffLabel, isNull);
      for (final (key, value) in [
        ('gameId', '2026_01_BAL_IND'),
        ('forecastDigest', 'a' * 64),
        ('stadium', 'Another stadium'),
      ]) {
        final raw = weatherJson(game, 'snow')..[key] = value;
        expect(
          GameHorizon.forGame(game, reading: KickoffWeather(raw)).scene,
          HorizonScene.neutral,
        );
      }
      final noClock = GameHorizon.forGame(
        game,
        reading: KickoffWeather(weatherJson(game, 'clear', isDay: null)),
      );
      expect(noClock.night, isFalse);
      expect(noClock.reading!.payload['time']['isDay'], isNull);
      expect(
        () => KickoffWeather(weatherJson(game, 'clear', roof: 'maybe')),
        throwsFormatException,
      );
      expect(
        GameHorizon.forGame(
          indoor,
          reading: KickoffWeather(weatherJson(indoor, 'snow')),
        ).conditions,
        'Roof closed · nothing to change',
        reason: 'Outdoor temperature and snow are not indoor conditions',
      );
    },
  );

  testWidgets(
    'changing games cannot keep or complete the preceding game scene',
    (tester) async {
      // The week's games as the schedule names them, at the kickoff the readings are taken for.
      GameIdentity scheduled(ExplorerBundle b) => ScheduledGameIdentity(ExplorerMember.scheduled(ScheduleGame.fromJson({
        'gameId': b.member.gameId, 'season': b.season, 'week': b.week, 'kickoff': '2026-09-06T20:25:00Z',
        'home': {'code': b.homeCode, 'name': b.home}, 'away': {'code': b.awayCode, 'name': b.away},
      })));
      final outdoor = scheduled(game), roofed = scheduled(retractable);
      final source = DeferredWeatherSource();
      final feed = LiveFeedRepository(source: source)
        ..accept(weatherIndex({outdoor.member.gameId: 'r1', roofed.member.gameId: 'r1'}));
      addTearDown(feed.dispose);
      Future<void> show(GameIdentity b) => tester.pumpWidget(
        MaterialApp(
          home: QuantlayLiveScope(
            repository: feed,
            child: GameWeatherBuilder(
              assets: ExplorerTestAssets(),
              bundle: b,
              builder: (context, weather) => Text(weather.scene.name),
            ),
          ),
        ),
      );
      // The venues come from the test bundle's schedule, read off the clock; then the weather is asked for.
      Future<void> settle() async {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump();
      }
      await show(outdoor);
      await show(roofed);
      await settle();
      source.replies.first.complete(weatherJson(outdoor, 'rain'));
      await tester.pumpAndSettle();
      expect(find.text('neutral'), findsOneWidget);
      source.replies.last.complete(weatherJson(roofed, 'snow', roof: 'open'));
      await tester.pumpAndSettle();
      expect(find.text('snow'), findsOneWidget);
      // The feed has taken the first game's weather again: its new reading is asked for.
      feed.accept(weatherIndex({outdoor.member.gameId: 'r2', roofed.member.gameId: 'r1'}));
      await show(outdoor);
      await settle();
      expect(find.text('neutral'), findsOneWidget);
      source.replies.last.completeError(
        const FormatException('Unavailable reading'),
      );
      await tester.pumpAndSettle();
      expect(find.text('neutral'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'all scene treatments use readable ink in ${dark ? 'carbon' : 'warm'}',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1100, 1380);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final scenes = [
          for (final (code, isDay) in [
            ('clear', true),
            ('overcast', true),
            ('rain', true),
            ('snow', true),
            ('clear', false),
            ('windy', true),
            ('fog', true),
          ])
            GameHorizon.forGame(
              game,
              reading: KickoffWeather(weatherJson(game, code, isDay: isDay)),
            ),
          GameHorizon.forGame(
            retractable,
            reading: KickoffWeather(
              weatherJson(retractable, 'rain', roof: 'closed'),
            ),
          ),
        ];
        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: SizedBox())),
        );
        await tester.runAsync(() async {
          await TeamMedia.load();
          final context = tester.element(find.byType(Scaffold));
          await FeaturedWeatherPlayer.preload(context, game);
          if (!context.mounted) return;
          await FeaturedWeatherPlayer.preload(context, retractable);
          for (final code in ['DEN', 'KC', 'BAL', 'IND']) {
            for (final dark in [false, true]) {
              final path = TeamMedia.cached!.logo(code, dark: dark);
              if (path != null && context.mounted) {
                await precacheImage(AssetImage(path), context);
              }
            }
          }
        });
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: dark ? QuantlayTheme.dark : QuantlayTheme.light,
            home: Scaffold(
              body: RepaintBoundary(
                key: const ValueKey('scene-board'),
                child: Builder(
                  builder: (context) {
                    for (final scene in scenes) {
                      final p = HorizonPalette.of(context, scene);
                      for (final surface in [p.sky, p.ground]) {
                        final a = p.ink.computeLuminance(),
                            b = surface.computeLuminance();
                        expect(
                          (math.max(a, b) + .05) / (math.min(a, b) + .05),
                          greaterThan(4.5),
                          reason: '${scene.scene}',
                        );
                      }
                    }
                    return Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        spacing: 16,
                        children: [
                          for (var i = 0; i < scenes.length; i += 2)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 16,
                              children: [
                                for (final scene in scenes.skip(i).take(2))
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      spacing: 6,
                                      children: [
                                        Text(
                                          scene.scene.name,
                                          style: context.qlText.labelSmall,
                                        ),
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            scene.scene == HorizonScene.dome
                                                ? 8
                                                : 28,
                                          ),
                                          child: FeaturedGameHeader(
                                            bundle:
                                                scene.scene == HorizonScene.dome
                                                ? retractable
                                                : game,
                                            weather: scene,
                                            inset: 20,
                                            compact: true,
                                            compactDesktop: true,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byKey(const ValueKey('scene-board')),
          matchesGoldenFile('goldens/horizon_${dark ? 'carbon' : 'warm'}.png'),
        );
      },
    );
  }
}
