import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/homepage/featured_game_header.dart';
import 'package:quantlay/features/homepage/featured_weather_player.dart';
import 'package:quantlay/features/homepage/featured_weather_stages.dart';
import 'package:quantlay/features/venue/game_horizon.dart';
import 'package:quantlay/features/venue/kickoff_weather.dart';
import 'package:quantlay/features/venue/weather_scene_size.dart';
import 'package:quantlay/features/venue/weather_timeline.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/scene_motion.dart';

import 'game_horizon_test.dart' show weatherJson;
import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExplorerBundle game;
  late GameHorizon weather;
  setUpAll(() async {
    game = await leadBundle();
    final json = weatherJson(game, 'clear', wind: 25, windUnit: 'mph');
    var at = DateTime.utc(2026, 9, 6, 20, 25);
    json['kickoffAt'] = at.toIso8601String();
    (json['payload'] as Map)['gameWindow'] = [
      for (final condition in ['clear', 'rain', 'rain', 'overcast'])
        {
          'start': at.toIso8601String(),
          'end': (at = at.add(const Duration(hours: 1))).toIso8601String(),
          'conditionCode': condition,
          'isDay': true,
          'temperature': 61,
          'windGust': 25,
        },
    ];
    weather = GameHorizon.forGame(game, reading: KickoffWeather(json));
  });

  test('scroll extent and content floors follow the three scene contexts', () {
    expect(WeatherSceneLayout.scrolled(-30).height, 250);
    expect(WeatherSceneLayout.scrolled(100).height, 145);
    expect(WeatherSceneLayout.scrolled(200).height, 40);
    expect(WeatherSceneLayout.scrolled(2000).height, 40);
    expect(const WeatherSceneLayout(250).seamLimit, 16);
    expect(const WeatherSceneLayout(72).chips, isTrue);
    expect(const WeatherSceneLayout(71).chips, isFalse);
    expect(const WeatherSceneLayout(63).seamLimit, 0);
    expect(const WeatherSceneLayout(56).fullConditions, isTrue);
    expect(const WeatherSceneLayout(55).fullConditions, isFalse);
    expect(const WeatherSceneLayout(48).marksOpacity, 0);
    expect(const WeatherSceneLayout(40).stripMix, 1);
    expect(const WeatherSceneLayout(32).weather, isFalse);
    const card = WeatherSceneLayout(92, size: WeatherSceneSize.card);
    expect(card.chips, isFalse);
    expect(card.replay, isFalse);
    expect(card.seamLimit, 4);
    expect(card.crest, 24);
    expect(const WeatherSceneLayout(92).crest, 24);
    expect(WeatherSceneLayout.scrolled(150).crest, 28);
    expect(WeatherSceneLayout.scrolled(200).crest, 28);
    expect(const WeatherSceneLayout(56).markOnly, isFalse);
    expect(const WeatherSceneLayout(55).markOnly, isTrue);
  });

  for (final (width, scale, theme) in [
    (1200.0, 1.0, QuantlayTheme.light),
    (390.0, 1.0, QuantlayTheme.dark),
    (700.0, 2.0, QuantlayTheme.light),
  ]) {
    testWidgets('scene drops content without clipping at $width / $scale', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final bandKey = GlobalKey();
      for (final height in [
        250.0,
        200.0,
        144.0,
        92.0,
        80.0,
        72.0,
        71.0,
        64.0,
        56.0,
        55.0,
        48.0,
        40.0,
        32.0,
      ]) {
        final layout = WeatherSceneLayout(height);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale),
                disableAnimations: true,
              ),
              child: child!,
            ),
            home: Scaffold(
              body: Align(
                alignment: Alignment.topCenter,
                child: GameReaderScene(
                  bundle: game,
                  weather: weather,
                  layout: layout,
                  playback: FeaturedWeatherFrame(
                    weather: weather,
                    timeline: WeatherTimeline(weather),
                    progress: 1,
                    bandKey: bandKey,
                    replay: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.getSize(find.byKey(bandKey)).height, height * scale);
        final codes = layout.markOnly ? findsNothing : findsOneWidget;
        expect(find.byKey(const ValueKey('game-scene-team-DEN')), codes);
        expect(find.byKey(const ValueKey('game-scene-team-KC')), codes);
        for (final code in ['DEN', 'KC']) {
          final crest = find.byKey(ValueKey('game-scene-crest-$code'));
          expect(crest, findsOneWidget);
          expect(tester.getSize(crest).width, layout.crest);
        }
        expect(
          find.byKey(const ValueKey('game-scene-kickoff')),
          findsOneWidget,
        );
        expect(
          find.byType(WeatherStageControls),
          layout.chips ? findsOneWidget : findsNothing,
        );
        if (layout.chips) {
          expect(
            tester.getSize(find.byKey(const ValueKey('weather-stage-chip-0'))),
            const Size(44, 44),
          );
        }
        if (height <= 48) {
          expect(
            tester.widget<SceneMotion>(find.byType(SceneMotion)).enabled,
            isFalse,
          );
          expect(find.byKey(const ValueKey('game-scene-replay')), findsNothing);
        }
        expect(
          find.byKey(const ValueKey('game-scene-conditions')),
          layout.weather ? findsOneWidget : findsNothing,
        );
        expect(tester.takeException(), isNull, reason: 'height $height');
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('restoring a full scene retains the held stage and player', (
    tester,
  ) async {
    final height = ValueNotifier(250.0);
    addTearDown(height.dispose);
    FeaturedWeatherFrame? current;
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Scaffold(
          body: FeaturedWeatherPlayer(
            bundle: game,
            weather: weather,
            prepareAssets: (_, _) => Future.value(),
            builder: (context, frame, _) {
              current = frame;
              return ValueListenableBuilder(
                valueListenable: height,
                builder: (context, value, _) => Align(
                  alignment: Alignment.topCenter,
                  child: GameReaderScene(
                    bundle: game,
                    weather: weather,
                    playback: frame,
                    layout: WeatherSceneLayout(value, keepStageControls: true),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final player = tester.state(find.byType(FeaturedWeatherPlayer));
    await tester.tap(find.byKey(const ValueKey('weather-stage-chip-0')));
    await tester.pumpAndSettle();
    expect(current!.heldStage, 0);
    height.value = 40;
    await tester.pumpAndSettle();
    expect(find.byType(WeatherStageControls), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const ValueKey('weather-stage-chip-0'))),
      const Size(44, 44),
    );
    expect(current!.heldStage, 0);
    height.value = 250;
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(FeaturedWeatherPlayer)), same(player));
    expect(current!.heldStage, 0);
    expect(current!.progress, 1);
    expect(
      find.byKey(const ValueKey('game-scene-replay')),
      findsNothing,
      reason: 'Reduced motion retains the static stage controls without replay',
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
