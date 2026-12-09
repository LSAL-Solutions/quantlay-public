import 'dart:math' as math;

import '../markets/market_contract.dart';
import '../markets/market_population.dart';
import '../markets/market_result.dart';
import 'explorer_bundle.dart';
import 'explorer_controller.dart';
import 'game_view.dart';
import 'recorded_path_population.dart';

class GameRailQuestion {
  const GameRailQuestion(
    this.id,
    this.label, {
    this.quick,
    this.definition,
    this.view,
    this.result,
  });
  final String id, label;
  final ExplorerQuestion? quick;
  final MarketDefinition? definition;
  final GameView? view;
  final MarketResult? result;
  bool matches(ExplorerBundle b, ExplorerPath p) =>
      id == 'overtime' ? p.overtime : b.matches(p, quick!);
  bool selected(ExplorerController c) {
    if (view != null) {
      return c.activeView?.id == view!.id &&
          c.market.applied?.contentKey == view!.query.contentKey;
    }
    if (c.activeView != null) return false;
    if (quick != null) return c.isQuickQuestion(quick!);
    return c.market.applied?.population == null &&
        c.market.applied?.clauses.length == 1 &&
        c.market.applied!.clauses.single.definition.identity ==
            definition!.identity;
  }

  int? count(ExplorerController c) => result != null
      ? result?.count
      : quick != null
      ? c.bundle!.countFor(quick!)
      : c.market.population?.paths.where((p) => p.overtime).length;

  /// The rail's questions: the spread and the total at the game's own
  /// lines, and neither where the game has no line for it.
  static List<GameRailQuestion> forGame(ExplorerBundle b) => [
    const GameRailQuestion('all', 'All games', quick: ExplorerQuestion.all),
    if ((
      b.marginClaim,
      MarketDefinition.forQuestion(b, ExplorerQuestion.homeBySeven),
    ) case ((final side, final by)?, final d?))
      GameRailQuestion(
        'homeBySeven',
        '$side by $by or more',
        quick: ExplorerQuestion.homeBySeven,
        definition: d,
      ),
    if (MarketDefinition.forQuestion(b, ExplorerQuestion.over) case final d?)
      GameRailQuestion(
        'over',
        b.questionLabel(ExplorerQuestion.over),
        quick: ExplorerQuestion.over,
        definition: d,
      ),
    GameRailQuestion(
      'awayWin',
      '${b.away} wins',
      quick: ExplorerQuestion.awayWin,
      definition: MarketDefinition.forQuestion(b, ExplorerQuestion.awayWin)!,
    ),
    GameRailQuestion(
      'overtime',
      'Overtime',
      definition: MarketDefinition(
        gameId: b.member.gameId,
        family: MarketFamily.total,
        period: MarketPeriod.fullGame,
        entity: 'G',
        subject: 'Game',
        species: 'OVERTIME',
        comparator: MarketComparator.atLeast,
        line: 1,
      ),
    ),
  ];
}

typedef _OutcomeKey = (
  Object?,
  Object?,
  Object?,
  Object?,
  ExplorerQuestion,
  String?,
  ExplorerQuestion?,
  String?,
  String?,
  Object?,
  int,
);

/// Every zone reads the same saved state. The drawing uses the display sample;
/// the marginal and all counts use complete retained outcomes, never that sample.
class GameOutcomeData {
  /// The reading for this controller state, kept across rebuilds: the same
  /// object comes back until the forecast, the applied market, the question,
  /// the game's lines or the preview changes, so a painter holding it can
  /// skip its repaint and no build walks the population again.
  static GameOutcomeData of(ExplorerController c, {GameRailQuestion? preview}) {
    final m = c.market;
    final key = (
      c.bundle,
      m.population,
      m.applied,
      m.result,
      c.question,
      preview?.id,
      preview?.quick,
      preview?.definition?.identity,
      preview?.view?.query.contentKey,
      preview?.result,
      GameLines.revision.value,
    );
    final entries = _memo[c] ??= [];
    for (final entry in entries) {
      if (entry.$1 == key) return entry.$2;
    }
    final data = GameOutcomeData(c, preview: preview);
    entries.add((key, data));
    if (entries.length > 4) entries.removeAt(0);
    return data;
  }

  static final _memo = Expando<List<(_OutcomeKey, GameOutcomeData)>>(
    'GameOutcomeData',
  );

  GameOutcomeData(this.controller, {this.preview}) {
    final population = controller.market.population;
    final matching = (preview?.result ?? controller.market.result)?.matching
        .toSet();
    bool selected(ExplorerPath p) => preview != null
        ? preview!.result != null
              ? matching!.contains(p.ordinal)
              : preview!.matches(bundle, p)
        : controller.market.hasApplied
        ? matching!.contains(p.ordinal)
        : bundle.matches(p, controller.question);
    shown = [
      for (final p in bundle.paths)
        if (selected(p)) p.ordinal,
    ];
    if (population != null) {
      final quick = preview?.quick ?? controller.question;
      final definition =
          preview?.definition ?? MarketDefinition.forQuestion(bundle, quick);
      final result =
          preview?.result ??
          (preview == null && controller.market.hasApplied
              ? controller.market.result!
              : MarketResult.evaluate(
                  population,
                  MarketQuery(
                    snapshotKey: bundle.snapshotKey,
                    revision: 0,
                    clauses: definition == null
                        ? []
                        : [
                            MarketClause(
                              id: 'game-field',
                              definition: definition,
                            ),
                          ],
                  ),
                ));
      selectedPaths.addAll(result.matching.map((i) => population.paths[i]));
      selectedMass = [
        for (final row in result.packet['marginCounts'] as List)
          OutcomeMass(row[0] as int, row[1] as int),
      ];
    } else if (all) {
      selectedMass = bundle.distributions[ExplorerMetric.margin]!;
    }
  }
  final ExplorerController controller;
  final GameRailQuestion? preview;
  ExplorerBundle get bundle => controller.bundle!;
  bool get all =>
      preview != null ? preview!.id == 'all' : !controller.hasFilter;
  late final (double, double) domain = RecordedPathPopulation.of(
    controller.market.population?.paths ?? bundle.paths,
    ExplorerMetric.margin,
  ).domain;
  List<OutcomeMass> get fullMass =>
      bundle.distributions[ExplorerMetric.margin]!;
  late final List<int> shown;
  List<OutcomeMass>? selectedMass;
  final List<ExplorerPath> selectedPaths = [];

  /// The typical margin line of the selected games, station by station:
  /// computed once per reading, so the comparison painter only draws.
  /// Empty when nothing is selected.
  late final List<double> selectedMedians = stationMedians(selectedPaths);

  /// The whole population's typical line, kept with the population.
  static List<double> baselineMedians(MarketPopulation population) =>
      _baselines[population] ??= stationMedians(population.paths);
  static final _baselines = Expando<List<double>>('baselineMedians');

  static List<double> stationMedians(List<ExplorerPath> rows) => rows.isEmpty
      ? const []
      : [
          0.0,
          for (var i = 0; i < 5; i++)
            _median([for (final p in rows) p.margin[i]]),
        ];
  static double _median(List<int> values) {
    values.sort();
    return (values[(values.length - 1) ~/ 2] + values[values.length ~/ 2]) / 2;
  }

  /// Final-margin densities on shared bins, each normalised by its own
  /// count, never its peak: the shape painter's inputs, binned once.
  static const shapeBins = 48;
  late final (double, double) massRange = (
    fullMass.map((m) => m.value).reduce(math.min).toDouble(),
    fullMass.map((m) => m.value).reduce(math.max).toDouble(),
  );
  late final List<double> fullDensity = density(fullMass);
  late final List<double> selectedDensity = density(
    selectedMass ?? const <OutcomeMass>[],
  );
  List<double> density(List<OutcomeMass> mass) {
    final (low, high) = massRange;
    final bins = List.filled(shapeBins, 0.0);
    final count = mass.fold<int>(0, (n, m) => n + m.count);
    if (count == 0) return bins;
    for (final m in mass) {
      bins[((m.value - low) / math.max(1, high - low) * shapeBins)
              .floor()
              .clamp(0, shapeBins - 1)] +=
          m.count / count;
    }
    return bins;
  }

  double? get threshold {
    final q =
        preview?.quick ??
        (controller.market.hasApplied ? null : controller.question);
    // The spread at the game's own line, where an applied spread would sit.
    if (q == ExplorerQuestion.homeBySeven) {
      return bundle.lines.margin?.homeMargin;
    }
    if (q == ExplorerQuestion.awayWin || q == ExplorerQuestion.homeWin) {
      return 0;
    }
    if (preview != null && preview!.view == null) return null;
    final defs = (preview?.view?.query ?? controller.market.applied)?.clauses
        .map((c) => c.definition)
        .where(
          (d) =>
              d.period == MarketPeriod.fullGame &&
              (d.species == 'SPREAD' || d.species == 'MONEYLINE'),
        );
    if (defs == null || defs.length != 1) return null;
    final d = defs.single;
    return (d.line ?? 0) * (d.entity == 'A' ? -1 : 1);
  }
}

MarketQuery combinedRailQuery(
  ExplorerBundle b,
  List<GameRailQuestion> questions,
) => MarketQuery(
  snapshotKey: b.snapshotKey,
  revision: 0,
  clauses: [
    for (final q in questions)
      MarketClause(id: 'rail-${q.id}', definition: q.definition!),
  ],
);
MarketResult? combinedRailResult(
  ExplorerController c,
  List<GameRailQuestion> questions,
) => questions.length != 2 || c.market.population == null
    ? null
    : MarketResult.evaluate(
        c.market.population!,
        combinedRailQuery(c.bundle!, questions),
      );
