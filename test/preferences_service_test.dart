import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/platform/preferences_service.dart';

void main() {
  test('memory preferences round-trip, keep session and local apart, and refuse when unavailable', () {
    final prefs = MemoryPreferencesService();
    expect(prefs.read('a'), isNull);
    expect(prefs.write('a', '1'), true);
    expect(prefs.read('a'), '1');
    expect(prefs.read('a', session: true), isNull);
    expect(prefs.write('a', '2', session: true), true);
    expect(prefs.read('a'), '1');
    expect(prefs.read('a', session: true), '2');
    expect(prefs.remove('a'), true);
    expect(prefs.read('a'), isNull);
    expect(prefs.read('a', session: true), '2');
    prefs.available = false;
    expect(prefs.write('b', '3'), false);
    expect(prefs.read('a', session: true), isNull);
    expect(prefs.remove('a', session: true), false);
  });

  test(
    'the local service is the stub off the web: nothing read, nothing kept',
    () {
      const prefs = LocalPreferencesService();
      expect(prefs.write('k', 'v'), false);
      expect(prefs.read('k'), isNull);
      expect(prefs.remove('k'), false);
    },
  );
}
