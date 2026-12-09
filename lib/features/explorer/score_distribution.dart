import 'dart:math' as math;

import 'explorer_bundle.dart';

/// Nearest-rank empirical percentiles, never interpolated score outcomes.
int populationPercentile(List<OutcomeMass> mass, double p) {
  final n = mass.fold<int>(0, (sum, row) => sum + row.count);
  if (mass.isEmpty || n <= 0 || !p.isFinite || p < 0 || p > 1) {
    throw ArgumentError('Invalid percentile.');
  }
  final target = math.max(1, (p * n).ceil());
  var count = 0;
  for (final row in mass) {
    count += row.count;
    if (count >= target) return row.value;
  }
  return mass.last.value;
}

/// One counted population supplies the core, its complement, and the ladder.
/// Boundary ties stay together; the included count is not forced to 90%.
class ScoreDistribution {
  ScoreDistribution(Iterable<OutcomeMass> rows)
    : mass = List.unmodifiable(
        rows.where((row) => row.count > 0).toList()
          ..sort((a, b) => a.value.compareTo(b.value)),
      );
  final List<OutcomeMass> mass;
  late final int count = mass.fold(0, (sum, row) => sum + row.count);
  int? percentile(double p) =>
      count == 0 ? null : populationPercentile(mass, p);
  int? get coreLow => percentile(.05);
  int? get coreHigh => percentile(.95);
  int? get low => percentile(.1);
  int? get high => percentile(.9);
  int countWhere(bool Function(int) matches) =>
      mass.fold(0, (sum, row) => sum + (matches(row.value) ? row.count : 0));
  int get coreCount => countWhere((v) => v >= coreLow! && v <= coreHigh!);
  int get lowerTailCount => countWhere((v) => v < coreLow!);
  int get upperTailCount => countWhere((v) => v > coreHigh!);
  int get tailCount => lowerTailCount + upperTailCount;
  Map<int, int> get counts => {for (final row in mass) row.value: row.count};
}

/// The same wording is used on axes, percentile rungs, and question cards.
String scoreLabel(
  GameIdentity b,
  ExplorerMetric metric,
  int value, {
  bool short = false,
}) {
  if (metric == ExplorerMetric.total) {
    return '$value${short ? ' pts' : ' points'}';
  }
  if (value == 0) return short ? 'Tie' : 'a tie';
  final team = value < 0
      ? (short ? b.awayCode : b.away)
      : (short ? b.homeCode : b.home);
  return short ? '$team +${value.abs()}' : '$team by ${value.abs()}';
}
