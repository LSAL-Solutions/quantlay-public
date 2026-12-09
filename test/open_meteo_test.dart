import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/venue/kickoff_weather.dart';
import 'package:quantlay/features/venue/open_meteo.dart';
import 'package:quantlay/features/venue/venue.dart';

import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fixture = File('test/fixtures/open_meteo_kickoff.json')
      .readAsStringSync();
  final kickoff = DateTime.utc(2026, 9, 15, 0, 15);
  final now = DateTime.utc(2026, 9, 20, 12);
  final venue = Venues.of('Kansas City')!;
  late ExplorerBundle bundle;
  setUpAll(
    () async => bundle = await testExplorerRepository().load(leadGameId),
  );
  Map<String, dynamic> reply() => jsonDecode(fixture) as Map<String, dynamic>;
  KickoffWeather reading(Map<String, dynamic> json, {DateTime? at}) =>
      KickoffWeather(
        OpenMeteo.kickoffJson(
          json,
          gameId: bundle.member.gameId,
          digest: bundle.member.digest,
          venue: venue,
          requested: OpenMeteo.request(venue, at ?? kickoff, now: now),
          kickoff: at ?? kickoff,
          retrievedAt: now,
        ),
      );

  test(
    'requests the game date and hourly conditions, never current weather',
    () {
      final uri = OpenMeteo.request(venue, kickoff, now: now);
      expect(uri.host, 'api.open-meteo.com');
      expect(uri.queryParameters['latitude'], '39.0489');
      expect(uri.queryParameters['start_date'], '2026-09-14');
      expect(uri.queryParameters['end_date'], '2026-09-16');
      expect(uri.queryParameters['timeformat'], 'unixtime');
      expect(uri.queryParameters['timezone'], 'auto');
      expect(uri.queryParameters['hourly'], contains('wind_gusts_10m'));
      expect(uri.queryParameters['hourly'], contains('is_day'));
      expect(uri.queryParameters.containsKey('current'), isFalse);
      expect(uri.queryParameters.containsKey('forecast_days'), isFalse);
      expect(
        OpenMeteo.request(venue, DateTime.utc(2025, 1, 1), now: now).host,
        'archive-api.open-meteo.com',
      );
      expect(
        () => OpenMeteo.request(
          venue,
          now.add(const Duration(days: 30)),
          now: now,
        ),
        throwsStateError,
      );
    },
  );

  test(
    'UTC midnight kickoff picks the stadium-local game day and nearest hour',
    () {
      final r = reading(reply());
      expect(r.matches(bundle, venue.stadium), isTrue);
      expect(r.covers(kickoff), isTrue);
      expect(r.kickoffAt, kickoff);
      expect(r.validAt, DateTime.utc(2026, 9, 15));
      expect(r.retrievedAt, now);
      expect(r.issuedAt, now);
      expect(r.payload['updatedAt'], now.toIso8601String());
      expect(r.payload['current']['temperature'], 91.1);
      expect(r.payload['current']['windGust'], 29.5);
      expect(r.payload['current']['conditionCode'], 'clear');
      expect(r.payload['forecast'], hasLength(1));
      expect(r.payload['forecast'][0]['label'], 'Game day');
      final daily = reply()['daily'];
      expect(r.payload['current']['tempMax'], daily['temperature_2m_max'][0]);
      expect(r.payload['time']['localTimeOfDay'], closeTo(19.25 / 24, 1e-9));
      expect(r.payload['time']['timezone'], 'America/Chicago');
      expect(r.covers(kickoff.add(const Duration(days: 1))), isFalse);
    },
  );

  test(
    'current conditions and other days cannot substitute for a missing hour',
    () {
      final json = reply();
      json['current'] = {'temperature_2m': -40, 'weather_code': 75};
      expect(reading(json).payload['current']['temperature'], 91.1);
      expect(
        () => reading(json, at: kickoff.add(const Duration(days: 5))),
        throwsFormatException,
      );
      final times = json['hourly']['time'] as List;
      final selected = times.indexOf(
        DateTime.utc(2026, 9, 15).millisecondsSinceEpoch ~/ 1000,
      );
      json['hourly']['temperature_2m'][selected] = null;
      expect(() => reading(json), throwsFormatException);
    },
  );

  test(
    'daylight, precipitation and gusts come from the selected kickoff hour',
    () {
      final json = reply();
      final times = json['hourly']['time'] as List;
      final i = times.indexOf(
        DateTime.utc(2026, 9, 15).millisecondsSinceEpoch ~/ 1000,
      );
      json['hourly']['weather_code'][i] = 65;
      json['hourly']['is_day'][i] = 0;
      json['hourly']['precipitation'][i] = 8;
      final r = reading(json);
      expect(r.payload['current']['conditionCode'], 'heavy-rain');
      expect(r.payload['current']['precipitationLevel'], 'heavy');
      expect(r.payload['time']['isDay'], isFalse);
    },
  );

  test('sunset splits the game window at the sourced instant, not the hour boundary', () {
    final json = reply();
    final daily = json['daily'] as Map;
    final count = (daily['time'] as List).length;
    daily['sunrise'] = List.generate(
      count,
      (i) => DateTime.utc(2026, 9, 14 + i, 12).millisecondsSinceEpoch ~/ 1000,
    );
    daily['sunset'] = List.generate(
      count,
      (i) =>
          DateTime.utc(2026, 9, 15 + i, 0, 27).millisecondsSinceEpoch ~/ 1000,
    );
    final r = reading(json);
    final periods = r.payload['gameWindow'] as List;
    expect(periods.first['start'], kickoff.toIso8601String());
    expect(
      periods.first['end'],
      DateTime.utc(2026, 9, 15, 0, 27).toIso8601String(),
    );
    expect(periods.first['isDay'], isTrue);
    expect(periods[1]['isDay'], isFalse);
    expect(periods[1]['start'], periods.first['end']);
    expect(
      periods.last['end'],
      kickoff.add(const Duration(hours: 4)).toIso8601String(),
    );
    expect(
      reading(
        json,
        at: DateTime.utc(2026, 9, 15, 0, 28),
      ).payload['time']['isDay'],
      isFalse,
    );
  });

  test(
    'cache distinguishes rescheduled kickoffs and expires after 15 minutes',
    () async {
      var calls = 0;
      var clock = now;
      final service = OpenMeteo(
        clock: () => clock,
        client: MockClient((_) async {
          calls++;
          return calls == 1
              ? http.Response('unavailable', 503)
              : http.Response(fixture, 200);
        }),
      );
      await expectLater(
        service.kickoffWeather(bundle, venue, kickoff: kickoff),
        throwsA(isA<http.ClientException>()),
      );
      final first = await service.kickoffWeather(
        bundle,
        venue,
        kickoff: kickoff,
      );
      final again = await service.kickoffWeather(
        bundle,
        venue,
        kickoff: kickoff,
      );
      expect(identical(first, again), isTrue);
      expect(calls, 2);
      final moved = kickoff.add(const Duration(hours: 1));
      final rescheduled = await service.kickoffWeather(
        bundle,
        venue,
        kickoff: moved,
      );
      expect(rescheduled.kickoffAt, moved);
      expect(calls, 3);
      clock = now.add(const Duration(minutes: 16));
      await service.kickoffWeather(bundle, venue, kickoff: moved);
      expect(calls, 4);
    },
  );

  test('WMO weather and measured intensity cover every scene family', () {
    expect(OpenMeteo.conditionCode(0), 'clear');
    expect(OpenMeteo.conditionCode(3), 'overcast');
    expect(OpenMeteo.conditionCode(45), 'fog');
    expect(OpenMeteo.conditionCode(51), 'drizzle');
    expect(OpenMeteo.conditionCode(61), 'rain');
    expect(OpenMeteo.conditionCode(75), 'snow');
    expect(OpenMeteo.conditionCode(95), 'thunderstorm');
    expect(OpenMeteo.conditionCode(82), 'heavy-rain');
    expect(
      OpenMeteo.precipitationLevel(millimetres: 0, condition: 'clear'),
      'none',
    );
    expect(
      OpenMeteo.precipitationLevel(millimetres: .4, condition: 'clear'),
      'light',
    );
    expect(
      OpenMeteo.precipitationLevel(millimetres: 3, condition: 'clear'),
      'moderate',
    );
    expect(
      OpenMeteo.precipitationLevel(millimetres: 9, condition: 'drizzle'),
      'heavy',
    );
    expect(
      OpenMeteo.precipitationLevel(millimetres: 0, condition: 'rain'),
      'moderate',
    );
  });
}
