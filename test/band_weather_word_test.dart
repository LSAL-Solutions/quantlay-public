import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/venue/weather_widget.dart';

/// The header band names the kickoff's sky in one word (owner boards
/// 2026-10-15: "48° SUNNY"): a clear sky is sunny by day and clear after dark.
void main() {
  test('a clear sky is sunny by day and clear at night', () {
    expect(WeatherCondition.clear.bandWord(), 'SUNNY');
    expect(WeatherCondition.clear.bandWord(night: true), 'CLEAR');
  });

  test('every condition has a short upper-case word', () {
    for (final c in WeatherCondition.values) {
      for (final night in [false, true]) {
        final word = c.bandWord(night: night);
        expect(word, word.toUpperCase());
        expect(word, isNotEmpty);
        expect(word.length, lessThanOrEqualTo(13), reason: '${c.name} fits the band');
      }
    }
  });
}
