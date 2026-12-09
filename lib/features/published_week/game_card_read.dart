import 'dart:math' as math;

import '../explorer/explorer_bundle.dart';
import '../explorer/score_distribution.dart';

/// Data adapter for the existing card: a saved full population's counts, labels and distributions.
class GameCardRead {
  GameCardRead(this.identity);
  final GameIdentity identity;
  ExplorerBundle? get uniform =>
      identity is ExplorerBundle ? identity as ExplorerBundle : null;
  int get populationCount => uniform!.populationCount;
  String get digest => identity.member.digest;
  List<ExplorerPath> get paths => uniform?.paths ?? const [];
  /// The card's short labels, at the game's own lines: "Over 42.5", "KC by
  /// 3+". A question the game has no line for is not offered; its label
  /// names the family alone.
  String questionLabel(ExplorerQuestion q) => switch (q) {
    ExplorerQuestion.all => 'All games',
    ExplorerQuestion.awayWin => '${identity.awayCode} wins',
    ExplorerQuestion.homeWin => '${identity.homeCode} wins',
    ExplorerQuestion.homeBySeven => switch (identity.marginClaim) {
      (final side, final by)? => '$side by $by+',
      null => 'Spread',
    },
    ExplorerQuestion.over => switch (identity.lines.total) {
      final t? => 'Over ${t.number}',
      null => 'Total',
    },
  };
  ExplorerMetric metricFor(ExplorerQuestion q) =>
      q == ExplorerQuestion.over ? ExplorerMetric.total : ExplorerMetric.margin;
  bool matches(ExplorerPath p, ExplorerQuestion q) =>
      identity.finalMeets(q, margin: p.margin.last, total: p.total.last);
  String percent(ExplorerQuestion q) =>
      '${(uniform!.countFor(q) * 100 / populationCount).toStringAsFixed(1)}%';
  String count(ExplorerQuestion q) => grouped(uniform!.countFor(q));

  num get away => uniform!.countFor(ExplorerQuestion.awayWin);
  num get home => uniform!.countFor(ExplorerQuestion.homeWin);
  num get ties => populationCount - away - home;
  num get unresolved => 0;
  String get tiePercent => '${(ties * 100 / populationCount).toStringAsFixed(1)}%';

  List<(int, double)> mass(ExplorerMetric metric) => [
    for (final m in uniform!.distributions[metric]!)
      (m.value, m.count / populationCount),
  ];

  int? percentile(ExplorerMetric metric, double p) =>
      populationPercentile(uniform!.distributions[metric]!, p);

  (double, double) get marginDomain {
    final totals = mass(ExplorerMetric.total);
    final bound = totals.isEmpty ? 1.0 : math.max(1, totals.last.$1).toDouble();
    return (-bound, bound);
  }
}
