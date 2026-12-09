import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_repository.dart';
import 'home_analysis.dart';

/// Admission contract for an UPSTREAM ranking, never a UI-derived proxy score.
/// The current source has no such artifact; a null ranking is intentional.
class FeaturedGame {
  const FeaturedGame({
    required this.reference,
    required this.current,
    required this.metric,
    required this.referenceConvention,
    required this.output,
    required this.score,
    required this.minimumMeaningfulScore,
  });
  final ExplorerBundle reference, current;
  final String metric, referenceConvention;
  final ExplorerMetric output;
  final double score, minimumMeaningfulScore;
  bool matches(ExplorerBundle b) => current.snapshotKey == b.snapshotKey;
  bool get meaningful => score > minimumMeaningfulScore;
  String get label => switch (referenceConvention) {
    'matchup_conditioning' => "This week’s biggest matchup shift",
    'previous_forecast' => "The biggest forecast change this week",
    _ => 'Largest admitted comparison this week',
  };
  String get reason {
    final previous = reference.distributions[output]!,
        now = current.distributions[output]!;
    final unit = output == ExplorerMetric.total
        ? 'combined points'
        : '${current.homeCode} − ${current.awayCode} points';
    final a = populationPercentile(previous, .1),
        b = populationPercentile(previous, .9);
    final c = populationPercentile(now, .1), d = populationPercentile(now, .9);
    return a == c && b == d
        ? 'The central 80% remains $c–$d $unit. Inspect how the outcome mass differs.'
        : 'The central 80% moves from $a–$b to $c–$d $unit. Explore both saved forecasts.';
  }
}

/// All eligible games must use the same declared ruler and paired output scope.
/// A missing comparison cannot quietly shrink the slate and manufacture a winner.
Future<FeaturedGame?> loadFeaturedGame(
  HomepageRepository home,
  ExplorerRepository explorer,
) async {
  final j = await home.load(), raw = j['ranking'];
  if (raw == null) return null;
  final r = raw as Map<String, dynamic>;
  if (r['object'] != 'QuantlayWeeklyDeformationRankingV1' ||
      ![
        'matchup_conditioning',
        'previous_forecast',
      ].contains(r['referenceConvention']) ||
      r['authorityRef'] is! String ||
      (r['authorityRef'] as String).isEmpty ||
      !RegExp(r'^[a-f0-9]{64}$').hasMatch(
        r['authorityDigest'] is String ? r['authorityDigest'] as String : '',
      ) ||
      r['metric'] is! String ||
      r['metricVersion'] is! String ||
      r['scale'] is! String ||
      !['margin', 'total'].contains(r['outputScope'])) {
    throw const FormatException('Ranking has no comparable forecast scope.');
  }
  final eligible = List<String>.from(r['eligibleGameIds'] as List);
  final rows = List<Map<String, dynamic>>.from(r['candidates'] as List);
  if (eligible.isEmpty ||
      eligible.toSet().length != eligible.length ||
      rows.length != eligible.length ||
      rows
          .map((v) => v['gameId'])
          .toSet()
          .difference(eligible.toSet())
          .isNotEmpty ||
      rows.map((v) => v['gameId']).toSet().length != rows.length) {
    throw const FormatException('Incomplete ranking slate.');
  }
  final catalog = await explorer.catalog();
  for (final row in rows) {
    for (final field in [
      'metric',
      'metricVersion',
      'scale',
      'referenceConvention',
      'outputScope',
    ]) {
      if (row[field] != r[field]) {
        throw const FormatException('Incomparable ranking entries.');
      }
    }
    final current = ExplorerMember.fromJson(
      row['current'] as Map<String, dynamic>,
    );
    final reference = ExplorerMember.fromJson(
      row['reference'] as Map<String, dynamic>,
    );
    final score = (row['score'] as num).toDouble(),
        noise = (row['minimumMeaningfulScore'] as num).toDouble();
    if (current.gameId != row['gameId'] ||
        reference.gameId != current.gameId ||
        current.digest == reference.digest ||
        !score.isFinite ||
        score < 0 ||
        !noise.isFinite ||
        noise < 0 ||
        !current.gameId.startsWith(
          '${r['season']}_${(r['week'] as int).toString().padLeft(2, '0')}_',
        ) ||
        !catalog.any(
          (m) => m.gameId == current.gameId && m.digest == current.digest,
        )) {
      throw const FormatException('Unbound deformation comparison.');
    }
  }
  rows.sort((a, b) {
    final score = (b['score'] as num).compareTo(a['score'] as num);
    return score != 0
        ? score
        : (a['gameId'] as String).compareTo(b['gameId'] as String);
  });
  final winner = rows.first;
  final currentMember = ExplorerMember.fromJson(
    winner['current'] as Map<String, dynamic>,
  );
  final referenceMember = ExplorerMember.fromJson(
    winner['reference'] as Map<String, dynamic>,
  );
  if (!RegExp(r'^(?:games/)?[A-Za-z0-9_.-]+\.json$')
      .hasMatch(referenceMember.file)) {
    throw const FormatException('Invalid reference asset.');
  }
  final current = await explorer.load(
    currentMember.gameId,
    expectedDigest: currentMember.digest,
  );
  final bytes = await explorer.assets.load(
    'assets/explorer/${referenceMember.file}',
  );
  final reference = ExplorerBundle.decode(
    bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    referenceMember,
  );
  return FeaturedGame(
    reference: reference,
    current: current,
    metric: r['metric'] as String,
    referenceConvention: r['referenceConvention'] as String,
    output: ExplorerMetric.values.byName(r['outputScope'] as String),
    score: (winner['score'] as num).toDouble(),
    minimumMeaningfulScore: (winner['minimumMeaningfulScore'] as num)
        .toDouble(),
  );
}
