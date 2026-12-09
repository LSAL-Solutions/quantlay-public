import '../../platform/performance_trace.dart';

import 'dart:convert';
import 'dart:math' as math;

import '../workspace/workspace_data.dart';
import '../markets/market_contract.dart';
import '../markets/market_population.dart';
import '../markets/market_result.dart';
import 'player_history_repository.dart';

const playerScopes = {
  'ALL': 'Full 2025 sample',
  'TRAILING': 'Offense trailing',
  'LEADING': 'Offense leading',
  'H1': 'First half',
  'H2': 'Second half',
  'OWN': 'Own territory',
  'MID': 'Midfield',
  'REDZONE': 'Red zone',
};

/// One precomputed source view. A scope selects its published row verbatim;
/// coverage selects a cell within that row, never an inferred intersection.
class PlayerConditionedView {
  const PlayerConditionedView(
    this.history,
    this.condition,
    this.coverage,
    this.row,
  );
  final PlayerHistory history;
  final String condition, coverage;
  final Map<String, dynamic> row;
  Map<String, dynamic>? get cell =>
      (row['vs'] as Map?)?[coverage] as Map<String, dynamic>?;
  Map? get withheld => (row['withheld'] as Map?)?[coverage] as Map?;
  String get pointer => history.raw['scopeRefs'][condition] as String;
  String get resultId =>
      '${history.sourceDigest}#$pointer'
      '${cell != null
          ? '/vs/$coverage'
          : withheld != null
          ? '/withheld/$coverage'
          : '?coverage=$coverage&status=unpublished'}';
  String get predicate => condition == 'ALL'
      ? history.source['window'] as String
      : history.source['registry']['defs'][condition] as String;
  String get receipt => '${history.source['sourcePath']}#$pointer · $coverage';
}

/// Read-only catalog of the deployed g4 player-conditioned views and lineage.
class PlayerHistory {
  PlayerHistory(this.raw, this.source);
  final Map<String, dynamic> raw, source;
  Map<String, dynamic>? scope(String key) =>
      (raw['scopes'] as Map)[key] as Map<String, dynamic>?;
  Map<String, dynamic>? cell(String scopeKey, String coverage) =>
      (scope(scopeKey)?['vs'] as Map?)?[coverage] as Map<String, dynamic>?;
  PlayerConditionedView? view(String condition, String coverage) {
    if (!const ['MAN', 'ZONE'].contains(coverage)) return null;
    final row = scope(condition);
    return row == null
        ? null
        : PlayerConditionedView(this, condition, coverage, row);
  }

  Map<String, dynamic> get lineage => raw['lineage'] as Map<String, dynamic>;
  List<Map<String, dynamic>> get issues =>
      (lineage['prior']['issues'] as List).cast<Map<String, dynamic>>();
  String get sourceDigest => source['sourceSha256'] as String;
  (double, double) gainDomain(String coverage) {
    final q = [
      for (final row in (raw['scopes'] as Map).values)
        ...?((row['vs'] as Map?)?[coverage]?['yQ'] as List?),
    ].cast<num>();
    return q.isEmpty
        ? (0, 10)
        : (
            math.min(0.0, q.reduce(math.min).toDouble()),
            math.max(10.0, q.reduce(math.max).toDouble()),
          );
  }

  static Future<PlayerHistory?> load(
    PlayerHistoryRepository games,
    WorkspaceFacts facts,
    WorkspacePlayer player,
  ) => traceAsync(
    'player.history',
    () => _load(games, facts, player),
    identity: '${facts.bundle.snapshotKey}|${player.id}',
  );
  static Future<PlayerHistory?> _load(
    PlayerHistoryRepository games,
    WorkspaceFacts facts,
    WorkspacePlayer player,
  ) async {
    // Only this game's entry is read: the combined history is past a phone's
    // main-thread limit, and a sheet shows one game. The repository keeps
    // the entry for the game's other sheets.
    final game = switch (await games.game(
      facts.bundle.member.gameId,
      forecastDigest: facts.bundle.member.digest,
      sourceSha256: facts.sourceDigest,
    )) {
      PlayerHistoryGame(:final game) => game,
      PlayerHistoryUnlinked() => null,
      PlayerHistoryUnavailable(:final reason) => throw FormatException(reason),
    };
    if (game == null) return null;
    final side = player.teamCode == facts.bundle.homeCode ? 'home' : 'away';
    final rows = (game['players'] as List)
        .where((p) => p['id'] == player.id && p['side'] == side)
        .toList();
    if (rows.length != 1) return null;
    return _admit(game, rows.single as Map<String, dynamic>, player, side);
  }

  static PlayerHistory _admit(
    Map<String, dynamic> game,
    Map<String, dynamic> raw,
    WorkspacePlayer player,
    String side,
  ) {
    if (game['generation'] != 'conditioned_exhibits_g4' ||
        game['registry']['version'] != 'lattice_g4.0' ||
        game['identity']['law'] != 'PLAYER_IDENTITY_SEASON_BOUNDARY_V1') {
      throw const FormatException(
        'Unsupported player-conditioned view contract.',
      );
    }
    if (raw['scopes']['ALL']['targets'] != player.targets ||
        raw['lineage']['current']['team'] != player.teamCode ||
        raw['lineage']['boundary']['deltaF'] != 0) {
      throw const FormatException('Player lineage mismatch.');
    }
    for (final scope in (raw['scopes'] as Map).entries) {
      final entry = scope.value as Map;
      final prefix = scope.key == 'ALL'
          ? '/$side/routeCoverage/receivers/'
          : '/$side/lattice/${scope.key}/routeCoverage/receivers/';
      if (entry['gsisId'] != player.id ||
          !(raw['scopeRefs'][scope.key] as String).startsWith(prefix) ||
          scope.key != 'ALL' && game['registry']['defs'][scope.key] == null) {
        throw const FormatException(
          'Conditioned view identity or predicate changed.',
        );
      }
      for (final cell in (entry['vs'] as Map? ?? {}).values) {
        final n = cell['tgt'] as int, c = cell['completions'] as int?;
        final rate = (cell['compRate'] as num).toDouble();
        final q = (cell['yQ'] as List?)?.cast<num>();
        if (n <= 0 ||
            rate < 0 ||
            rate > 1 ||
            c != null && (c < 0 || c > n) ||
            q != null &&
                (q.length != 5 ||
                    q.any((v) => !v.isFinite) ||
                    List.generate(4, (i) => q[i] > q[i + 1]).any((v) => v))) {
          throw const FormatException('Invalid player coverage receipt.');
        }
      }
    }
    return PlayerHistory(raw, game);
  }
}

/// All numerical answers are resolved here from the same full shared rows.
/// A is a cohort selection, B the question. B never conditions its denominator.
class PlayerResult {
  PlayerResult(
    this.population,
    this.event,
    this.conditions, {
    this.researchQuery,
  }) {
    if ([
      ...conditions,
      ...?researchQuery?.clauses,
      ...?researchQuery?.population?.clauses,
    ].any((c) => c.definition.identity == event.definition.identity)) {
      throw const FormatException(
        'The question cannot condition its own denominator.',
      );
    }
    final key = population.bundle.snapshotKey;
    final reference = MarketResult.evaluate(
      population,
      MarketQuery(snapshotKey: key, revision: 0, clauses: [event]),
    );
    final page = researchQuery == null
        ? null
        : MarketResult.evaluate(population, researchQuery!);
    final cohort = MarketResult.evaluate(
      population,
      MarketQuery(snapshotKey: key, revision: 0, clauses: conditions),
      cohort: page?.matching.toSet(),
    );
    final valid = reference.eligible.toSet();
    referenceIds = List.unmodifiable(reference.eligible);
    cohortIds = List.unmodifiable(cohort.matching.where(valid.contains));
    final ids = cohortIds.toSet();
    matchingIds = List.unmodifiable(reference.matching.where(ids.contains));
    values = [for (final i in cohortIds) population.value(event.definition, i)!]
      ..sort();
    referenceValues = [
      for (final i in referenceIds) population.value(event.definition, i)!,
    ]..sort();
    settlements = {for (final outcome in MarketOutcome.values) outcome: 0};
    for (final i in cohortIds) {
      final outcome = event.definition.evaluate(
        population.value(event.definition, i),
      );
      settlements[outcome] = settlements[outcome]! + 1;
    }
    unknown =
        (page?.matching.length ?? population.paths.length) -
        valid.intersection(cohort.eligible.toSet()).length;
    final d = MarketDistribution.fromResult(reference, event.definition);
    final counts = List.filled(d.bins.length, 0);
    if (d.bins.isNotEmpty) {
      for (final v in values) {
        counts[(v - d.bins.first.lower) ~/ d.width]++;
      }
    }
    bins = [
      for (final (i, b) in d.bins.indexed)
        MarketBin(b.lower, b.upper, b.all, counts[i]),
    ];
    binWidth = d.width;
  }
  final MarketPopulation population;
  final MarketClause event;
  final List<MarketClause> conditions;
  final MarketQuery? researchQuery;
  String get conditionLabel => [
    if (researchQuery != null) researchQuery!.label,
    ...conditions.map((c) => c.definition.label),
  ].join(' and ');
  MarketQuery? get pathQuery {
    final research = researchQuery;
    if (research?.population != null && research!.join != MarketJoin.all) {
      return null;
    }
    final clauses = [
      if (research?.population != null) ...research!.clauses,
      ...conditions,
      event,
    ];
    return MarketQuery(
      snapshotKey: population.bundle.snapshotKey,
      revision: 0,
      population: research?.population ?? research,
      clauses: [
        for (final (i, c) in clauses.indexed)
          MarketClause(
            id: 'player-path-$i',
            definition: c.definition,
            offer: c.offer,
            quote: c.quote,
          ),
      ],
    );
  }

  late final List<int> referenceIds,
      cohortIds,
      matchingIds,
      values,
      referenceValues;
  late final Map<MarketOutcome, int> settlements;
  late final int unknown, binWidth;
  late final List<MarketBin> bins;
  int get denominator => cohortIds.length;
  double? get chance =>
      denominator == 0 ? null : matchingIds.length / denominator;
  int? quantile(double p, {bool reference = false}) {
    final a = reference ? referenceValues : values;
    return a.isEmpty ? null : a[math.max(0, (p * a.length).ceil() - 1)];
  }

  double? chanceAt(double line) => values.isEmpty
      ? null
      : values
                .where(
                  (v) =>
                      event.definition.at(line).evaluate(v) ==
                      MarketOutcome.win,
                )
                .length /
            values.length;
  String get summary => chance == null
      ? 'No eligible saved games satisfy this cohort.'
      : '${(chance! * 100).toStringAsFixed(1)}% · ${matchingIds.length} of $denominator eligible saved games meet ${event.definition.label.toLowerCase()}.';
}

/// Immutable packet for the existing analyst; contains result identity and
/// supported facts, never model-authored arrays or an implicit simulation run.
class PlayerEvidence {
  const PlayerEvidence({
    required this.facts,
    required this.player,
    required this.result,
    required this.history,
    required this.scope,
    required this.coverage,
    required this.tab,
  });
  final WorkspaceFacts facts;
  final WorkspacePlayer player;
  final PlayerResult? result;
  final PlayerHistory? history;
  final String scope, coverage, tab;
  String get snapshotKey => facts.bundle.snapshotKey;
  String get resultKey => jsonEncode([
    snapshotKey,
    player.id,
    player.teamCode,
    result?.population.sourceSha256,
    result?.event.definition.identity,
    result?.conditions.map((c) => c.definition.identity).toList(),
    result?.researchQuery?.contentKey,
    history?.view(scope, coverage)?.resultId ?? history?.sourceDigest,
    scope,
    coverage,
    tab,
  ]);
  String get summary {
    if (tab == 'Matchup') {
      final view = history?.view(scope, coverage);
      final cell = view?.cell;
      if (cell == null) {
        return 'The selected historical coverage cell is unpublished. Its absence is not a zero outcome.';
      }
      return '${player.name}: published conditioned view, ${playerScopes[scope]}, ${coverage.toLowerCase()} coverage. '
          '${((cell['compRate'] as num) * 100).toStringAsFixed(0)}% recorded catch rate across ${cell['tgt']} charted targets. '
          '${cell['completions'] ?? 'Unreported'} completed passes; gain quantiles use completed passes, not targets. Historical filtering does not change the saved simulation.';
    }
    if (tab == 'History') {
      return '${facts.player(player).excerpt} '
          '${history == null ? 'Detailed historical views are not served for this identity.' : 'Prior-team observations remain with the player; current-team allocation is an issue-time prior. The transfer boundary is δF = 0, with no blended estimate.'}';
    }
    return result == null
        ? facts.player(player).excerpt
        : '${player.name}: ${result!.summary} ${result!.conditionLabel.isEmpty ? 'Full eligible population.' : 'Among saved games where ${result!.conditionLabel}.'} '
              'Exact retained frequency; fixed personnel. This is not a new run or a sportsbook price.';
  }
}
