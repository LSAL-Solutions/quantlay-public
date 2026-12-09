import 'package:flutter/foundation.dart';

const passingDepths = ['behind', 'short', 'intermediate', 'deep'];
String depthName(String id) =>
    const {
      'behind': 'Behind the line',
      'short': 'Short',
      'intermediate': 'Intermediate',
      'deep': 'Deep',
      'unknown': 'Unknown depth',
    }[id] ??
    id;
String depthRange(String id) =>
    const {
      'behind': '< 0 yd',
      'short': '0–9 yd',
      'intermediate': '10–19 yd',
      'deep': '20+ yd',
      'unknown': 'Unrecorded',
    }[id] ??
    '';

@immutable
class PassingSample {
  PassingSample(Map j)
    : n = j['n'] as int,
      attempts = j['attempts'] as int,
      unassigned = j['unassigned'] as int,
      dropbacks = j['dropbacks'] as int,
      sacks = j['sacks'] as int,
      scrambles = j['scrambles'] as int,
      counts = Map.unmodifiable({
        for (final row in j['entries'] as List)
          row['id'] as String: row['count'] as int,
      }) {
    if (n <= 0 ||
        counts.length != 5 ||
        !counts.keys.toSet().containsAll([...passingDepths, 'unknown']) ||
        counts.values.any((v) => v < 0) ||
        counts.values.fold<int>(0, (a, b) => a + b) != n ||
        unassigned < 0 ||
        sacks < 0 ||
        scrambles < 0 ||
        n + unassigned != attempts ||
        attempts + sacks + scrambles != dropbacks) {
      throw const FormatException('Passing cohort does not conserve counts.');
    }
  }
  final int n, attempts, unassigned, dropbacks, sacks, scrambles;
  final Map<String, int> counts;
  double share(String id) => (counts[id] ?? 0) / n;
}
