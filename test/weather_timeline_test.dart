import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/homepage/featured_game_header.dart';
import 'package:quantlay/features/homepage/featured_weather_player.dart';
import 'package:quantlay/features/homepage/featured_weather_stages.dart';
import 'package:quantlay/features/venue/weather_timeline.dart';
import 'package:quantlay/features/venue/weather_motion.dart';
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

  for (final reduced in [false, true]) {
    testWidgets(
      'weather chips hold, navigate and release a scene (reduced: $reduced)',
      (tester) async {
        final weather = horizon(game, day: reduced ? 24 : 23);
        await tester.pumpWidget(
          MaterialApp(theme: QuantlayTheme.light, home: const SizedBox()),
        );
        await tester.runAsync(
          () => FeaturedWeatherPlayer.preload(
            tester.element(find.byType(SizedBox).first),
            game,
          ),
        );
        await tester.pumpWidget(header(weather, reduced: reduced));
        await settle(tester);
        await tester.pump(const Duration(milliseconds: 3200));
        FeaturedWeatherFrame frame() => tester
            .widget<FeaturedGameHeader>(find.byType(FeaturedGameHeader))
            .playback!;
        final first = find.byKey(const ValueKey('weather-stage-chip-0'));
        expect(tester.getSize(first), const Size(44, 44));
        await tester.tap(first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(frame().heldStage, 0);
        expect(frame().current.scene, HorizonScene.clear);
        expect(
          frame().bands.every((b) => b.$1.scene == HorizonScene.clear),
          isTrue,
        );
        expect(find.text('Clear'), findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(frame().heldStage, 1);
        expect(frame().current.scene, HorizonScene.overcast);
        expect(find.text('Overcast'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('weather-stage-chip-1')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(frame().heldStage, isNull);
        expect(frame().settled, isTrue);
        expect(frame().bands.map((b) => b.$2), [.34, .28, .38]);
        expect(find.text('Night rain'), findsOneWidget);
        expect(
          find.byTooltip('Replay game-day weather'),
          reduced ? findsNothing : findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  test(
    'transition widths are real time shares and closed roofs have no sequence',
    () {
      final weather = horizon(game);
      expect(weather.periods.map((p) => p.label), [
        'Clear',
        'Cloud',
        'Rain',
        'Night rain',
      ]);
      expect(weather.periods.map((p) => p.share), [.34, .28, .24, .14]);
      expect(horizon(indoor).periods, isEmpty);
      expect(horizon(game, complete: false).periods, isEmpty);
    },
  );

  test('wind fluctuations merge into one night; brief arriving weather stays static', () {
    GameHorizon withRows(List<(String, bool, int)> rows) {
      var cursor = DateTime.utc(2026, 9, 6, 20, 25);
      final raw = weatherJson(game, rows.first.$1);
      raw['kickoffAt'] = cursor.toIso8601String();
      (raw['payload'] as Map)['gameWindow'] = [
        for (final row in rows)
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
      return GameHorizon.forGame(game, reading: KickoffWeather(raw));
    }

    final merged = WeatherTimeline(
      withRows([
        ('windy', true, 900),
        ('windy', false, 3600),
        ('clear', false, 3600),
        ('windy', false, 3600),
        ('clear', false, 2700),
      ]),
    );
    expect(merged.stages.map((s) => s.seconds), [900, 13500]);
    expect(merged.stages.map((s) => s.label), [
      'Clear, gusting',
      'Night, wind holds',
    ]);
    expect(merged.duration, const Duration(milliseconds: 1720));
    expect(merged.holds.every((hold) => hold >= 600), isTrue);
    expect(
      WeatherTimeline(
        withRows([('overcast', true, 12672), ('rain', true, 1728)]),
      ).canAnimate,
      isFalse,
    );
    expect(
      WeatherTimeline(
        withRows([('overcast', true, 11520), ('rain', true, 2880)]),
      ).canAnimate,
      isTrue,
    );
    expect(
      WeatherTimeline(
        withRows([('cloudy', true, 7200), ('overcast', true, 7200)]),
      ).stages,
      hasLength(1),
    );
  });

  test('settled and reduced-motion frames retain the chronological day-to-night window', () {
    final weather = horizon(game);
    final timeline = WeatherTimeline(weather);
    for (final progress in [0.0, .25, .5, .75, .92, .97, 1.0]) {
      final frame = FeaturedWeatherFrame(
        weather: weather,
        timeline: timeline,
        progress: progress,
        bandKey: GlobalKey(),
      );
      expect(frame.bands.fold(0.0, (n, band) => n + band.$2), closeTo(1, 1e-9));
      expect(frame.bands.every((band) => band.$2 >= 0), isTrue);
    }
    final frame = FeaturedWeatherFrame(
      weather: weather,
      timeline: timeline,
      progress: 1,
      bandKey: GlobalKey(),
    );
    expect(
      frame.current.night,
      isTrue,
      reason: 'The settled card must not return to kickoff daylight',
    );
    expect(frame.bands.map((b) => b.$2), [.34, .28, .38]);
    expect(frame.bands.map((b) => b.$1.night), [false, false, true]);
    expect(frame.radius, 18);
  });

  test(
    'three display groups preserve every source interval and its weight',
    () {
      final timeline = WeatherTimeline(horizon(game));
      expect(timeline.stages, hasLength(4));
      expect(timeline.groups, hasLength(3));
      expect(timeline.groups.expand((g) => g.indices), [0, 1, 2, 3]);
      expect(timeline.groups.map((g) => g.share(timeline.stages)), [
        .34,
        .28,
        .38,
      ]);
      expect(timeline.groups.last.period(timeline.stages).night, isTrue);
      expect(
        timeline.groups.last.period(timeline.stages).end,
        timeline.stages.last.end,
      );
    },
  );

  test('the edge spring leads card drift by sixty milliseconds', () {
    final weather = horizon(game), timeline = WeatherTimeline(horizon(game));
    FeaturedWeatherFrame frame(double elapsed) => FeaturedWeatherFrame(
      weather: weather,
      timeline: timeline,
      bandKey: GlobalKey(),
      progress: (600 + elapsed) / timeline.duration.inMilliseconds,
    );
    expect(frame(30).mix, greaterThan(0));
    expect(frame(30).cardMix, 0);
    expect(frame(140).cardMix, closeTo(frame(80).mix, 1e-9));
    expect(frame(260).mix, 1);
    expect(frame(260).cardMix, 1);
    final held = FeaturedWeatherFrame(
      weather: weather,
      timeline: timeline,
      bandKey: GlobalKey(),
      progress: 1,
      heldStage: 1,
      manualFrom: weather.during(timeline.stages.first.period),
      manualProgress: 30 / WeatherTimeline.transitionMilliseconds,
    );
    expect(held.mix, greaterThan(0));
    expect(held.cardMix, 0);
  });

  testWidgets('conditions clear the trough and replay stays on the sky', (
    tester,
  ) async {
    await tester.pumpWidget(header(horizon(game, day: 25)));
    await settle(tester);
    final scene = tester.getRect(find.byKey(const ValueKey('featured-scene')));
    final name = tester.getRect(find.text('Denver Broncos').first);
    expect(scene.contains(name.topLeft), isTrue);
    expect(scene.contains(name.bottomRight), isTrue);
    final replay = tester.getRect(
      find.byKey(const ValueKey('game-scene-replay')),
    );
    expect(scene.contains(replay.topLeft), isTrue);
    expect(scene.contains(replay.bottomRight - const Offset(.1, .1)), isTrue);
    final conditions = tester.getRect(
      find.byKey(const ValueKey('game-scene-conditions')),
    );
    final stages = tester.getRect(
      find.byKey(const ValueKey('featured-weather-stages')),
    );
    expect(scene.contains(stages.topLeft), isTrue);
    expect(scene.contains(stages.bottomRight), isTrue);
    expect(
      tester.getRect(find.byType(WeatherStageControls)).center.dx,
      closeTo(scene.center.dx, .01),
    );
    expect(stages.top - conditions.bottom, closeTo(8, .01));
    expect(conditions.center.dx, closeTo(scene.center.dx, .01));
    expect(tester.takeException(), isNull);
  });

  test(
    'scene and seam keep their time boundaries through a reversible hold',
    () {
      final weather = horizon(game), timeline = WeatherTimeline(horizon(game));
      final settled = FeaturedWeatherFrame(
        weather: weather,
        timeline: timeline,
        progress: 1,
        bandKey: GlobalKey(),
      );
      List<double> depths(FeaturedWeatherFrame frame) => [
        for (final band in frame.visualBands)
          band.value(
            (w) => WeatherMotion(w).severity,
            (a, b, t) => a + (b - a) * t,
          ),
      ];
      FeaturedWeatherFrame holding(double t) => FeaturedWeatherFrame(
        weather: weather,
        timeline: timeline,
        progress: 1,
        bandKey: GlobalKey(),
        heldStage: 0,
        manualFrom: settled.current,
        manualBands: settled.visualBands,
        manualProgress: t,
      );
      expect(
        depths(holding(0)),
        depths(settled),
        reason: 'No jump on first press',
      );
      expect(holding(.5).visualBands.map((b) => b.share), [.34, .28, .38]);
      final finalDepth = WeatherMotion(
        weather.during(timeline.stages.first.period),
      ).severity;
      for (final d in depths(holding(1))) {
        expect(d, finalDepth);
      }
      final interrupted = holding(.25);
      final next = FeaturedWeatherFrame(
        weather: weather,
        timeline: timeline,
        progress: 1,
        bandKey: GlobalKey(),
        heldStage: 1,
        manualFrom: interrupted.current,
        manualBands: interrupted.visualBands,
        manualProgress: 0,
      );
      expect(
        depths(next),
        depths(interrupted),
        reason: 'Rapid switching keeps the current edge',
      );
    },
  );

  test('merging wind around north uses a circular bearing and time-weighted measurements', () {
    final a = WeatherStage(
      start: DateTime.utc(2026),
      end: DateTime.utc(2026, 1, 1, 1),
      sky: HorizonScene.rain,
      night: false,
      windSeconds: 0,
      measurements: const {'windDirection': 350, 'windSpeed': 10},
    );
    final b = WeatherStage(
      start: a.end,
      end: a.end.add(const Duration(hours: 1)),
      sky: HorizonScene.rain,
      night: false,
      windSeconds: 0,
      measurements: const {'windDirection': 10, 'windSpeed': 20},
    );
    final merged = a.merge(b);
    expect(merged.measurements['windDirection'], closeTo(0, 1e-9));
    expect(merged.measurements['windSpeed'], 15);
  });

  testWidgets(
    'meaningful skies wait for settling, play once, and replay on request',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(theme: QuantlayTheme.light, home: const SizedBox()),
      );
      await tester.runAsync(
        () => FeaturedWeatherPlayer.preload(
          tester.element(find.byType(SizedBox).first),
          game,
        ),
      );
      final weather = horizon(game, day: 7);
      await tester.pumpWidget(header(weather));
      expect(
        find.byKey(const ValueKey('featured-weather-playing')),
        findsNothing,
      );
      await tester.pump(const Duration(milliseconds: 399));
      expect(
        find.byKey(const ValueKey('featured-weather-playing')),
        findsNothing,
      );
      await tester.pump(const Duration(milliseconds: 2));
      expect(
        find.byKey(const ValueKey('featured-weather-playing')),
        findsOneWidget,
      );
      await tester.pump(const Duration(milliseconds: 2600));
      expect(
        find.byKey(const ValueKey('featured-weather-settled')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('featured-weather-stages')),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.chevron_right), findsNWidgets(2));
      expect(find.byTooltip(RegExp(r'^Clear ·')), findsOneWidget);
      expect(find.byTooltip(RegExp(r'^Overcast ·')), findsOneWidget);
      expect(find.byTooltip(RegExp(r'^Rain → Night rain ·')), findsOneWidget);
      expect(find.textContaining('%'), findsNothing);
      await tester.tap(find.byTooltip('Replay game-day weather'));
      await tester.pump(const Duration(milliseconds: 401));
      expect(
        find.byKey(const ValueKey('featured-weather-playing')),
        findsOneWidget,
      );
      await settle(tester);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(header(weather));
      expect(
        find.byKey(const ValueKey('featured-weather-settled')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'offscreen and decoding headers wait; scrolling restarts the quiet window',
    (tester) async {
      final ready = Completer<void>();
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      final weather = horizon(game, day: 9);
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              controller: scroll,
              child: Column(
                children: [
                  const SizedBox(height: 900),
                  FeaturedWeatherPlayer(
                    bundle: game,
                    weather: weather,
                    prepareAssets: (_, _) => ready.future,
                    builder: (context, playback, _) => FeaturedGameHeader(
                      bundle: game,
                      weather: weather,
                      inset: 24,
                      compact: false,
                      compactDesktop: true,
                      playback: playback,
                    ),
                  ),
                  const SizedBox(height: 1000),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.byKey(const ValueKey('featured-weather-playing')),
        findsNothing,
      );
      ready.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.byKey(const ValueKey('featured-weather-playing')),
        findsNothing,
      );
      scroll.jumpTo(900);
      await tester.pump(const Duration(milliseconds: 300));
      scroll.jumpTo(910);
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.byKey(const ValueKey('featured-weather-playing')),
        findsNothing,
      );
      await tester.pump(const Duration(milliseconds: 101));
      expect(
        find.byKey(const ValueKey('featured-weather-playing')),
        findsOneWidget,
      );
      await settle(tester);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('reduced motion cross-fades the weighted sky without replay', (
    tester,
  ) async {
    await tester.pumpWidget(header(horizon(game, day: 8), reduced: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      find.byKey(const ValueKey('featured-weather-settled')),
      findsOneWidget,
    );
    expect(find.byTooltip('Replay game-day weather'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

/// The playback settles; the sky's own life goes on (owner 2026-10-21: the
/// clouds drift and the lights live), so a settle waits out the playback by
/// time rather than for every frame to stop.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 200; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
