import '../published_week/game_card_read.dart';
import '../markets/market_contract.dart';
import 'explorer_bundle.dart';
import 'explorer_controller.dart';
import 'score_distribution.dart';

class OutcomeDistributionData {
  OutcomeDistributionData.fromController(
    ExplorerController controller, {
    ExplorerQuestion? question,
  }) : bundle = controller.cardIdentity! {
    read = GameCardRead(bundle);
    if (read.partial != null) {
      final q = question ?? controller.question;
      metric = read.metricFor(q);
      baseline = ScoreDistribution(const []);
      selected = baseline;
      filtered = q != ExplorerQuestion.all;
      label = read.questionLabel(q);
      threshold = bundle.questionLine(q);
      return;
    }
    final uniform = read.uniform!;
    final q = question ?? controller.question;
    final result = controller.market.hasApplied
        ? controller.market.result
        : null;
    metric = result == null ? uniform.metricFor(q) : controller.metric;
    baseline = ScoreDistribution(uniform.distributions[metric]!);
    filtered = result != null || q != ExplorerQuestion.all;
    label = result == null
        ? uniform.questionLabel(q)
        : controller.questionLabel;
    if (result == null) {
      final at = uniform.lines;
      selected = ScoreDistribution(
        baseline.mass.where((row) => uniform.valueMatches(row.value, q, at)),
      );
      threshold = uniform.questionLine(q);
    } else {
      final counts = <int, int>{};
      for (final i in result.matching) {
        final v = result.population.paths[i].values(metric).last;
        counts[v] = (counts[v] ?? 0) + 1;
      }
      selected = ScoreDistribution([
        for (final entry in counts.entries) OutcomeMass(entry.key, entry.value),
      ]);
      final d = result.query.clauses.length == 1
          ? result.query.clauses.single.definition
          : null;
      threshold =
          d != null &&
              d.period == MarketPeriod.fullGame &&
              ((metric == ExplorerMetric.total && d.species == 'TOTAL') ||
                  (metric == ExplorerMetric.margin &&
                      {'SPREAD', 'MONEYLINE'}.contains(d.species)))
          ? d.entity == 'A'
                ? -(d.line ?? 0)
                : d.line ?? 0
          : null;
    }
  }
  final GameIdentity bundle;
  late final GameCardRead read;
  bool get exact => read.partial == null;
  int get populationCount => read.populationCount;
  bool get hasCore => baseline.coreLow != null && baseline.coreHigh != null;
  (int, int) get domain =>
      hasCore ? (baseline.coreLow!, baseline.coreHigh!) : (0, 1);
  String populationLabel(int count) =>
      exact ? grouped(count) : grouped(populationCount);
  String countLabel(int count) => exact ? grouped(count) : '—';
  String get fullRangeLow =>
      baseline.mass.isEmpty ? '—' : point(baseline.mass.first.value);
  String get fullRangeHigh =>
      baseline.mass.isEmpty ? '—' : point(baseline.mass.last.value);
  late final ExplorerMetric metric;
  late final ScoreDistribution baseline, selected;
  late final bool filtered;
  late final String label;
  late final double? threshold;
  String get title => metric == ExplorerMetric.total
      ? 'Final total distribution'
      : 'Final margin distribution';
  String point(int? value, {bool short = false}) =>
      value == null ? '—' : scoreLabel(bundle, metric, value, short: short);
  String get coreFinding {
    if (!hasCore) return '—';
    final lo = baseline.coreLow!, hi = baseline.coreHigh!;
    if (lo == hi) return 'The central range lands at ${point(lo)}.';
    return metric == ExplorerMetric.total
        ? 'Most games finish between $lo and $hi combined points.'
        : 'Most games finish between ${point(lo)} and ${point(hi)}.';
  }

  DistributionQuestion questionFor({
    required String id,
    required MarketComparator comparator,
    required int value,
    String? title,
    String entity = 'H',
  }) {
    final total = metric == ExplorerMetric.total;
    final d = MarketDefinition(
      gameId: bundle.member.gameId,
      family: total ? MarketFamily.total : MarketFamily.spread,
      period: MarketPeriod.fullGame,
      entity: total ? 'G' : entity,
      subject: total
          ? 'Game'
          : entity == 'A'
          ? bundle.away
          : bundle.home,
      species: total ? 'TOTAL' : 'SPREAD',
      comparator: comparator,
      line: value.toDouble(),
    );
    return DistributionQuestion(
      id: id,
      label:
          title ??
          (total
              ? 'Exactly $value combined points'
              : value == 0
              ? 'Game ends tied'
              : '${point(value)} exactly'),
      count: baseline.countWhere((v) => d.matches(entity == 'A' ? -v : v)),
      readout: exact ? null : '—',
      definition: d,
    );
  }

  List<DistributionQuestion> get tails {
    if (!hasCore) return const [];
    final lo = baseline.coreLow!, hi = baseline.coreHigh!;
    final total = metric == ExplorerMetric.total;
    return [
      if (!total && lo <= 0)
        questionFor(
          id: 'lower-tail',
          comparator: MarketComparator.atLeast,
          value: 1 - lo,
          entity: 'A',
          title: '${bundle.away} by ${1 - lo} or more',
        )
      else
        questionFor(
          id: 'lower-tail',
          comparator: MarketComparator.under,
          value: lo,
          title: total
              ? 'Fewer than $lo combined points'
              : 'Below ${point(lo)}',
        ),
      if (!total && hi >= 0)
        questionFor(
          id: 'upper-tail',
          comparator: MarketComparator.atLeast,
          value: hi + 1,
          title: '${bundle.home} by ${hi + 1} or more',
        )
      else
        questionFor(
          id: 'upper-tail',
          comparator: MarketComparator.over,
          value: hi,
          title: total ? 'More than $hi combined points' : 'Above ${point(hi)}',
        ),
    ];
  }

  List<DistributionQuestion> get extremes => metric == ExplorerMetric.total
      ? const []
      : [
          questionFor(
            id: 'away-blowout',
            comparator: MarketComparator.atLeast,
            value: 45,
            entity: 'A',
            title: '${bundle.away} by 45 or more',
          ),
          questionFor(
            id: 'home-blowout',
            comparator: MarketComparator.atLeast,
            value: 45,
            title: '${bundle.home} by 45 or more',
          ),
          questionFor(id: 'tie', comparator: MarketComparator.equals, value: 0),
        ];
}

class DistributionQuestion {
  const DistributionQuestion({
    required this.id,
    required this.label,
    required this.count,
    required this.definition,
    this.readout,
  });
  final String id, label;
  final String? readout;
  final int count;
  final MarketDefinition definition;
  bool isSelected(ExplorerController c) =>
      c.market.hasApplied &&
      c.market.applied!.clauses.length == 1 &&
      c.market.applied!.clauses.single.definition.identity ==
          definition.identity;

  /// These replace the current question. Never infer joint paths from marginals,
  /// and never overwrite a newer question or game while the asset is loading.
  Future<bool> apply(ExplorerController c) async {
    final snapshot = c.bundle?.snapshotKey;
    final question = c.question;
    final revision = c.market.applied?.revision;
    if (c.bundle?.member.gameId != definition.gameId) return false;
    await c.market.load();
    if (c.bundle?.snapshotKey != snapshot ||
        c.question != question ||
        c.market.applied?.revision != revision ||
        c.market.population == null) {
      return false;
    }
    c.market.replaceDraft([
      MarketClause(id: 'distribution-$id', definition: definition),
    ]);
    return c.market.applyAsync();
  }
}
