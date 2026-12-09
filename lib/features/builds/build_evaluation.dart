import '../markets/market_contract.dart';
import '../markets/market_population.dart';
import '../markets/market_result.dart';
import 'research_build.dart';

class BuildProgression {
  const BuildProgression(this.label, this.count);
  final String label;
  final int count;
}

/// Orchestration of the existing exact retained-population evaluator. It does
/// not infer dependencies, fit weights, or join player summaries onto worlds.
class BuildEvaluation {
  BuildEvaluation({
    required this.buildId,
    required this.revision,
    required this.evaluatedAt,
    required this.definition,
    this.result,
    this.joint,
    this.reason,
    this.steps = const [],
    this.notes = const [],
    this.perGame = const {},
  });
  final ResearchBuild definition;
  final String buildId;
  final int revision;
  final DateTime evaluatedAt;
  final MarketResult? result, joint;
  final String? reason;
  final List<BuildProgression> steps;
  final List<String> notes;
  final Map<String, BuildEvaluation> perGame;
  Map<String, dynamic> summary() => {
    'definition': {...definition.toJson()}..remove('evaluation'),
    'buildId': buildId,
    'revision': revision,
    'evaluatedAt': evaluatedAt.toIso8601String(),
    'count': result?.count,
    'denominator': result?.denominator,
    'chance': result?.chance,
    'reason': reason,
    'basis': result?.basis,
    'snapshot': result?.query.snapshotKey,
    'source': result?.population.sourceSha256,
    'notes': notes,
    'steps': steps.map((s) => {'label': s.label, 'count': s.count}).toList(),
    'perGame': perGame.map((k, v) => MapEntry(k, v.summary())),
  };

  static BuildEvaluation evaluate(
    ResearchBuild b,
    Map<String, MarketPopulation> populations,
  ) {
    BuildEvaluation unavailable(
      String reason, {
      Map<String, BuildEvaluation> perGame = const {},
    }) => BuildEvaluation(
      definition: b,
      buildId: b.id,
      revision: b.revision,
      evaluatedAt: DateTime.now().toUtc(),
      reason: reason,
      perGame: perGame,
    );
    if (b.outcomes.isEmpty) {
      return unavailable('Add an outcome to evaluate this build.');
    }
    final snapshots = b.clauses.map((c) => c.snapshot.key).toSet();
    if (snapshots.length != 1) {
      return unavailable(
        'Combined probability unavailable. These forecasts do not share verified joint world identities.',
        perGame: {
          for (final key in snapshots)
            key: evaluate(
              b.copy(
                clauses: b.clauses.where((c) => c.snapshot.key == key).toList(),
                edited: false,
              ),
              populations,
            ),
        },
      );
    }
    final p = populations[snapshots.single];
    if (p == null) {
      return unavailable(
        'This saved forecast is unavailable. Your build has been kept.',
      );
    }
    for (final c in b.clauses) {
      final error = p.unavailable(c.definition);
      if (error != null) return unavailable(error);
    }
    MarketQuery query(List<BuildClause> clauses) => MarketQuery(
      snapshotKey: p.bundle.snapshotKey,
      revision: b.revision,
      clauses: clauses.map((c) => c.market).toList(),
    );
    final joint = MarketResult.evaluate(p, query(b.clauses));
    // Establish complete-case eligibility for ALL required measurements before
    // applying success predicates. Unknown target data cannot shrink a cohort
    // after it has succeeded. Every step uses this same eligible universe.
    final given = MarketResult.evaluate(
      p,
      query(b.given),
      cohort: joint.eligible.toSet(),
    );
    final cohort = given.matching.toSet();
    final result = MarketResult.evaluate(p, query(b.outcomes), cohort: cohort);
    final steps = <BuildProgression>[
      BuildProgression(
        b.given.isEmpty
            ? 'All eligible worlds'
            : 'Worlds meeting the given conditions',
        cohort.length,
      ),
    ];
    for (var i = 0; i < b.outcomes.length; i++) {
      final step = MarketResult.evaluate(
        p,
        query(b.outcomes.take(i + 1).toList()),
        cohort: cohort,
      );
      steps.add(
        BuildProgression(
          '${i == 0 ? 'Matching' : 'Then also'}: ${b.outcomes[i].definition.label}',
          step.count,
        ),
      );
    }
    final notes = <String>[
      if (joint.unknown > 0 || joint.voided > 0)
        'Restricted to ${joint.denominator} worlds with every required measurement. ${joint.unknown} unknown and ${joint.voided} void worlds excluded before filtering.',
      if (b.given.isNotEmpty && cohort.isEmpty) 'No eligible worlds meet the given conditions. Conditional chance is undefined.',
      if (joint.contradiction != null) joint.contradiction!,
      if (result.count == 0 &&
          result.denominator > 0 &&
          joint.contradiction == null)
        'No retained worlds match. This does not establish impossibility.',
      if (result.pushes > 0)
        '${result.pushes} pushes are included in the denominator, separately from wins and losses.',
      ...redundancies(b.clauses),
    ];
    return BuildEvaluation(
      definition: b,
      buildId: b.id,
      revision: b.revision,
      evaluatedAt: DateTime.now().toUtc(),
      result: result,
      joint: joint,
      steps: steps,
      notes: notes,
    );
  }

  static List<String> redundancies(List<BuildClause> clauses) {
    final notes = <String>[];
    for (var i = 0; i < clauses.length; i++) {
      final a = clauses[i].definition;
      for (final other in clauses.skip(i + 1)) {
        final b = other.definition;
        if (a.ladderIdentity == b.ladderIdentity &&
            a.line != null &&
            b.line != null &&
            a.line != b.line &&
            {
              MarketComparator.over,
              MarketComparator.under,
              MarketComparator.atLeast,
              MarketComparator.atMost,
            }.contains(a.comparator)) {
          notes.add(
            '${a.label} and ${b.label} overlap: the stricter threshold already includes the other requirement.',
          );
        }
      }
    }
    return notes;
  }
}

class BuildComparison {
  BuildComparison(this.a, this.b);
  final BuildEvaluation a, b;
  bool get compatible {
    final x = a.result, y = b.result;
    return x != null &&
        y != null &&
        x.population.sourceSha256 == y.population.sourceSha256 &&
        x.query.snapshotKey == y.query.snapshotKey &&
        _given(a) == _given(b) &&
        x.eligible.length == y.eligible.length &&
        x.eligible.toSet().containsAll(y.eligible) &&
        x.denominator > 0;
  }

  String _given(BuildEvaluation value) =>
      (value.definition.given.map((c) => c.identity).toList()..sort()).join(
        ' AND ',
      );
  double? get delta =>
      compatible ? b.result!.chance! - a.result!.chance! : null;
  int? get overlap => compatible
      ? a.result!.matching
            .toSet()
            .intersection(b.result!.matching.toSet())
            .length
      : null;
}
