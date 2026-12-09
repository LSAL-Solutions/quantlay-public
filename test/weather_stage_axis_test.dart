import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/homepage/featured_game_header.dart';
import 'package:quantlay/features/homepage/featured_weather_player.dart';
import 'package:quantlay/features/venue/game_horizon.dart';
import 'package:quantlay/features/venue/kickoff_weather.dart';
import 'package:quantlay/features/venue/weather_scene_size.dart';
import 'package:quantlay/features/venue/weather_seam.dart';
import 'package:quantlay/features/venue/weather_stage_axis.dart';
import 'package:quantlay/features/venue/weather_timeline.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/scene_text.dart';

import 'game_horizon_test.dart' show weatherJson;
import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExplorerBundle game;
  setUpAll(() async => game = await leadBundle());

  test(
    'unequal stages remain continuous on the seam’s exact time boundaries',
    () {
      for (final shares in [
        [.34, .28, .38],
        [.0625, .9375],
        [.005, .99, .005],
      ]) {
        final axis = WeatherStageAxis(shares);
        final seam = WeatherSeam(
          viewportWidth: 1440,
          stages: [for (final x in shares) (x, .5)],
        );
        expect(axis.boundaries, seam.boundaries);
        expect(axis.samples, orderedEquals([...axis.samples]..sort()));
        final values = [for (var i = 0; i < shares.length; i++) i.toDouble()];
        double value(double x) =>
            axis.sample(x, values, (a, b, t) => a + (b - a) * t);
        for (final x in axis.boundaries.skip(1).take(shares.length - 1)) {
          expect((value(x + 1e-6) - value(x - 1e-6)).abs(), lessThan(.001));
        }
        expect(value(0), values.first);
        expect(value(1), values.last);
      }
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'all weather combinations share a smooth sky in ${dark ? 'dark' : 'light'}',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        for (final codes in [
          [('clear', true), ('overcast', true), ('rain', true)],
          [('snow', true), ('fog', true), ('clear', true)],
          [('clear', true), ('clear', false)],
          [('windy', true), ('rain', false)],
        ]) {
          final json = weatherJson(game, codes.first.$1);
          var time = DateTime.utc(2026, 9, 14, 23);
          final start = time;
          json['kickoffAt'] = start.toIso8601String();
          (json['payload'] as Map)['gameWindow'] = [
            for (final (code, day) in codes)
              {
                'start': time.toIso8601String(),
                'end': (time = time.add(
                  Duration(seconds: 14400 ~/ codes.length),
                )).toIso8601String(),
                'conditionCode': code,
                'isDay': day,
                'temperature': 61,
              },
          ];
          final weather = GameHorizon.forGame(
            game,
            reading: KickoffWeather(json),
            kickoff: start,
          );
          final timeline = WeatherTimeline(weather);
          await tester.pumpWidget(
            MaterialApp(
              theme: dark ? QuantlayTheme.dark : QuantlayTheme.light,
              home: Scaffold(
                body: Builder(
                  builder: (context) {
                    for (final stage in timeline.stages) {
                      final source = weather.during(stage.period);
                      final palette = HorizonPalette.stage(
                        context,
                        source,
                        weather,
                      );
                      final plate = context.qlHeroHeader.controlGround(
                        palette.sky,
                      );
                      final ink = SceneText.carrierInk(plate);
                      final a = plate.computeLuminance(),
                          b = ink.computeLuminance();
                      expect(
                        (math.max(a, b) + .05) / (math.min(a, b) + .05),
                        greaterThanOrEqualTo(4.5),
                      );
                      if (!codes.any((c) => !c.$2)) {
                        expect(
                          palette.sky,
                          HorizonPalette.of(context, source).sky,
                        );
                      } else if (!source.night) {
                        final hue = HSLColor.fromColor(palette.sky).hue;
                        expect(
                          hue,
                          inInclusiveRange(180, 300),
                          reason: 'Dusk is blue-grey sky, never cream paper',
                        );
                      }
                    }
                    return GameReaderScene(
                      bundle: game,
                      weather: weather,
                      layout: const WeatherSceneLayout(40),
                      playback: FeaturedWeatherFrame(
                        weather: weather,
                        timeline: timeline,
                        progress: 1,
                        bandKey: GlobalKey(),
                      ),
                    );
                  },
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final painter = tester
              .widget<CustomPaint>(
                find.descendant(
                  of: find.byKey(const ValueKey('featured-scene')),
                  matching: find.byType(CustomPaint),
                ),
              )
              .painter!;
          final recorder = ui.PictureRecorder();
          painter.paint(Canvas(recorder), const Size(1000, 40));
          final picture = recorder.endRecording();
          await tester.runAsync(() async {
            final image = await picture.toImage(1000, 40);
            final pixels = (await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            ))!.buffer.asUint8List();
            final axis = WeatherStageAxis(
              timeline.groups.map((g) => g.share(timeline.stages)).toList(),
            );
            for (final x in axis.boundaries.skip(1).take(axis.length - 1)) {
              final at = (x * 1000).round();
              final left = (20 * 1000 + at - 1) * 4,
                  right = (20 * 1000 + at + 1) * 4;
              expect(pixels[left + 3], 255);
              for (var channel = 0; channel < 3; channel++) {
                expect(
                  (pixels[left + channel] - pixels[right + channel]).abs(),
                  lessThan(12),
                  reason: '$codes has no visible vertical colour edge',
                );
              }
            }
            image.dispose();
            picture.dispose();
          });
          expect(tester.takeException(), isNull);
        }
      },
    );
  }
}
