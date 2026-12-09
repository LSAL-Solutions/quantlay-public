import '../players/player_line_delivery.dart';
import '../published_week/game_card_read.dart';
import '../explorer/explorer_bundle.dart';
import '../homepage/home_analysis.dart';
import 'passing_sample.dart';

String personName(String value) {
  if (value != value.toUpperCase()) return value;
  return value
      .split(' ')
      .map((word) {
        if ({'II', 'III', 'IV', 'V'}.contains(word) || word.contains('.')) {
          return word;
        }
        return word
            .split('-')
            .map((s) => s.isEmpty ? s : s[0] + s.substring(1).toLowerCase())
            .join('-');
      })
      .join(' ');
}

String laneName(String value) =>
    const {
      'L-END': 'Left edge',
      'L-TAC': 'Left tackle',
      'L-GUA': 'Left guard',
      'MID': 'Middle',
      'R-GUA': 'Right guard',
      'R-TAC': 'Right tackle',
      'R-END': 'Right edge',
      'UNSPEC': 'Unspecified',
      'UNLISTED': 'Unlisted',
    }[value] ??
    value;

class RushLane {
  RushLane(Map j)
    : channel = j['channel'] as String,
      count = j['count'] as int,
      median = (j['medianYards'] as num?)?.toDouble(),
      quantiles = j['quantiles'] == null
          ? null
          : List<double>.unmodifiable(
              (j['quantiles'] as List).map((v) => (v as num).toDouble()),
            ) {
    if (count < 0 || (median != null && !median!.isFinite)) {
      throw const FormatException('Invalid lane receipt.');
    }
    final q = quantiles;
    if (q != null &&
        (q.length != 5 ||
            q.any((v) => !v.isFinite) ||
            q[2] != median ||
            List.generate(4, (i) => q[i] > q[i + 1]).any((v) => v))) {
      throw const FormatException('Invalid run quantile receipt.');
    }
  }
  final String channel;
  final int count;
  final double? median;

  /// Published p10, p25, p50, p75, p90; not a fitted density.
  final List<double>? quantiles;
}

class RushingSample {
  RushingSample(Map j)
    : n = j['n'] as int,
      lanes = List.unmodifiable(
        (j['entries'] as List).map((v) => RushLane(v as Map)),
      ) {
    if (n <= 0 ||
        lanes.fold<int>(0, (s, v) => s + v.count) != n ||
        lanes.map((v) => v.channel).toSet().length != lanes.length) {
      throw const FormatException('Incomplete rushing sample.');
    }
  }
  final int n;
  final List<RushLane> lanes;
  RushLane? lane(String channel) =>
      lanes.where((v) => v.channel == channel).firstOrNull;
  RushLane? get middle => lanes.where((v) => v.channel == 'MID').firstOrNull;
  double share(RushLane lane) => lane.count / n;
}

class WorkspacePlayer {
  WorkspacePlayer(Map j, this.teamCode)
    : id = j['id'] as String,
      name = personName(j['name'] as String),
      targets = j['targets'] as int,
      priorTeams = List<String>.from(j['priorTeams'] as List),
      image = j['image'] as Map?,
      position = j['position'] as String?,
      hasObservedWorkload = j['hasObservedWorkload'] != false {
    if (id.isEmpty ||
        targets < 0 ||
        (image != null &&
            !RegExp(r'^assets/homepage/players/[0-9-]+\.png$')
                .hasMatch(image!['path'] as String))) {
      throw const FormatException('Invalid player identity.');
    }
  }
  final String id, name, teamCode;
  final int targets;
  final bool hasObservedWorkload;
  factory WorkspacePlayer.fromSimulation(String id, Map identity) =>
      WorkspacePlayer({
        'id': id,
        'name': identity['name'],
        'targets': 0,
        'priorTeams': <String>[],
        'hasObservedWorkload': false,
      }, identity['team'] as String);
  final List<String> priorTeams;
  final Map? image;
  final String? position;
  String get initials => name
      .split(' ')
      .where((s) => s.isNotEmpty)
      .take(2)
      .map((s) => s[0])
      .join();
  String get observedFor => priorTeams.join(' / ');
}

class WorkspaceTeam {
  WorkspaceTeam(Map j, this.name, this.code)
    : rushing = RushingSample(j['rushing'] as Map),
      opponent = (j['opponentRushing'] is Map
          ? RushingSample(j['opponentRushing'] as Map)
          : null),
      passing = j['passing'] is Map ? PassingSample(j['passing'] as Map) : null,
      opponentPassing = j['opponentPassing'] is Map
          ? PassingSample(j['opponentPassing'] as Map)
          : null,
      players = List.unmodifiable(
        (j['receivers'] as List).map((v) => WorkspacePlayer(v as Map, code)),
      );
  final String name, code;
  final RushingSample rushing;
  final RushingSample? opponent;
  final PassingSample? passing, opponentPassing;
  final List<WorkspacePlayer> players;
}

class WorkspaceFacts {
  WorkspaceFacts._(Map j, this.bundle)
    : home = WorkspaceTeam(
        j['teams']['home'] as Map,
        bundle.home,
        bundle.homeCode,
      ),
      away = WorkspaceTeam(
        j['teams']['away'] as Map,
        bundle.away,
        bundle.awayCode,
      ),
      lineage = j['lineage'] is Map
          ? Map<String, dynamic>.unmodifiable(j['lineage'] as Map)
          : const {},
      sourceDigest = j['sourceSha256'] as String,
      rosterAsOf = j['identityAsOf'] as String,
      window = j['window'] as String,
      passingSource = j['passingSource'] is Map
          ? Map<String, dynamic>.unmodifiable(j['passingSource'] as Map)
          : const {} {
    playerLineDelivery = PlayerLineDelivery.decode(
      j['playerLineDelivery'] as Map?,
      gameId: bundle.member.gameId,
      forecastDigest: GameCardRead(bundle).digest,
      roster: {
        for (final p in [...away.players, ...home.players])
          '${p.teamCode}:${p.id}',
      },
    );
  }
  final GameIdentity bundle;
  final WorkspaceTeam home, away;
  final String sourceDigest, rosterAsOf, window;
  final Map<String, dynamic> passingSource, lineage;
  late final PlayerLineDelivery playerLineDelivery;
  static Future<WorkspaceFacts?> load(
    HomepageRepository repository,
    GameIdentity bundle,
  ) async {
    // The game-local context belongs only to its original uniform forecast.
    if (bundle is! ExplorerBundle) return null;
    final json = await repository.load();
    final rows = (json['contexts'] as List)
        .where(
          (v) =>
              v['gameId'] == bundle.member.gameId &&
              v['forecastDigest'] == bundle.member.digest,
        )
        .toList();
    if (rows.length != 1) return null;
    if (rows.single['observationSeason'] != 2025) {
      throw const FormatException('Unsupported observation cohort.');
    }
    return WorkspaceFacts._(rows.single as Map, bundle);
  }

  HomeAnalysis attack(WorkspaceTeam team) {
    final mid = team.rushing.middle;
    final share = mid == null ? null : 100 * team.rushing.share(mid);
    return HomeAnalysis(
      id: 'run:${bundle.snapshotKey}:${team.code}',
      kind: AnalysisKind.tendency,
      bundle: bundle,
      category: '2025 historical observations',
      title: '${team.name} with the ball',
      excerpt: mid == null
          ? 'Explore the recorded run directions.'
          : '${team.name} ran through the middle on ${share!.toStringAsFixed(1)}% of carries${mid.median == null ? '' : ', with a median gain of ${mid.median!.toStringAsFixed(0)} yards'}.',
      source: 'Charted 2025 season · ${team.rushing.n} recorded rushes',
      sourceDigest: sourceDigest,
      detail:
          '${mid == null ? '' : 'Middle-run statistic: n = ${mid.count}; share denominator: ${team.rushing.n} rushes. '}$window. Same-direction opponent defensive observations are shown separately when available. These are historical observations, not forecast probabilities. Unspecified and unlisted rushes remain in the denominator.',
      action: 'Explore ${team.name}’s attack',
      unit: '% of recorded rushes',
      data: team.rushing.lanes
          .map(
            (v) =>
                AnalysisDatum(laneName(v.channel), 100 * team.rushing.share(v)),
          )
          .toList(),
    );
  }

  HomeAnalysis player(WorkspacePlayer player) => HomeAnalysis(
    id: 'player:${bundle.snapshotKey}:${player.id}',
    kind: AnalysisKind.workload,
    bundle: bundle,
    category: 'Observed receiving role',
    title: player.name,
    excerpt: player.hasObservedWorkload
        ? '${player.name} recorded ${player.targets} targets for ${player.observedFor} in the saved 2025 sample.'
        : 'No historical workload is linked to ${player.name} in this view.',
    source:
        'Charted 2025 season · roster bridge ${rosterAsOf.split(' ').first}',
    sourceDigest: sourceDigest,
    playerIds: [player.id],
    detail:
        'Historical workload for the identified player, not a projected target share or a causal attribution of this game’s outcome. The roster bridge does not establish current availability. ${player.position == null ? 'No verified position is supplied in this source.' : ''}',
    action: 'Ask about ${player.name}',
    unit: 'recorded targets · 2025',
    data: player.hasObservedWorkload
        ? [AnalysisDatum(player.name, player.targets.toDouble())]
        : [],
  );
}
