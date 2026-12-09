import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_controller.dart';
import '../explorer/score_distribution.dart';
import '../explorer/outcome_distribution_model.dart';

/// Exact empirical score percentiles from the population behind the selected
/// question. The sampled lines in the hero never supply these endpoints.
class FeaturedScoreRange {
  const FeaturedScoreRange({
    required this.metric,
    required this.mass,
    required this.filtered,
  });
  factory FeaturedScoreRange.fromController(ExplorerController controller) {
    final data = OutcomeDistributionData.fromController(controller);
    return FeaturedScoreRange(
      metric: data.metric,
      filtered: data.filtered,
      mass: data.selected.mass,
    );
  }
  final ExplorerMetric metric;
  final List<OutcomeMass> mass;
  final bool filtered;
  ScoreDistribution get distribution => ScoreDistribution(mass);
  int get count => distribution.count;
  int? get low => distribution.low;
  int? get high => distribution.high;

  String get valueLabel {
    if (low == null || high == null) return '—';
    String point(int value) => value < 0
        ? '−${-value}'
        : metric == ExplorerMetric.margin && value > 0
        ? '+$value'
        : '$value';
    return low == high ? point(low!) : '${point(low!)}–${point(high!)}';
  }
}

class FeaturedScoreRangeReadout extends StatelessWidget {
  const FeaturedScoreRangeReadout({
    super.key,
    required this.range,
    required this.bundle,
  });
  final FeaturedScoreRange range;
  final GameIdentity bundle;
  @override
  Widget build(BuildContext context) {
    final total = range.metric == ExplorerMetric.total;
    return Semantics(
      liveRegion: true,
      child: QColumn(
        key: const ValueKey('featured-score-range'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.tight,
        children: [
          Text(
            range.count == 0
                ? 'No matching scores to summarize'
                : range.filtered
                ? 'Middle 80% of matching games'
                : 'Middle 80% of saved games',
            style: context.qlType.bodyLarge,
          ),
          if (range.count > 0) ...[
            QWrap(
              gap: QSpace.snug,
              lineGap: QSpace.hair,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  range.valueLabel,
                  key: const ValueKey('featured-score-range-value'),
                  style: context.qlType.dataLarge,
                ),
                Text(
                  total ? 'combined points' : 'point margin',
                  style: context.qlType.body,
                ),
              ],
            ),
            Text(
              total
                  ? 'P10–P90 · final total'
                  : 'P10–P90 · ${bundle.homeCode} − ${bundle.awayCode}',
              style: context.qlType.data.copyWith(
                color: context.qlScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
