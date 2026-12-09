import 'dart:math' as math;

import 'game_market_rows.dart';
import 'market_contract.dart';

/// One retained population supplies both the histogram and its integrated curve.
/// The opening quote remains a reference at its original line, never a price for
/// a threshold the reader has dragged to.
class MarketRailCurve {
  MarketRailCurve(this.anchor, {MarketDefinition? selected})
    : definition = selected?.ladderIdentity == anchor.definition.ladderIdentity
          ? selected!
          : anchor.definition;

  final GameMarketRow anchor;
  final MarketDefinition definition;
  List<int> get values => anchor.values;
  int get total => anchor.total;
  double get low => values.first.toDouble();
  double get high => values.last.toDouble();
  double get line => definition.line!;
  double get bookLine => anchor.definition.line!;
  double? get bookChance => anchor.priceChance;
  bool get moved => definition.identity != anchor.definition.identity;
  bool get above =>
      definition.comparator == MarketComparator.over ||
      definition.comparator == MarketComparator.atLeast;
  double get step =>
      definition.family == MarketFamily.player &&
          definition.species.endsWith('_YARDS')
      ? .5
      : 1;
  int get count => countAt(line);
  double get chance => chanceAt(line);
  double? get difference =>
      bookChance == null ? null : (chance - bookChance!) * 100;
  String get unit => definition.species.endsWith('_YARDS')
      ? 'YD'
      : definition.species == 'RECEPTIONS'
      ? 'REC'
      : 'PTS';

  static bool supports(MarketDefinition d) =>
      d.line != null &&
      d.species != 'ANYTIME_TD' &&
      d.species != 'OVERTIME' &&
      {
        MarketComparator.over,
        MarketComparator.under,
        MarketComparator.atLeast,
        MarketComparator.atMost,
      }.contains(d.comparator);

  /// Binary search preserves strict/inclusive comparisons and push settlement.
  int countAt(double threshold) {
    int bound(bool includeEqual) {
      var lo = 0, hi = values.length;
      while (lo < hi) {
        final mid = (lo + hi) ~/ 2;
        if (values[mid] < threshold ||
            (includeEqual && values[mid] == threshold)) {
          lo = mid + 1;
        } else {
          hi = mid;
        }
      }
      return lo;
    }

    final pushes = definition.settlement == MarketSettlement.pushAtLine;
    return switch (definition.comparator) {
      MarketComparator.over => values.length - bound(true),
      MarketComparator.atLeast => values.length - bound(pushes),
      MarketComparator.under => bound(false),
      MarketComparator.atMost => bound(!pushes),
      _ => anchor.count,
    };
  }

  double chanceAt(double threshold) =>
      total == 0 ? 0 : countAt(threshold) / total;
  double snap(double value) =>
      ((value / step).round() * step).clamp(low, high).toDouble();
  MarketDefinition at(double value) => definition.at(snap(value));

  /// A half-point book line is retained for reset, but subsequent game steps are
  /// whole points. A keyboard step always goes in the requested direction.
  double advance(int steps) {
    final units = line / step;
    final next = steps > 0 ? units.floor() + steps : units.ceil() + steps;
    return (next * step).clamp(low, high).toDouble();
  }

  /// Count each outcome once. The bins only aggregate display pixels; the curve,
  /// marker and caption always query the full population, not the binned data.
  List<int> histogram(int maximumBins) {
    final n = math.max(1, math.min(maximumBins, (high - low + 1).toInt()));
    final bins = List.filled(n, 0);
    for (final value in values) {
      final index = high == low
          ? 0
          : ((value - low) / (high - low) * n).floor().clamp(0, n - 1);
      bins[index]++;
    }
    return bins;
  }
}
