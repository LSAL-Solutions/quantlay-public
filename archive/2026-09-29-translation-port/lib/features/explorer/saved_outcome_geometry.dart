import 'dart:math' as math;

import '../published_week/partial_card_summary.dart';

/// Geometry for the deployed Games chart, read from a partial saved source.
/// Ranges use recorded margins, not total scores mirrored about zero. Drawing
/// support never changes the original-world weights or invents a population.
class SavedOutcomeGeometry {
  SavedOutcomeGeometry._(this.summary) {
    var low = 0.0, high = 0.0;
    double? finalLow, finalHigh;
    for (final row in summary.finalScoreMass ?? const []) {
      final margin = ((row[1] as int) - (row[0] as int)).toDouble();
      finalLow = finalLow == null ? margin : math.min(finalLow, margin);
      finalHigh = finalHigh == null ? margin : math.max(finalHigh, margin);
      low = math.min(low, margin);
      high = math.max(high, margin);
    }
    // The same original chart rule includes intermediate recorded extremes,
    // so a path returning toward zero at the final is not clipped.
    for (final path in summary.paths) {
      for (final margin in path.margin) {
        low = math.min(low, margin.toDouble());
        high = math.max(high, margin.toDouble());
      }
    }
    domain = low == high ? (low - 1, high + 1) : (low, high);
    massRange = (finalLow ?? domain.$1, finalHigh ?? domain.$2);
  }
  static final _cache = Expando<SavedOutcomeGeometry>();
  factory SavedOutcomeGeometry.of(PartialCardSummary summary) =>
      _cache[summary] ??= SavedOutcomeGeometry._(summary);
  final PartialCardSummary summary;
  late final (double, double) domain, massRange;

  /// Original mass in the deployed chart's bins. No survivor normalization.
  List<double> density(int bins, {bool Function(int away, int home)? matches}) {
    final result = List.filled(bins, 0.0);
    final (low, high) = massRange;
    for (final row in summary.finalScoreMass ?? const []) {
      final away = row[0] as int, home = row[1] as int;
      if (matches != null && !matches(away, home)) continue;
      final bin = ((home - away - low) / math.max(1, high - low) * bins)
          .floor().clamp(0, bins - 1);
      result[bin] += (row[2] as num).toDouble();
    }
    return result;
  }
}
