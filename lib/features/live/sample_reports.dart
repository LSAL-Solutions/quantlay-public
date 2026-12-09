import '../explorer/explorer_bundle.dart';
import 'forecast_run.dart';

/// Explicit fixtures: these never enter a production forecast or input receipt.
List<Map<String, Object?>> sampleGameReports(
  ExplorerBundle b, {
  required DateTime time,
  int arrivals = 0,
}) {
  final away = b.awayCode, home = b.homeCode;
  Map<String, Object?> story(
    String id,
    String title,
    String summary, {
    required String kind,
    required String source,
    required List<String> teams,
    required ForecastUpdateStatus status,
    int minutesAgo = 0,
    int? queuePosition,
    String? reason,
    Map<String, Object?>? effect,
  }) {
    final published = status == ForecastUpdateStatus.included
        ? b.issueAt.subtract(Duration(minutes: minutesAgo))
        : time.subtract(Duration(minutes: minutesAgo));
    return {
      'id': 'sample-$id',
      'developmentId': 'sample-$id',
      'revision': 1,
      'sample': true,
      'title': title,
      'summary': summary,
      'source': source,
      'url': 'https://example.org/sample/$id',
      'publishedAt': published.toIso8601String(),
      'ingestedAt': time.toIso8601String(),
      'association': 'exact',
      'gameId': b.member.gameId,
      'season': b.season,
      'kind': kind,
      'teams': teams,
      'model': {
        'forecastDigest': b.member.digest,
        'status': status.name,
        'queuePosition': ?queuePosition,
        'reason': ?reason,
        if (effect != null)
          'effect': {
            'basisDigest': b.member.digest,
            'estimated': true,
            ...effect,
          },
      },
    };
  }

  return [
    story(
      'weather',
      'Gusts revised upward for the second half',
      'Surface wind 12 to 20 mph, crossfield. The sample saved run used 9 mph.',
      kind: 'conditions',
      source: 'Sample weather bulletin',
      teams: [away, home],
      status: ForecastUpdateStatus.pending,
      minutesAgo: 12,
      queuePosition: 1,
      effect: {'label': 'total', 'delta': -1.2},
    ),
    story(
      'away-availability',
      '$away left tackle listed as questionable',
      'Full participation Friday; status expected 90 minutes before kickoff.',
      kind: 'availability',
      source: 'Sample club report',
      teams: [away],
      status: ForecastUpdateStatus.pending,
      minutesAgo: 44,
      queuePosition: 2,
      effect: {'label': home, 'delta': .4},
    ),
    story(
      'market',
      'Spread moved from −6.5 to −7',
      'Sample quotes: two books at −7, one still at −6.5.',
      kind: 'market',
      source: 'Sample market report',
      teams: [away, home],
      status: ForecastUpdateStatus.pending,
      minutesAgo: 68,
    ),
    story(
      'home-line',
      '$home receivers returned to full practice',
      'Shown as available in the sample saved inputs.',
      kind: 'availability',
      source: 'Sample club report',
      teams: [home],
      status: ForecastUpdateStatus.included,
      minutesAgo: 4,
    ),
    story(
      'kickoff',
      'Active roster confirmed',
      'Sample roster snapshot carried into the saved workloads.',
      kind: 'status',
      source: 'Sample roster report',
      teams: [away, home],
      status: ForecastUpdateStatus.included,
      minutesAgo: 10,
    ),
    story(
      'scheme',
      'Coordinator hints at a new package',
      'The model has no representation for unannounced scheme changes.',
      kind: 'report',
      source: 'Sample beat report',
      teams: [home],
      status: ForecastUpdateStatus.unmodelled,
      minutesAgo: 120,
      reason: 'Unannounced scheme changes have no model input.',
    ),
    if (arrivals > 0)
      story(
        'weather-2',
        'Updated bulletin: gusts revised upward',
        'A sample arrival waits for the reader before joining the stream.',
        kind: 'conditions',
        source: 'Sample weather bulletin',
        teams: [away, home],
        status: ForecastUpdateStatus.pending,
      ),
    if (arrivals > 1)
      story(
        'home-activation',
        '$home elevates a receiver from the practice squad',
        'A sample roster arrival; no run effect has been estimated.',
        kind: 'availability',
        source: 'Sample club report',
        teams: [home],
        status: ForecastUpdateStatus.pending,
      ),
  ];
}

Map<String, Object?> sampleForecastRun(
  ExplorerBundle b, {
  required DateTime time,
  ForecastRunPhase phase = ForecastRunPhase.scheduled,
  bool close = false,
}) => {
  'id': 'sample-run-${phase.name}',
  'sample': true,
  'gameId': b.member.gameId,
  'season': b.season,
  'forecastDigest': b.member.digest,
  'updatedAt': time.toIso8601String(),
  'phase': phase.name,
  'intervalSeconds': 900,
  'nextAt': time.add(Duration(seconds: close ? 68 : 702)).toIso8601String(),
  'completed': phase == ForecastRunPhase.running ? 5914 : 8192,
  'total': 8192,
  if (phase == ForecastRunPhase.completed)
    'completedAt': time.subtract(const Duration(seconds: 14)).toIso8601String(),
  'change': '${b.homeCode} 45 → 47 · gusts, inactives',
  'cadence': phase == ForecastRunPhase.live
      ? 'Every drive · Q3 04:12'
      : 'Hourly · every 15 minutes in the final two hours',
  'ticks': [
    for (var i = 0; i < 12; i++)
      {
        'at': time.subtract(Duration(minutes: (11 - i) * 15)).toIso8601String(),
        'kind': i % 4 == 3 ? 'run' : 'input',
      },
  ],
  'versions': [
    {
      'digest': b.member.digest,
      'savedAt': b.issueAt.toIso8601String(),
      'label': 'Original saved forecast',
      'count': b.populationCount,
      'summary': '${b.homeCode} 45 / 100 · sample reading',
    },
    if (phase == ForecastRunPhase.completed || phase == ForecastRunPhase.live)
      {
        'digest': 'sample-new-version',
        'savedAt': time.subtract(const Duration(seconds: 14)).toIso8601String(),
        'label': 'Re-run · gusts, inactives',
        'count': 8192,
        'summary': '${b.homeCode} 47 / 100 · sample reading',
      },
  ],
};
