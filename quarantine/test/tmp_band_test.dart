import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/homepage/featured_game_header.dart';
import 'package:quantlay/features/homepage/featured_weather_player.dart';
import 'package:quantlay/features/venue/weather_timeline.dart';
import 'package:quantlay/features/venue/game_horizon.dart';
import 'package:quantlay/features/venue/kickoff_weather.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';
import 'game_horizon_test.dart' show weatherJson;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExplorerBundle game, indoor;
  setUpAll(() async {
    final repo = testExplorerRepository();
    game = await repo.load(leadGameId);
    indoor = await repo.load('2026_01_ARI_LAC');
  });
  GameHorizon horizon(ExplorerBundle b, {int day = 6, bool complete = true}) {
    final start = DateTime.utc(2026, 9, day, 20, 25);
    var cursor = start;
    final json = weatherJson(b, 'clear');
    json['kickoffAt'] = start.toIso8601String();
    json['validAt'] = start.toIso8601String();
    (json['payload'] as Map)['gameWindow'] = [
      for (final row in [
        ('clear', true, 4896),
        ('overcast', true, 4032),
        ('rain', true, 3456),
        if (complete) ('rain', false, 2016),
      ])
        {
          'start': cursor.toIso8601String(),
          'end': (cursor = cursor.add(
            Duration(seconds: row.$3),
          )).toIso8601String(),
          'conditionCode': row.$1,
          'isDay': row.$2,
          'temperature': 61,
        },
    ];
    return GameHorizon.forGame(
      b,
      reading: KickoffWeather(json),
      kickoff: start,
    );
  }

  Widget header(GameHorizon weather, {bool reduced = false}) => MaterialApp(
    theme: QuantlayTheme.light,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
      child: child!,
    ),
    home: Scaffold(
      body: Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: 800,
          child: FeaturedWeatherPlayer(
            bundle: game,
            weather: weather,
            prepareAssets: (_, _) => Future.value(),
            builder: (context, playback, _) => FeaturedGameHeader(
              bundle: game,
              weather: weather,
              inset: 24,
              compact: false,
              compactDesktop: true,
              playback: playback,
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets('band probe', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(860, 460);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(theme: QuantlayTheme.light, home: const SizedBox()),
    );
    await tester.runAsync(
      () => FeaturedWeatherPlayer.preload(
        tester.element(find.byType(SizedBox).first),
        game,
      ),
    );
    await tester.pumpWidget(
      RepaintBoundary(key: const ValueKey('band'), child: header(horizon(game, day: 7))),
    );
    await tester.pump(const Duration(milliseconds: 401));
    await tester.pump(const Duration(milliseconds: 2600));
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(const ValueKey('band')),
      matchesGoldenFile('goldens/tmp_band.png'),
    );
  });
}
