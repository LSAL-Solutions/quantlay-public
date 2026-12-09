import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/venue/game_horizon.dart';
import 'package:quantlay/features/venue/kickoff_weather.dart';
import 'package:quantlay/features/venue/weather_motion.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';

import 'support/explorer_fixture.dart';
import 'game_horizon_test.dart' show weatherJson;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExplorerBundle bundle;
  setUpAll(() async => bundle = await leadBundle());
  WeatherMotion motion(HorizonScene scene, Map<String, dynamic> current) {
    final json = weatherJson(bundle, 'rain', windUnit: 'mph');
    final payload = json['payload'] as Map;
    payload['current'] = {...payload['current'] as Map, ...current};
    return WeatherMotion(GameHorizon(scene, reading: KickoffWeather(json)));
  }

  test('the fall and its density follow the stated band, not the wind', () {
    // Rain implies at least a moderate band; a measured fall can raise it.
    final moderate = motion(HorizonScene.rain, {
      'precipitation': .2,
      'windSpeed': 2,
    });
    final heavy = motion(HorizonScene.rain, {
      'precipitation': 20,
      'windSpeed': 2,
    });
    final light = motion(HorizonScene.rain, {'precipitationLevel': 'light'});
    expect(moderate.band, 'moderate');
    expect(heavy.band, 'heavy');
    expect(light.band, 'light');
    expect(light.rainPeriod, 2);
    expect(moderate.rainPeriod, 1.4);
    expect(heavy.rainPeriod, .9);
    expect(light.rainSpacing, greaterThan(moderate.rainSpacing));
    expect(moderate.rainSpacing, greaterThan(heavy.rainSpacing));
    final windy = motion(HorizonScene.rain, {
      'precipitation': 20,
      'windSpeed': 35,
    });
    expect(windy.rainPeriod, heavy.rainPeriod);
    // Neither a band nor a measured fall: the rain stays still.
    expect(motion(HorizonScene.rain, {}).band, isNull);
    expect(motion(HorizonScene.rain, {}).precipitationMoves, isFalse);
  });
  test('cloud drifts wherever it is, on the recorded wind or a still day\'s drift; '
      'the sun and the night sky live (owner 2026-10-21: "movement will help")', () {
    final rain = motion(HorizonScene.rain, {
      'precipitation': 3,
      'cloudCover': 90,
      'windSpeed': 12,
    });
    expect(rain.precipitationMoves, isTrue);
    expect(rain.cloudsMove, isTrue, reason: 'the rain\'s cloud drifts as it falls');
    final cloud = motion(HorizonScene.overcast, {
      'cloudCover': 90,
      'windSpeed': 12,
    });
    expect(cloud.cloudsMove, isTrue);
    expect(cloud.cloudPeriod, closeTo((90 - 50 * 12 / 35) * 2.6, 1e-9));
    final still = motion(HorizonScene.overcast, {'cloudCover': 90});
    expect(still.cloudsMove, isTrue);
    expect(still.cloudPeriod, greaterThan(cloud.cloudPeriod), reason: 'no wind, a slower drift');
    final fair = motion(HorizonScene.clear, {
      'cloudCover': 20,
      'windSpeed': 6,
    });
    expect(fair.faintClouds, isTrue);
    expect(fair.cloudsMove, isTrue);
    final cloudless = motion(HorizonScene.clear, {'cloudCover': 0, 'windSpeed': 6});
    expect(cloudless.cloudsMove, isFalse);
    expect(cloudless.sunny, isTrue);
    expect(cloudless.active, isTrue, reason: 'the sun\'s light turns and breathes');
    expect(motion(HorizonScene.night, {}).twinkles, isTrue);
    expect(motion(HorizonScene.night, {}).lightsMove, isTrue);
    expect(motion(HorizonScene.night, {}).active, isTrue);
  });
  test(
    'strong snow gusts increase sideways travel without accelerating the fall',
    () {
      final wind = motion(HorizonScene.snow, {
        'precipitation': 1,
        'windGust': 20,
      });
      final gust = motion(HorizonScene.snow, {
        'precipitation': 1,
        'windGust': 40,
      });
      expect(wind.snowPeriod, gust.snowPeriod);
      expect(wind.snowPeriod, 14);
      expect(gust.gust, greaterThan(wind.gust));
    },
  );
  test(
    'seam depth follows measured weather, not daylight or missing wind units',
    () {
      final calm = motion(HorizonScene.clear, {'windSpeed': 0, 'windGust': 0});
      final wind = motion(HorizonScene.wind, {'windSpeed': 30, 'windGust': 40});
      final rain = motion(HorizonScene.rain, {'precipitation': 10});
      expect(calm.severity, lessThan(.05));
      expect(wind.severity, greaterThan(calm.severity));
      expect(rain.severity, 1);
      expect(motion(HorizonScene.night, {}).severity, calm.severity);
      expect(
        motion(HorizonScene.dome, {
          'windSpeed': 99,
          'precipitation': 50,
        }).severity,
        0,
      );
      expect(
        WeatherMotion(const GameHorizon(HorizonScene.neutral)).severity,
        0,
      );
    },
  );
  test('a roof stays still; wind streaks blow only with measured wind', () {
    expect(
      motion(HorizonScene.dome, {'windSpeed': 30, 'precipitation': 8}).active,
      isFalse,
    );
    expect(motion(HorizonScene.wind, {}).windMoves, isFalse);
    final wind = motion(HorizonScene.wind, {
      'windSpeed': 20,
      'windDirection': 270,
    });
    expect(wind.active, isTrue);
    expect(wind.direction, closeTo(1, 1e-9));
  });
}
