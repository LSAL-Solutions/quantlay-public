import 'dart:math' as math;

import 'package:http/http.dart' as http;

import '../explorer/explorer_bundle.dart';
import 'kickoff_weather.dart';
import 'venue.dart';
import '../../platform/main_thread_decode.dart';

/// Hourly weather at the scheduled kickoff, never conditions at page-load time.
/// The source clock and kickoff clock remain separate from the saved simulation.
class OpenMeteo {
  OpenMeteo({
    this.client,
    this.timeout = const Duration(seconds: 12),
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;
  static OpenMeteo shared = OpenMeteo();
  static const endpoint = 'https://api.open-meteo.com/v1/forecast';
  static const archiveEndpoint =
      'https://archive-api.open-meteo.com/v1/archive';
  static const source = 'Open-Meteo';
  final http.Client? client;
  final Duration timeout;
  final DateTime Function() clock;
  final _cache = <String, (DateTime, Future<KickoffWeather>)>{};

  /// Request a dated window around kickoff. Unix timestamps avoid interpreting
  /// the venue's local clock in the browser's timezone, including midnight games.
  static Uri request(Venue venue, DateTime kickoff, {DateTime? now}) {
    final at = kickoff.toUtc();
    final today = DateTime.parse(
      '${(now ?? DateTime.now()).toUtc().toIso8601String().split('T').first}T00:00:00Z',
    );
    final last = today.add(const Duration(days: 15));
    if (at.isAfter(last.add(const Duration(days: 1)))) {
      throw StateError('Kickoff is outside the weather forecast window.');
    }
    final start = at.subtract(const Duration(days: 1));
    final end = at.add(const Duration(days: 1));
    final archive = start.isBefore(today.subtract(const Duration(days: 90)));
    String date(DateTime value) => value.toIso8601String().split('T').first;
    return Uri.parse(archive ? archiveEndpoint : endpoint).replace(
      queryParameters: {
        'latitude': venue.lat.toStringAsFixed(4),
        'longitude': venue.lng.toStringAsFixed(4),
        'hourly': 'temperature_2m,weather_code,wind_speed_10m,wind_gusts_10m,wind_direction_10m,is_day,precipitation,cloud_cover,relative_humidity_2m',
        'daily':
            'temperature_2m_max,temperature_2m_min,weather_code,sunrise,sunset',
        'temperature_unit': 'fahrenheit',
        'wind_speed_unit': 'mph',
        'timezone': 'auto',
        'timeformat': 'unixtime',
        'start_date': date(start),
        'end_date': date(end.isAfter(last) ? last : end),
      },
    );
  }

  static const _levels = ['none', 'light', 'moderate', 'heavy'];

  /// The intensity the weather surface's precipitation takes: the stronger
  /// of the preceding hour's measured fall (WMO intensity bands, mm) and what
  /// the present condition itself implies. A chance of rain is a probability,
  /// not an intensity, and never stands in for either.
  static String precipitationLevel({
    required num? millimetres,
    required String condition,
  }) {
    final measured = switch (millimetres) {
      null => 0,
      <= 0 => 0,
      < 2.5 => 1,
      < 7.6 => 2,
      _ => 3,
    };
    final implied = switch (condition) {
      'drizzle' => 1,
      'rain' || 'sleet' || 'snow' || 'hail' => 2,
      'heavy-rain' || 'thunderstorm' => 3,
      _ => 0,
    };
    return _levels[math.max(measured, implied)];
  }

  /// WMO weather codes, as Open-Meteo reports them, to the condition codes
  /// the weather surface draws.
  static String conditionCode(int wmo) => switch (wmo) {
    0 => 'clear',
    1 => 'partly-cloudy',
    2 => 'cloudy',
    3 => 'overcast',
    45 || 48 => 'fog',
    51 || 53 || 55 => 'drizzle',
    56 || 57 || 66 || 67 => 'sleet',
    61 || 63 || 80 || 81 => 'rain',
    65 || 82 => 'heavy-rain',
    71 || 73 || 75 || 77 || 85 || 86 => 'snow',
    95 => 'thunderstorm',
    96 || 99 => 'hail',
    _ => 'cloudy',
  };

  static DateTime _instant(Object? seconds) {
    if (seconds is! num || !seconds.isFinite) {
      throw const FormatException('Missing hourly weather timestamp.');
    }
    return DateTime.fromMillisecondsSinceEpoch(
      (seconds * 1000).round(),
      isUtc: true,
    );
  }

  /// Select only the nearest hour (at most 30 minutes away) and its local day.
  /// Null/missing hours cannot turn into a current-weather fallback.
  ///
  /// [digest]: the forecast the reading is taken beside; none (empty) binds it
  /// to the game alone (the backend's reading, taken once for every visitor).
  static Map<String, dynamic> kickoffJson(
    Map<String, dynamic> reply, {
    required String gameId,
    String digest = '',
    required Venue venue,
    required Uri requested,
    required DateTime kickoff,
    required DateTime retrievedAt,
  }) {
    final hourly = reply['hourly'] as Map<String, dynamic>;
    final daily = reply['daily'] as Map<String, dynamic>;
    final times = (hourly['time'] as List).map(_instant).toList();
    var index = -1;
    var distance = const Duration(days: 365000);
    for (var i = 0; i < times.length; i++) {
      final delta = times[i].difference(kickoff).abs();
      if (delta < distance) {
        index = i;
        distance = delta;
      }
    }
    if (index < 0 || distance > const Duration(minutes: 30)) {
      throw const FormatException('No weather hour at the scheduled kickoff.');
    }
    num? value(String field) {
      final rows = hourly[field];
      final v = rows is List && index < rows.length ? rows[index] : null;
      return v is num && v.isFinite ? v : null;
    }

    final code = value('weather_code');
    final temp = value('temperature_2m');
    final isDay = value('is_day');
    if (code == null || temp == null || ![0, 1].contains(isDay)) {
      throw const FormatException('Incomplete kickoff weather hour.');
    }
    final offset = Duration(
      seconds: (reply['utc_offset_seconds'] as num).toInt(),
    );
    final local = kickoff.toUtc().add(offset);
    String day(DateTime d) => d.toIso8601String().split('T').first;
    final days = (daily['time'] as List).map(_instant).toList();
    final dayIndex = days.indexWhere((d) => day(d.add(offset)) == day(local));
    if (dayIndex < 0) {
      throw const FormatException('Missing game-day weather range.');
    }
    final low = daily['temperature_2m_min'][dayIndex];
    final high = daily['temperature_2m_max'][dayIndex];
    final dailyCode = daily['weather_code'][dayIndex];
    if (dailyCode is! num) {
      throw const FormatException('Missing game-day weather.');
    }
    final daylight = <(DateTime, DateTime)>[];
    final rises = daily['sunrise'], sets = daily['sunset'];
    if (rises is List && sets is List) {
      for (var i = 0; i < math.min(rises.length, sets.length); i++) {
        if (rises[i] is num && sets[i] is num) {
          final rise = _instant(rises[i]), set = _instant(sets[i]);
          if (set.isAfter(rise)) daylight.add((rise, set));
        }
      }
    }
    bool daylightAt(DateTime time, bool fallback) {
      final windows = daylight.where(
        (pair) => day(pair.$1.add(offset)) == day(time.toUtc().add(offset)),
      );
      return windows.isEmpty
          ? fallback
          : windows.any(
              (pair) => !time.isBefore(pair.$1) && time.isBefore(pair.$2),
            );
    }

    final condition = conditionCode(code.toInt());
    // Each hourly sample owns the half-hour on either side. Clip those
    // intervals to four hours of game time so shares represent duration.
    final end = kickoff.add(const Duration(hours: 4));
    final periods = <Map<String, dynamic>>[];
    var cursor = kickoff;
    for (var i = 0; i < times.length; i++) {
      final left = times[i].subtract(const Duration(minutes: 30));
      final right = times[i].add(const Duration(minutes: 30));
      if (!right.isAfter(kickoff) || !left.isBefore(end)) continue;
      final start = left.isBefore(kickoff) ? kickoff : left;
      final finish = right.isAfter(end) ? end : right;
      Object? sample(String key) {
        final rows = hourly[key];
        return rows is List && i < rows.length ? rows[i] : null;
      }

      final c = sample('weather_code'),
          t = sample('temperature_2m'),
          day = sample('is_day');
      if (start != cursor ||
          c is! num ||
          t is! num ||
          !t.isFinite ||
          ![0, 1].contains(day)) {
        break;
      }
      // Hourly weather and the solar clock have different boundaries.
      // Split at the sourced sunset/sunrise, not an invented 7pm cutover.
      final cuts = [
        start,
        for (final pair in daylight)
          for (final at in [pair.$1, pair.$2])
            if (at.isAfter(start) && at.isBefore(finish)) at,
        finish,
      ]..sort();
      for (var j = 0; j < cuts.length - 1; j++) {
        periods.add({
          'start': cuts[j].toUtc().toIso8601String(),
          'end': cuts[j + 1].toUtc().toIso8601String(),
          'conditionCode': conditionCode(c.toInt()),
          'temperature': t,
          'isDay': daylightAt(cuts[j], day == 1),
          for (final field in const {
            'wind_speed_10m': 'windSpeed',
            'wind_gusts_10m': 'windGust',
            'wind_direction_10m': 'windDirection',
            'precipitation': 'precipitation',
            'cloud_cover': 'cloudCover',
            'relative_humidity_2m': 'humidity',
          }.entries)
            if (sample(field.key) case final num v) field.value: v,
        });
      }
      cursor = finish;
    }
    final fetched = retrievedAt.toUtc().toIso8601String();
    return {
      'gameId': gameId,
      'forecastDigest': digest,
      'stadium': venue.stadium,
      'source': source,
      'sourceUrl': requested.toString(),
      // Open-Meteo supplies valid hours, not a model issuance receipt. This is
      // explicitly the retrieval clock in provenance, not a forecast issue time.
      'issuedAt': fetched,
      'retrievedAt': fetched,
      'validAt': times[index].toIso8601String(),
      'kickoffAt': kickoff.toUtc().toIso8601String(),
      'payload': {
        'version': '3.1',
        'id':
            'open-meteo:$gameId:${kickoff.toUtc().toIso8601String()}',
        'updatedAt': fetched,
        'units': {'temperature': 'fahrenheit', 'wind': 'mph'},
        'location': {'name': venue.city},
        'current': {
          'temperature': temp,
          'tempMin': low,
          'tempMax': high,
          'conditionCode': condition,
          'windSpeed': ?value('wind_speed_10m'),
          'windGust': ?value('wind_gusts_10m'),
          'windDirection': ?value('wind_direction_10m'),
          'precipitation': ?value('precipitation'),
          'cloudCover': ?value('cloud_cover'),
          'humidity': ?value('relative_humidity_2m'),
          'precipitationLevel': precipitationLevel(
            millimetres: value('precipitation'),
            condition: condition,
          ),
        },
        if (cursor == end) 'gameWindow': periods,
        'forecast': [
          {
            'label': 'Game day',
            'tempMin': low,
            'tempMax': high,
            'conditionCode': conditionCode(dailyCode.toInt()),
          },
        ],
        'time': {
          'localTimeOfDay': (local.hour * 60 + local.minute) / 1440,
          'isDay': daylightAt(kickoff, isDay == 1),
          'utcOffsetSeconds': offset.inSeconds,
          'timezone': reply['timezone'],
          'timezoneAbbreviation': reply['timezone_abbreviation'],
        },
      },
    };
  }

  Future<KickoffWeather> kickoffWeather(
    GameIdentity bundle,
    Venue venue, {
    required DateTime kickoff,
  }) {
    final now = clock().toUtc();
    final key =
        '${bundle.snapshotKey}|${venue.stadium}|${venue.lat}|${venue.lng}|${kickoff.toUtc().toIso8601String()}';
    final cached = _cache[key];
    if (cached != null &&
        now.difference(cached.$1) < const Duration(minutes: 15)) {
      return cached.$2;
    }
    final result = _fetch(bundle, venue, kickoff, now).catchError((
      Object error,
    ) {
      _cache.remove(key);
      throw error;
    });
    _cache[key] = (now, result);
    return result;
  }

  Future<KickoffWeather> _fetch(
    GameIdentity bundle,
    Venue venue,
    DateTime kickoff,
    DateTime now,
  ) async {
    final client = this.client ?? http.Client();
    try {
      final uri = request(venue, kickoff, now: now);
      final reply = await client.get(uri).timeout(timeout);
      if (reply.statusCode != 200) {
        throw http.ClientException(
          'Open-Meteo answered ${reply.statusCode}',
          uri,
        );
      }
      return KickoffWeather(
        kickoffJson(
          decodeJson(reply.body) as Map<String, dynamic>,
          gameId: bundle.member.gameId,
          digest: bundle.member.digest,
          venue: venue,
          requested: uri,
          kickoff: kickoff,
          retrievedAt: now,
        ),
      );
    } finally {
      if (this.client == null) client.close();
    }
  }
}
