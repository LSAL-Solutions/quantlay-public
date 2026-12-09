import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/venue/kickoff_weather.dart';
import 'package:quantlay/features/venue/venue.dart';

/// The reading the feed serves for a published game: bound to the game, its
/// stadium and its kickoff, with no forecast digest because no saved forecast
/// was an input.
Map<String, dynamic> reading({String digest = ''}) => {
  'gameId': '2026_03_LA_DEN',
  'forecastDigest': digest,
  'stadium': Venues.of('Denver')!.stadium,
  'source': 'Open-Meteo',
  'sourceUrl': 'https://api.open-meteo.com/v1/forecast',
  'issuedAt': '2026-09-24T09:00:00.000Z',
  'retrievedAt': '2026-09-24T09:00:00.000Z',
  'validAt': '2026-09-28T00:00:00.000Z',
  'kickoffAt': '2026-09-28T00:20:00.000Z',
  'payload': {
    'version': '3.1',
    'id': 'open-meteo:2026_03_LA_DEN:2026-09-28T00:20:00.000Z',
    'updatedAt': '2026-09-24T09:00:00.000Z',
    'units': {'temperature': 'fahrenheit', 'wind': 'mph'},
    'location': {'name': 'Denver, CO'},
    'current': {
      'temperature': 71,
      'tempMin': 55,
      'tempMax': 82,
      'conditionCode': 'overcast',
    },
    'forecast': [
      {
        'label': 'Game day',
        'tempMin': 55,
        'tempMax': 82,
        'conditionCode': 'overcast',
      },
    ],
    'time': {'localTimeOfDay': (18 * 60 + 20) / 1440, 'isDay': true},
  },
};

void main() {
  test('a published game with no saved forecast binds its weather to the game', () {
    final weather = KickoffWeather(reading());
    expect(weather.forecastDigest, isEmpty);
    expect(weather.covers(DateTime.parse('2026-09-28T00:20:00.000Z')), isTrue);
  });

  test('a saved forecast still binds its weather to that forecast', () {
    expect(KickoffWeather(reading(digest: 'a' * 64)).forecastDigest, 'a' * 64);
  });

  test('a malformed forecast digest is still refused', () {
    expect(() => KickoffWeather(reading(digest: 'wrong')), throwsFormatException);
  });
}
