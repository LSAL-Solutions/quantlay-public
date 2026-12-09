import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/venue/game_horizon.dart';
import 'package:quantlay/features/venue/kickoff_weather.dart';
import 'package:quantlay/features/venue/weather_widget.dart';

import 'game_horizon_test.dart' show weatherJson;
import 'support/explorer_fixture.dart';

void main() {
  late ExplorerBundle game;
  setUpAll(() async {
    game = await testExplorerRepository().load(leadGameId);
  });

  /// A forecast read in daylight (the reading's own flag says day) for a
  /// game that kicks off after dark: its window opens on a clear night.
  GameHorizon afterDark({bool window = true}) {
    final start = DateTime.utc(2026, 9, 6, 20, 25);
    final json = weatherJson(game, 'clear', isDay: true);
    json['kickoffAt'] = start.toIso8601String();
    json['validAt'] = start.toIso8601String();
    if (window) {
      var cursor = start;
      (json['payload'] as Map)['gameWindow'] = [
        for (final row in [('clear', false, 4896), ('clear', false, 4032), ('clear', false, 3456), ('clear', false, 2016)])
          {
            'start': cursor.toIso8601String(),
            'end': (cursor = cursor.add(Duration(seconds: row.$3))).toIso8601String(),
            'conditionCode': row.$1,
            'isDay': row.$2,
            'temperature': 52,
          },
      ];
    }
    return GameHorizon.forGame(game, reading: KickoffWeather(json), kickoff: start);
  }

  test('the reading\'s own flag says day, the kickoff sky says night', () {
    final weather = afterDark();
    // The snapshot of when it was read: day.
    expect(weather.night, isFalse);
    // The sky at kickoff, as the scene draws it: night.
    expect(weather.atKickoff.night, isTrue);
    expect(weather.atKickoff.measurements['conditionCode'], 'clear');
  });

  test('without a window the reading stands for kickoff', () {
    final weather = afterDark(window: false);
    expect(weather.atKickoff.night, weather.night);
  });

  test('a clear night is a moon and "clear", never the sun or "sunny"', () {
    expect(WeatherCondition.clear.iconAt(night: true), Icons.dark_mode_outlined);
    expect(WeatherCondition.clear.bandWord(night: true), 'CLEAR');
    expect(WeatherCondition.clear.moonAt(night: true), isTrue);
    // By day it is the sun, and sunny.
    expect(WeatherCondition.clear.iconAt(), Icons.wb_sunny_outlined);
    expect(WeatherCondition.clear.bandWord(), 'SUNNY');
    expect(WeatherCondition.clear.moonAt(), isFalse);
  });

  test('after dark cloud is under the moon too, and rain stays rain', () {
    for (final c in [WeatherCondition.partlyCloudy, WeatherCondition.cloudy]) {
      expect(c.iconAt(night: true), Icons.dark_mode_outlined, reason: c.name);
      expect(c.iconAt(), c.icon, reason: c.name);
    }
    for (final c in [WeatherCondition.rain, WeatherCondition.snow, WeatherCondition.fog, WeatherCondition.windy]) {
      expect(c.iconAt(night: true), c.icon, reason: c.name);
      expect(c.moonAt(night: true), isFalse, reason: c.name);
    }
  });
}
