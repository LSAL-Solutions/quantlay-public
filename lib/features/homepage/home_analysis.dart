import '../loading/saved_asset_bundle.dart';
import '../../platform/performance_trace.dart';

import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../explorer/explorer_bundle.dart';
import '../explorer/score_distribution.dart';
import '../../platform/main_thread_decode.dart';

export '../explorer/score_distribution.dart' show populationPercentile;

/// One inspectable analysis, including the exact saved forecast it opens.
/// Observations remain context; a matching game ID is not an input receipt.
enum AnalysisKind { question, interval, tendency, workload, unavailable }

@immutable
class AnalysisDatum {
  const AnalysisDatum(this.label, this.value);
  final String label;
  final double value;
}

@immutable
class HomeAnalysis {
  const HomeAnalysis({
    required this.id,
    required this.kind,
    required this.bundle,
    required this.category,
    required this.title,
    required this.excerpt,
    required this.source,
    required this.detail,
    required this.action,
    this.question = ExplorerQuestion.all,
    this.metric = ExplorerMetric.margin,
    this.data = const [],
    this.unit = '',
    this.sourceDigest,
    this.playerIds = const [],
  });
  final String id, category, title, excerpt, source, detail, action, unit;
  final AnalysisKind kind;
  final GameIdentity bundle;
  ExplorerBundle get forecast => bundle as ExplorerBundle;
  final ExplorerQuestion question;
  final ExplorerMetric metric;
  final List<AnalysisDatum> data;
  final String? sourceDigest;
  final List<String> playerIds;
  String get snapshotKey => bundle.snapshotKey;
  List<OutcomeMass> get distribution => forecast.distributions[metric]!;
  String get axisLabel => metric == ExplorerMetric.margin
      ? '${bundle.homeCode} − ${bundle.awayCode} · final margin (points)'
      : 'Combined final score · points';
  int percentile(double p) => populationPercentile(distribution, p);

  /// The margin question at the game's spread, when the game has one.
  static HomeAnalysis? marginQuestion(ExplorerBundle b) =>
      switch (b.lines.margin) {
        final m? => HomeAnalysis(
          id: 'question:${b.snapshotKey}',
          kind: AnalysisKind.question,
          bundle: b,
          category: 'Ask a football question',
          title: 'Could ${m.home ? b.home : b.away} win by ${m.by} or more?',
          excerpt:
              '${grouped(b.countFor(ExplorerQuestion.homeBySeven))} of ${grouped(b.populationCount)} simulated games do. Ask about this matchup, then follow a game behind the answer.',
          source: 'Quantlay · saved ${b.dateLabel} · ${b.timeLabel}',
          detail:
              'The highlighted final margins answer this question in the complete retained population. Quarter paths show a stable sample of ${b.paths.length} games. This is an outcome filter, not a changed forecast.',
          action: 'Try this question',
          question: ExplorerQuestion.homeBySeven,
        ),
        null => null,
      };

  /// The total question at the game's own total line, when it has one.
  static HomeAnalysis? totalQuestion(ExplorerBundle b) =>
      switch (b.lines.total) {
        final t? => HomeAnalysis(
          id: 'total:${b.snapshotKey}',
          kind: AnalysisKind.question,
          bundle: b,
          category: 'Explore another outcome',
          title: 'How high could the scoring go?',
          excerpt:
              '${grouped(b.countFor(ExplorerQuestion.over))} of ${grouped(b.populationCount)} simulated games finish above ${t.number} points. Explore their quarter-by-quarter scoring on the same forecast.',
          source: 'Quantlay · saved ${b.dateLabel} · ${b.timeLabel}',
          detail: 'This changes the question, not a lineup or model input. No controlled lineup comparison is connected to this saved forecast.',
          action: 'Explore the scoring',
          question: ExplorerQuestion.over,
          metric: ExplorerMetric.total,
        ),
        null => null,
      };

  /// The margin and the total at the game's own lines, each only where the
  /// game has its line, and the range, which asks at none.
  static List<HomeAnalysis> basics(ExplorerBundle b) => [
    ?marginQuestion(b),
    ?totalQuestion(b),
    HomeAnalysis(
      id: 'range:${b.snapshotKey}',
      kind: AnalysisKind.interval,
      bundle: b,
      category: 'Read a forecast range',
      title: 'A range, not just one score.',
      excerpt: 'See the middle 80% and middle 50% of the retained scoring outcomes, then inspect the games inside that range.',
      source: 'Quantlay · saved ${b.dateLabel} · ${b.timeLabel}',
      detail: 'These are discrete empirical percentiles: p10–p90 and p25–p75. Ties mean the included fraction can exceed the nominal interval. No verified final result is connected; there is no actual-result marker.',
      action: 'Inspect the range',
      metric: ExplorerMetric.total,
    ),
  ];
}

class HomepageRepository {
  HomepageRepository({AssetBundle? assets})
    : assets = SavedAssetBundle.of(assets ?? rootBundle);
  final AssetBundle assets;
  // One read of the context per asset source, whichever repository asks:
  // the page, the explorer, a card and the analyst each hold one, and each
  // used to decode the 407 KB file on its own, twice or more per boot.
  static final _data = Expando<Future<Map<String, dynamic>>>(
    'HomepageRepository.context',
  );
  Future<Map<String, dynamic>> load() => _data[assets] ??= _load();
  Future<Map<String, dynamic>> _load() async {
    try {
      final index = decodeJson(
        await assets.loadString('assets/homepage/index.json'),
      ) as Map<String, dynamic>;
      if (index['object'] != 'QuantlayHomepageIndexV1' ||
          index['path'] != 'context.json') {
        throw const FormatException('Unsupported homepage index.');
      }
      final data = await traceAsync(
        'context.read',
        () => assets.load('assets/homepage/context.json'),
      );
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      if (sha256.convert(bytes).toString() != index['sha256']) {
        throw const FormatException('Homepage source check failed.');
      }
      final j = traceSync(
        'context.decode',
        () => decodeJson(utf8.decode(bytes)) as Map<String, dynamic>,
        bytes: bytes.lengthInBytes,
      );
      if (j['object'] != 'QuantlayHomepageContextV1') {
        throw const FormatException('Unsupported context.');
      }
      return j;
    } catch (_) {
      _data[assets] = null;
      rethrow;
    }
  }

  /// Stable entry examples from the saved catalog, independent of the hero.
  /// Numbers keep the exact snapshot and historical source they came from.
  Future<List<HomeAnalysis>> exploreExamples(
    List<ExplorerBundle> bundles,
  ) async {
    if (bundles.isEmpty) return const [];
    final alternatives = bundles
        .where((b) => b.member.gameId != leadGameId)
        .toList();
    final examples = alternatives.isEmpty ? bundles : alternatives;
    final question = examples.first;
    final players = examples[math.min(1, examples.length - 1)];
    final scoring = examples[math.min(2, examples.length - 1)];
    List<HomeAnalysis> observed;
    try {
      observed = await stories(players);
    } catch (_) {
      observed = const [];
    }
    final workload = observed
        .where((a) => a.kind == AnalysisKind.workload)
        .firstOrNull;
    final tendency = observed
        .where((a) => a.kind == AnalysisKind.tendency)
        .firstOrNull;
    return [
      ?HomeAnalysis.marginQuestion(question),
      ?workload,
      ?HomeAnalysis.totalQuestion(scoring),
      ?tendency,
      HomeAnalysis.basics(scoring).last,
    ];
  }

  Future<List<HomeAnalysis>> stories(ExplorerBundle b) async {
    final j = await load();
    final rows = (j['contexts'] as List).where(
      (v) =>
          v['gameId'] == b.member.gameId &&
          v['forecastDigest'] == b.member.digest,
    );
    if (rows.length != 1) return [_conditions(b)];
    final row = rows.single as Map<String, dynamic>;
    final teams = row['teams'] as Map;
    final home = teams['home'] as Map, away = teams['away'] as Map;
    final h = home['rushing'] as Map, a = away['rushing'] as Map;
    double middle(Map t) {
      final entries = t['entries'] as List;
      final count = entries.fold<int>(0, (s, v) => s + (v['count'] as int));
      if (count != t['n'] || count <= 0) {
        throw const FormatException('Incomplete observed rushing cohort.');
      }
      return entries
              .where((v) => v['channel'] == 'MID')
              .fold<int>(0, (s, v) => s + (v['count'] as int)) /
          count *
          100;
    }

    final hm = middle(h), am = middle(a);
    final receivers = List<Map<String, dynamic>>.from(home['receivers'] as List)
        .take(3)
        .toList();
    final source =
        'Saved charted rows · 2025 season · roster ${row['identityAsOf'].toString().split(' ').first}';
    final digest = row['sourceSha256'] as String;
    String name(String value) => value
        .split(' ')
        .map((s) => s.isEmpty ? s : s[0] + s.substring(1).toLowerCase())
        .join(' ');
    return [
      HomeAnalysis(
        id: 'tendency:${b.snapshotKey}',
        kind: AnalysisKind.tendency,
        bundle: b,
        category: 'Matchup to watch',
        title: 'Where does the run game go?',
        excerpt:
            '${b.homeCode} sent ${hm.toStringAsFixed(1)}% of recorded rushes up the middle; ${b.awayCode}, ${am.toStringAsFixed(1)}%. Start with the observed tendencies behind this matchup.',
        source: source,
        sourceDigest: digest,
        action: 'Explore this matchup',
        unit: '% of recorded rushes',
        data: [AnalysisDatum(b.homeCode, hm), AnalysisDatum(b.awayCode, am)],
        detail:
            '2025 full-season observations, carried across the season boundary. ${b.homeCode}: ${h['n']} rushes; ${b.awayCode}: ${a['n']}. MID uses the saved run-gap classification; unlisted attempts stay in the denominator. These observations are not a predicted rushing share or evidence of inclusion in this forecast. No intervention to change run direction is connected.',
      ),
      if (receivers.isNotEmpty)
        HomeAnalysis(
          id: 'workload:${b.snapshotKey}',
          kind: AnalysisKind.workload,
          bundle: b,
          category: 'Role to watch',
          title: 'Who drew ${b.homeCode}’s targets?',
          excerpt:
              '${name(receivers.first['name'] as String)} recorded ${receivers.first['targets']} targets in the saved 2025 cohort. Compare the listed receivers before exploring the team’s scoring outcomes.',
          source: source,
          sourceDigest: digest,
          action: 'Compare recorded roles',
          unit: 'recorded targets · 2025',
          data: receivers
              .map(
                (r) => AnalysisDatum(
                  name(r['name'] as String),
                  (r['targets'] as num).toDouble(),
                ),
              )
              .toList(),
          playerIds: receivers.map((r) => r['id'] as String).toList(),
          detail: 'Historical targets among the listed charted receivers; this is not a complete team target-share denominator, current availability report, or future workload projection. Identities follow the saved roster bridge. A player-out workload scenario is not connected.',
        ),
      _conditions(b),
    ];
  }

  HomeAnalysis _conditions(ExplorerBundle b) => HomeAnalysis(
    id: 'conditions:${b.snapshotKey}',
    kind: AnalysisKind.unavailable,
    bundle: b,
    category: 'Conditions at kickoff',
    title: 'Kickoff conditions unavailable.',
    excerpt: 'A weather comparison needs the kickoff forecast, venue and roof status, plus a supported alternative. Explore the saved game meanwhile.',
    source: 'No verified weather or roof update',
    detail: 'No weather feed, stadium/kickoff binding, roof receipt or controlled weather comparison is available for this saved game. The forecast below must not be read as a weather effect.',
    action: 'Explore the saved game',
  );
}
