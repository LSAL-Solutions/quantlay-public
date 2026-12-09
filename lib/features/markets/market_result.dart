import '../calculations/forecast_calculator.dart';
import '../calculations/forecast_kernel.dart';
import '../../platform/performance_trace.dart';
import 'market_contract.dart';
import 'market_population.dart';

class MarketResult {
  MarketResult._({
    required this.population,
    required this.query,
    required this.eligible,
    required this.matching,
    required this.settlements,
    required this.packet,
  });
  final MarketPopulation population;
  final MarketQuery query;
  final List<int> eligible, matching;
  final Map<MarketOutcome, int> settlements;
  final Map<String, dynamic> packet;
  int get count => matching.length;
  int get denominator => eligible.length;
  double? get chance => denominator == 0 ? null : count / denominator;
  int get unknown => settlements[MarketOutcome.unknown] ?? 0;
  int get voided => settlements[MarketOutcome.voided] ?? 0;
  int get pushes => settlements[MarketOutcome.push] ?? 0;
  String get basis => 'Exact uniform retained frequency · fixed personnel';
  String? get limitation => denominator == 0
      ? 'No eligible games have all the required measurements.'
      : count == 0
      ? contradiction ?? 'No retained games match this view. A zero sample count does not establish impossibility.'
      : unknown > 0 || voided > 0
      ? 'The chance is scoped to $denominator eligible games; $unknown unknown and $voided void games are excluded.'
      : null;
  String? get contradiction {
    if (query.join != MarketJoin.all) return null;
    for (var a = 0; a < query.clauses.length; a++) {
      final first = query.clauses[a].definition;
      for (final second in query.clauses.skip(a + 1).map((c) => c.definition)) {
        if (first.measureKey != second.measureKey ||
            first.period != second.period ||
            first.line == null ||
            second.line == null) {
          continue;
        }
        final low =
            [
              first.line!,
              second.line!,
            ].reduce((a, b) => a < b ? a : b).floor() -
            1;
        final high =
            [first.line!, second.line!].reduce((a, b) => a > b ? a : b).ceil() +
            1;
        // Scores and stored player measures have integer support. Only a
        // logically empty intersection is called contradictory.
        final candidates = {
          low,
          high,
          first.line!.floor(),
          first.line!.ceil(),
          second.line!.floor(),
          second.line!.ceil(),
          first.line!.floor() + 1,
          first.line!.ceil() - 1,
          second.line!.floor() + 1,
          second.line!.ceil() - 1,
        };
        if (!candidates.any(
          (v) =>
              first.evaluate(v) == MarketOutcome.win &&
              second.evaluate(v) == MarketOutcome.win,
        )) {
          return 'These conditions conflict: ${first.label} AND ${second.label}. No integer outcome can satisfy both.';
        }
      }
    }
    return null;
  }

  static MarketResult evaluate(
    MarketPopulation population,
    MarketQuery query, {
    Set<int>? cohort,
  }) => traceSync(
    'market.evaluate',
    () => _evaluate(population, query, cohort),
    identity: query.contentKey,
    rows: population.paths.length,
  );
  static Map<String, dynamic> wireDefinition(MarketDefinition d) => {
    'species': d.species,
    'entity': d.entity,
    'period': d.period.name,
    'line': d.line,
    'comparator': d.comparator.name,
    'settlement': d.settlement.name,
  };
  static Map<String, dynamic> wireQuery(MarketQuery q) => {
    'join': q.join.name,
    'clauses': [for (final c in q.clauses) wireDefinition(c.definition)],
    if (q.population != null) 'parent': wireQuery(q.population!),
  };
  static final _rows = Expando<Map<String, MarketResult>>();

  /// Lets go of the results kept for [p]; the next ask evaluates anew.
  static void forget(MarketPopulation p) => _rows[p] = null;
  static final _pending = Expando<Map<String, Future<MarketResult>>>();
  static void validate(
    MarketPopulation population,
    MarketQuery query,
    Set<int>? cohort,
  ) {
    if (cohort != null &&
        cohort.any((i) => i < 0 || i >= population.paths.length)) {
      throw const FormatException('Cohort contains unknown world identities.');
    }
    if (query.snapshotKey != population.bundle.snapshotKey) {
      throw const FormatException('Query belongs to a different forecast.');
    }
    if (query.population != null) {
      validate(population, query.population!, cohort);
    }
    for (final clause in query.clauses) {
      final reason = population.unavailable(clause.definition);
      if (reason != null) throw FormatException(reason);
      if (clause.offer != null &&
          (clause.offer!.definition.identity != clause.definition.identity ||
              (clause.quote != null &&
                  (clause.quote!.offerId != clause.offer!.id ||
                      clause.quote!.source != clause.offer!.source)))) {
        throw const FormatException(
          'Selected quote does not match the exact offered event.',
        );
      }
    }
  }

  /// The expensive miss runs in one persistent worker. Cache hits, labels and
  /// rendering stay local. Old request completions never commit controller state.
  /// Prime the visible rail in one trip rather than making one browser turn
  /// for each chip. Every answer still has its own exact query cache key.
  static Future<void> prepareBatch(
    MarketPopulation p,
    List<MarketQuery> queries,
  ) async {
    final requests = <Map<String, dynamic>>[];
    for (final q in queries) {
      validate(p, q, null);
      requests.add({
        'query': wireQuery(q),
        'measures': [
          wireDefinition(
            q.clauses.lastOrNull?.definition ??
                MarketDefinition.totalMeasure(p.bundle),
          ),
          wireDefinition(MarketDefinition.marginMeasure(p.bundle)),
        ],
      });
    }
    List<Map<String, dynamic>> results;
    try {
      final reply = await ForecastCalculator.shared.calculate(
        p.calculationKey,
        p.columns,
        const {},
        batch: requests,
      );
      results = (reply['results'] as List).cast<Map<String, dynamic>>();
    } catch (_) {
      results = requests.map(p.calculations.calculate).toList();
    }
    for (final result in results) {
      p.calculations.remember(result);
    }
  }

  static Future<MarketResult> prepare(
    MarketPopulation population,
    MarketQuery query, {
    Set<int>? cohort,
  }) async {
    validate(population, query, cohort);
    final wire = wireQuery(query), ids = cohort?.toList()?..sort();
    final key = ForecastDataset.queryKey(wire, ids);
    final target =
        query.clauses.lastOrNull?.definition ??
        MarketDefinition.totalMeasure(population.bundle);
    final measure = wireDefinition(target);
    final margin = wireDefinition(
      MarketDefinition.marginMeasure(population.bundle),
    );
    final cached = population.calculations.cached(wire, ids);
    if (cached != null &&
        (cached['distributions'] as Map).containsKey(
          ForecastDataset.measureKey(measure),
        ) &&
        (cached['distributions'] as Map).containsKey(
          ForecastDataset.measureKey(margin),
        )) {
      return evaluate(population, query, cohort: cohort);
    }
    final pending = _pending[population] ??= {};
    final running = pending[key];
    if (running != null) {
      await running;
      return evaluate(population, query, cohort: cohort);
    }
    final work = () async {
      final request = <String, dynamic>{
        'query': wire,
        'cohort': ?ids,
        'measures': [measure, margin],
      };
      Map<String, dynamic> packet;
      try {
        packet = await ForecastCalculator.shared.calculate(
          population.calculationKey,
          population.columns,
          request,
        );
      } catch (_) {
        // A blocked/unsupported worker keeps the same exact calculation and
        // mounted page. It cannot substitute sample odds or trigger a reload.
        packet = population.calculations.calculate(request);
      }
      population.calculations.remember(packet);
      _rows[population]?.remove(key);
      return evaluate(population, query, cohort: cohort);
    }();
    pending[key] = work;
    try {
      return await work;
    } finally {
      pending.remove(key);
    }
  }

  static MarketResult _evaluate(
    MarketPopulation population,
    MarketQuery query,
    Set<int>? cohort,
  ) {
    validate(population, query, cohort);
    final wire = wireQuery(query), ids = cohort?.toList()?..sort();
    final key = ForecastDataset.queryKey(wire, ids);
    final cache = _rows[population] ??= {};
    final previous = cache[key];
    if (previous != null) {
      return MarketResult._(
        population: population,
        query: query,
        eligible: previous.eligible,
        matching: previous.matching,
        settlements: previous.settlements,
        packet: previous.packet,
      );
    }
    final packet = population.calculations.evaluate(wire, ids);
    final counts = (packet['settlements'] as List).cast<int>();
    final result = MarketResult._(
      population: population,
      query: query,
      packet: packet,
      eligible: List.unmodifiable(
        ForecastDataset.unpack(
          packet['eligible'] as String,
          population.paths.length,
        ),
      ),
      matching: List.unmodifiable(
        ForecastDataset.unpack(
          packet['matching'] as String,
          population.paths.length,
        ),
      ),
      settlements: Map.unmodifiable({
        for (final s in MarketOutcome.values) s: counts[s.index],
      }),
    );
    cache[key] = result;
    while (cache.length > 64) {
      cache.remove(cache.keys.first);
    }
    return result;
  }

  /// Replaces only this row. The denominator stays the full eligible forecast,
  /// never the selected display sample or a product of marginal chances.
  MarketResult alternative(String clauseId, MarketDefinition definition) =>
      evaluate(
        population,
        MarketQuery(
          snapshotKey: query.snapshotKey,
          revision: query.revision,
          join: query.join,
          population: query.population,
          clauses: [
            for (final clause in query.clauses)
              if (clause.id == clauseId)
                MarketClause(id: clause.id, definition: definition)
              else
                clause,
          ],
        ),
      );
}

class MarketBin {
  const MarketBin(this.lower, this.upper, this.all, this.matching);
  final int lower, upper, all, matching;
}

class MarketDistribution {
  MarketDistribution._(
    this.definition,
    this.bins,
    this.allCount,
    this.matchingCount,
    this.width,
  );
  final MarketDefinition definition;
  final List<MarketBin> bins;
  final int allCount, matchingCount, width;
  factory MarketDistribution.fromResult(
    MarketResult result,
    MarketDefinition measure,
  ) => traceSync(
    'market.distribution',
    () => MarketDistribution._compute(result, measure),
    identity: result.query.contentKey,
    rows: result.population.paths.length,
  );
  factory MarketDistribution._compute(
    MarketResult result,
    MarketDefinition measure,
  ) {
    final d = MarketResult.wireDefinition(measure);
    final distributions =
        result.packet['distributions'] as Map<String, dynamic>;
    final raw = distributions.putIfAbsent(
      ForecastDataset.measureKey(d),
      () => result.population.calculations.distribution(result.packet, d),
    ) as Map<String, dynamic>;
    final bins = [
      for (final b in raw['bins'] as List)
        MarketBin(b[0] as int, b[1] as int, b[2] as int, b[3] as int),
    ];
    return MarketDistribution._(
      measure,
      bins,
      bins.fold(0, (a, b) => a + b.all),
      bins.fold(0, (a, b) => a + b.matching),
      raw['width'] as int,
    );
  }
}

/// Exact empirical thresholds. The curve's denominator is the full eligible
/// question, while every other applied condition is held fixed on shared rows.
class MarketThresholdSeries {
  MarketThresholdSeries(MarketResult result, MarketClause clause)
    : definition = clause.definition,
      denominator = result.denominator {
    final others = MarketResult.evaluate(
      result.population,
      MarketQuery(
        snapshotKey: result.query.snapshotKey,
        revision: result.query.revision,
        clauses: result.query.clauses.where((c) => c.id != clause.id).toList(),
      ),
    );
    final eligible = result.eligible.toSet();
    values = [
      for (final i in others.matching.where(eligible.contains))
        if (result.population.value(definition, i) case final int v) v,
    ];
    final all = [
      for (final i in result.eligible)
        if (result.population.value(definition, i) case final int v) v,
    ]..sort();
    thresholds = all.isEmpty
        ? []
        : [for (var v = all.first - 1; v <= all.last + 1; v++) v.toDouble()];
  }
  final MarketDefinition definition;
  final int denominator;
  late final List<int> values;
  late final List<double> thresholds;
  bool get stepBefore => {
    MarketComparator.atLeast,
    MarketComparator.under,
  }.contains(definition.comparator);
  double? chanceAt(double threshold) => denominator == 0
      ? null
      : values
                .where(
                  (v) =>
                      definition.at(threshold).evaluate(v) == MarketOutcome.win,
                )
                .length /
            denominator;
}
