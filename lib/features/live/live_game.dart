import 'package:flutter/foundation.dart';

import 'live_readouts.dart';

/// The live game contract (quantlay_agent/docs/LIVE_CONTRACT.md, v1): the
/// feed's `live` entry per game, the observed state (QuantlayLiveStateV1),
/// the summary the app reads (QuantlayLiveSummaryV1) and the Desk's report
/// at each quarter (QuantlayLiveReportV1). Win-only: every count is a whole
/// number in 100 live sims; nothing here is a price. A field the source
/// leaves unknown stays null, never guessed.

/// Where a game stands on the live pipeline's clock.
enum LivePhase {
  pregame,
  live,
  halftime,
  finalScore;

  static LivePhase? parse(Object? value) => switch (value) {
    'pregame' => pregame,
    'live' => live,
    'halftime' => halftime,
    'final' => finalScore,
    _ => null,
  };
}

int? _int(Object? v) => v is num && v.isFinite ? v.toInt() : null;
double? _num(Object? v) => v is num && v.isFinite ? v.toDouble() : null;
String? _str(Object? v) => v is String && v.trim().isNotEmpty ? v : null;
DateTime? _time(Object? v) =>
    v is String ? DateTime.tryParse(v)?.toUtc() : null;

/// A count in 100 live sims: a whole number from 0 to 100.
int _count(Object? v, String what) {
  if (v is! num || !v.isFinite || v != v.roundToDouble() || v < 0 || v > 100) {
    throw FormatException('$what is not a count in 100.');
  }
  return v.toInt();
}

int? _optionalCount(Object? v, String what) =>
    v == null ? null : _count(v, what);

/// The feed's `live` entry for one game: the newest state revision and where
/// its summary is. The app polls the feed every 30 s; a new [stateRevision]
/// means a new summary to read.
@immutable
class LiveGameState {
  const LiveGameState({
    required this.gameId,
    required this.stateRevision,
    required this.phase,
    this.period,
    this.clockSeconds,
    this.possession,
    this.down,
    this.toGo,
    this.yardline100,
    this.summary,
    this.engine,
    this.provisional = true,
    this.updatedAt,
    this.summarySha256,
    this.summaryBytes,
    this.forecastDigest,
    this.editionRevision,
    this.sourceKind,
  });
  final String gameId;
  final int stateRevision;
  final LivePhase phase;
  final int? period, clockSeconds, down, toGo, yardline100;

  /// `HOME` or `AWAY` (or a team code), as the state names the side with
  /// the ball.
  final String? possession;

  /// The summary's path on the site (`/live/<gameId>/<rev>.summary.json`).
  final String? summary;
  final String? engine;
  final bool provisional;
  final DateTime? updatedAt;
  final String? summarySha256, forecastDigest, sourceKind;
  final int? summaryBytes, editionRevision;

  String get summaryIdentity =>
      '${summaryRevision ?? stateRevision}|$summary|$summarySha256|$editionRevision';

  /// The state revision the published rerun is for, from its file name
  /// (`<rev>.summary.json`). Reruns come on a possession, a score or a
  /// quarter, so the observed state often runs a few plays ahead of it; the
  /// rerun is read against its own revision, not [stateRevision]. Null when
  /// the name doesn't carry one: then [stateRevision] stands.
  int? get summaryRevision {
    final s = summary;
    if (s == null) return null;
    final m = RegExp(r'(\d+)\.summary\.json$').firstMatch(s);
    return m == null ? null : int.tryParse(m.group(1)!);
  }

  bool get inPlay => phase == LivePhase.live || phase == LivePhase.halftime;
  bool get over => phase == LivePhase.finalScore;

  /// The folder the game's live files sit in: the summary's own folder, so a
  /// replay root ("/live_replay/…") reads its own reports and state.
  String get folder {
    final s = summary;
    if (s != null && s.contains('/')) {
      return s.substring(0, s.lastIndexOf('/') + 1);
    }
    return '/live/$gameId/';
  }

  /// One entry of the feed's `live` map; null when it cannot be read (a
  /// malformed entry is left out, never the whole feed with it).
  static LiveGameState? tryParse(Object? gameId, Object? json) {
    if (gameId is! String || json is! Map) return null;
    final revision = _int(json['stateRevision']);
    final phase = LivePhase.parse(json['phase']);
    if (revision == null || revision < 0 || phase == null) return null;
    return LiveGameState(
      gameId: gameId,
      stateRevision: revision,
      phase: phase,
      period: _int(json['period']),
      clockSeconds: _int(json['clockSeconds']),
      possession: _str(json['possession']),
      down: _int(json['down']),
      toGo: _int(json['toGo']),
      yardline100: _int(json['yardline100']),
      summary: _str(json['summary']),
      engine: _str(json['engine']),
      provisional: json['provisional'] != false,
      updatedAt: _time(json['updatedAt']),
      summarySha256: _str(json['summarySha256']),
      summaryBytes: _int(json['summaryBytes']),
      forecastDigest: _str(json['forecastDigest']),
      editionRevision: _int(json['editionRevision']),
      sourceKind: _str(json['sourceKind']),
    );
  }
}

/// A drive in progress: its number in the game, its plays and its yards.
typedef LiveDrive = ({int? number, int? plays, int? yards});

/// The game as observed before the next snap (QuantlayLiveStateV1).
@immutable
class LiveObservedState {
  const LiveObservedState({
    required this.gameId,
    required this.revision,
    required this.phase,
    this.observedAt,
    this.period,
    this.clockSeconds,
    this.home,
    this.away,
    this.homeQuarters = const [],
    this.awayQuarters = const [],
    this.possession,
    this.yardline100,
    this.down,
    this.toGo,
    this.drive,
    this.lastPlay,
    this.event,
    this.box = const {},
    this.source,
    this.receipt,
    this.boxEvidence = const {},
    this.boxCheckpointAligned,
    this.requiresBoxEvidence = false,
  });
  final String gameId;
  final int revision;
  final LivePhase phase;
  final DateTime? observedAt;
  final int? period, clockSeconds, home, away, yardline100, down, toGo;
  final List<int> homeQuarters, awayQuarters;
  final String? possession, lastPlay, event, source, receipt;
  final LiveDrive? drive;

  /// The box score so far: a player's gsis id to his counts by the
  /// population's measure species (PASS_YARDS, ANYTIME_TD as 0 or 1, …).
  final Map<String, Map<String, double>> box;
  final Map<String, Map<String, bool>> boxEvidence;
  final bool? boxCheckpointAligned;
  final bool requiresBoxEvidence;

  static const object = 'QuantlayLiveStateV1';

  static LiveObservedState decode(Map json, {String? gameId, bool requireBoxEvidence = false}) {
    if (json['object'] != object) {
      throw const FormatException('Unknown live state.');
    }
    final id = _str(json['gameId']);
    final revision = _int(json['revision']);
    final phase = LivePhase.parse(json['phase']);
    if (id == null || revision == null || phase == null) {
      throw const FormatException('The live state is incomplete.');
    }
    if (gameId != null && id != gameId) {
      throw const FormatException('The live state names another game.');
    }
    final score = json['score'], quarters = json['quarters'];
    final drive = json['drive'];
    List<int> periods(Object? side) {
      // Missing period slots must not shift later quarters into earlier ones.
      if (requireBoxEvidence && side is List && side.any((q) => _int(q) == null)) return const [];
      return [for (final q in side is List ? side : const []) ?_int(q)];
    }
    return LiveObservedState(
      gameId: id,
      revision: revision,
      phase: phase,
      observedAt: _time(json['observedAt']),
      period: _int(json['period']),
      clockSeconds: _int(json['clockSeconds']),
      home: score is Map ? _int(score['home']) : null,
      away: score is Map ? _int(score['away']) : null,
      homeQuarters: quarters is Map ? periods(quarters['home']) : const [],
      awayQuarters: quarters is Map ? periods(quarters['away']) : const [],
      possession: _str(json['possession']),
      yardline100: _int(json['yardline100']),
      down: _int(json['down']),
      toGo: _int(json['toGo']),
      drive: drive is Map
          ? (
              number: _int(drive['number']),
              plays: _int(drive['plays']),
              yards: _int(drive['yards']),
            )
          : null,
      lastPlay: _str(json['lastPlay']),
      event: _str(json['event']),
      source: _str(json['source']),
      receipt: _str(json['receipt']),
      requiresBoxEvidence: requireBoxEvidence,
      boxCheckpointAligned: json['boxCheckpointAligned'] is bool
          ? json['boxCheckpointAligned'] as bool : null,
      boxEvidence: Map.unmodifiable({
        for (final e in (json['boxEvidence'] is Map ? json['boxEvidence'] as Map : const {}).entries)
          if (e.value is Map)
            '${e.key}': Map<String, bool>.unmodifiable({
              for (final f in (e.value as Map).entries)
                if (f.value is bool) '${f.key}': f.value as bool,
            }),
      }),
      box: Map.unmodifiable({
        for (final e
            in (json['box'] is Map ? json['box'] as Map : const {}).entries)
          if (e.value is Map)
            '${e.key}': Map<String, double>.unmodifiable({
              for (final s in (e.value as Map).entries)
                '${s.key}': ?_num(s.value),
            }),
      }),
    );
  }
}

/// Which engine ran the reruns, on how many paths, and whether its numbers
/// are still provisional (true until the replay validation passes).
typedef LiveEngine = ({
  String name,
  String? version,
  int? paths,
  double? seconds,
  bool provisional,
});

/// One prop of the pregame reading, re-simulated from the state: its posted
/// line, the over's and under's counts in 100 live sims, and the player's
/// number so far.
typedef LiveProp = ({double line, int? over, int? under, double? soFar});

/// One published rerun on the history chart: the home side's win count.
typedef LiveHistoryPoint = ({
  int stateRevision,
  int period,
  int? clockSeconds,
  int home,
});

/// A count that moved: its words, from and to.
typedef LiveChange = ({String label, num from, num to});

/// What the last rerun moved: from which revision, on what event.
typedef LiveSince = ({
  int? fromRevision,
  String? event,
  List<LiveChange> changes,
});

/// The sims' lines now: the median of the reruns, to the nearest half
/// point. The spread names the team favoured now and its own line.
typedef LiveLines = ({
  String? spreadTeam,
  double? spreadLine,
  double? total,
  double? homePoints,
  double? awayPoints,
});

/// Before kickoff: the published reading's win counts and board lines.
typedef LivePregame = ({
  int? winHome,
  int? winAway,
  String? spreadTeam,
  double? spreadLine,
  double? total,
});

List<LiveChange> _changes(Object? list) => [
  for (final c in list is List ? list : const [])
    if (c is Map &&
        _str(c['label']) != null &&
        c['from'] is num &&
        c['to'] is num)
      (label: c['label'] as String, from: c['from'] as num, to: c['to'] as num),
];

/// What the app reads for a live game (QuantlayLiveSummaryV1): the state the
/// reruns started from, who wins now, the sims' lines, every prop, the win
/// count's history and what the last rerun moved.
@immutable
class LiveSummary {
  const LiveSummary({
    required this.gameId,
    required this.stateRevision,
    required this.state,
    required this.engine,
    required this.winHome,
    required this.winAway,
    required this.tie,
    this.updatedAt,
    this.pregame,
    this.lines,
    this.props = const {},
    this.history = const [],
    this.since,
    this.populationPath,
    this.populationSha256,
    this.sourceKind,
    this.forecastDigest,
    this.provenance = const {},
    this.readouts,
  });
  final String gameId;
  final int stateRevision;
  final DateTime? updatedAt;
  final LiveObservedState state;
  final LiveEngine engine;
  final int? winHome, winAway, tie;
  final LivePregame? pregame;
  final LiveLines? lines;

  /// Every prop of the pregame reading, by its market identity
  /// (`SPECIES:playerId`).
  final Map<String, LiveProp> props;

  /// One point per published rerun, oldest first, from the pregame count.
  final List<LiveHistoryPoint> history;
  final LiveSince? since;

  /// The live population beside the summary (`<rev>.json`, its header's
  /// digest), for counting a pick or a ticket on the same paths.
  final String? populationPath, populationSha256;
  final String? sourceKind, forecastDigest;
  final Map<String, dynamic> provenance;
  final LiveReadoutRef? readouts;
  bool get isMarginal => sourceKind == 'tensorlens_marginal';
  bool get hasJointPopulation => !isMarginal && populationPath != null && populationSha256 != null;

  static const object = 'QuantlayLiveSummaryV1';

  static LiveSummary decode(Map json, {String? gameId, int? stateRevision}) {
    if (json['object'] != object) {
      throw const FormatException('Unknown live summary.');
    }
    final id = _str(json['gameId']);
    final revision = _int(json['stateRevision']);
    if (id == null || revision == null) {
      throw const FormatException('The live summary is incomplete.');
    }
    if ((gameId != null && id != gameId) ||
        (stateRevision != null && revision != stateRevision)) {
      throw const FormatException('The live summary names another state.');
    }
    final state = json['state'];
    if (state is! Map) {
      throw const FormatException('The live summary carries no state.');
    }
    final engine = json['engine'] is Map ? json['engine'] as Map : const {};
    final win = json['win'];
    if (win is! Map) {
      throw const FormatException('The live summary carries no win count.');
    }
    final pregame = json['pregame'], lines = json['lines'];
    final since = json['since'], population = json['population'];
    final sourceKind = _str(json['sourceKind']);
    final marginal = sourceKind == 'tensorlens_marginal';
    final digest = _str(json['forecastDigest']);
    if (marginal && (digest == null || population != null || engine['paths'] != null ||
        state['revision'] != revision || json['source'] is! Map)) {
      throw const FormatException('Invalid marginal live forecast identity.');
    }
    int? number(Object? value, String label) =>
        marginal ? _optionalCount(value, label) : _count(value, label);
    Map? sub(Object? m, String key) =>
        m is Map && m[key] is Map ? m[key] as Map : null;
    return LiveSummary(
      gameId: id,
      stateRevision: revision,
      updatedAt: _time(json['updatedAt']),
      state: LiveObservedState.decode(state, gameId: id, requireBoxEvidence: marginal),
      engine: (
        name: _str(engine['name']) ?? 'hypervolume',
        version: _str(engine['version']),
        paths: _int(engine['paths']),
        seconds: _num(engine['seconds']),
        provisional: engine['provisional'] != false,
      ),
      sourceKind: sourceKind,
      forecastDigest: digest,
      provenance: json['source'] is Map
          ? Map<String, dynamic>.unmodifiable(json['source'] as Map) : const {},
      readouts: marginal && json['readouts'] is Map
          ? LiveReadoutRef.decode(json['readouts'] as Map, gameId: id,
              forecastDigest: digest!, stateRevision: revision) : null,
      winHome: number(win['home'], 'The home win'),
      winAway: number(win['away'], 'The away win'),
      tie: marginal ? _optionalCount(win['tie'], 'The tie')
          : _optionalCount(win['tie'], 'The tie') ?? 0,
      pregame: pregame is Map
          ? (
              winHome: _optionalCount(sub(pregame, 'win')?['home'], 'A win'),
              winAway: _optionalCount(sub(pregame, 'win')?['away'], 'A win'),
              spreadTeam: _str(sub(pregame, 'spread')?['favourite']),
              spreadLine: _num(sub(pregame, 'spread')?['line']),
              total: _num(pregame['total']),
            )
          : null,
      lines: lines is Map
          ? (
              spreadTeam: _str(sub(lines, 'spread')?['team']),
              spreadLine: _num(sub(lines, 'spread')?['line']),
              total: _num(lines['total']),
              homePoints: _num(sub(lines, 'teamTotals')?['home']),
              awayPoints: _num(sub(lines, 'teamTotals')?['away']),
            )
          : null,
      props: Map.unmodifiable({
        for (final e
            in (json['props'] is Map ? json['props'] as Map : const {}).entries)
          // A prop the live box can't count yet (longest rush, interceptions:
          // over and under null, with the engine's reason) is left out, not
          // the whole rerun: the page keeps its pregame count for that line.
          if (e.value is Map &&
              _num((e.value as Map)['line']) != null &&
              (marginal || !((e.value as Map)['over'] == null &&
                  (e.value as Map)['under'] == null)))
            '${e.key}': (
              line: _num((e.value as Map)['line'])!,
              over: number((e.value as Map)['over'], 'A prop over'),
              under: number((e.value as Map)['under'], 'A prop under'),
              soFar: _num((e.value as Map)['soFar']),
            ),
      }),
      history: List.unmodifiable([
        for (final h
            in json['history'] is List ? json['history'] as List : const [])
          if (h is Map &&
              _int(h['stateRevision']) != null &&
              _int(h['period']) != null && (!marginal || h['home'] != null))
            (
              stateRevision: _int(h['stateRevision'])!,
              period: _int(h['period'])!,
              clockSeconds: _int(h['clockSeconds']),
              home: _count(h['home'], 'A history count'),
            ),
      ]),
      since: since is Map
          ? (
              fromRevision: _int(since['fromRevision']),
              event: _str(since['event']),
              changes: List.unmodifiable(_changes(since['changes'])),
            )
          : null,
      populationPath: population is Map ? _str(population['path']) : null,
      populationSha256: population is Map ? _str(population['sha256']) : null,
    );
  }

  /// A side's win count now: `home` or `away` by the reading's codes.
  int? winOf(String team, {required String home}) =>
      team == home ? winHome : winAway;
}

/// The report's versions on the game's Report tab: the pregame report, then
/// the Desk's live report at the end of each quarter, the half and the final.
enum ReportVersion {
  pregame('Pregame', null),
  q1('Q1', 'q1'),
  half('Half', 'half'),
  q3('Q3', 'q3'),
  finalScore('Final', 'final');

  const ReportVersion(this.label, this.asOf);
  final String label;

  /// The file's name under `reports/`; none for the pregame report.
  final String? asOf;

  static ReportVersion? of(String? asOf) =>
      values.where((v) => v.asOf != null && v.asOf == asOf).firstOrNull;

  /// The live versions, in the game's order.
  static const live = [q1, half, q3, finalScore];

  /// Whether the game has reached the end of this version's stretch, so the
  /// Desk may have written it: Q1 once the second quarter is on, the half at
  /// halftime, Q3 once the fourth is on, the final at the final.
  bool reachedBy({required LivePhase phase, int? period}) {
    if (phase == LivePhase.finalScore) return true;
    final p = period ?? 0;
    return switch (this) {
      pregame => true,
      q1 => p >= 2 || phase == LivePhase.halftime,
      half => p >= 3 || phase == LivePhase.halftime,
      q3 => p >= 4,
      finalScore => false,
    };
  }

  /// "at the end of Q1", "at the half" …, as the next report is promised.
  String get when => switch (this) {
    pregame => 'before kickoff',
    q1 => 'at the end of Q1',
    half => 'at the half',
    q3 => 'at the end of Q3',
    finalScore => 'at the final',
  };

  /// "AS OF Q1", "AS OF HALFTIME" …
  String get asOfWords => switch (this) {
    pregame => 'before kickoff',
    q1 => 'as of Q1',
    half => 'as of halftime',
    q3 => 'as of Q3',
    finalScore => 'as of the final',
  };
}

/// The Desk's live report at a quarter break (QuantlayLiveReportV1).
@immutable
class LiveQuarterReport {
  const LiveQuarterReport({
    required this.gameId,
    required this.version,
    required this.headline,
    required this.dek,
    required this.body,
    required this.facts,
    required this.moved,
    this.stateRevision,
    this.writtenAt,
  });
  final String gameId;
  final ReportVersion version;
  final int? stateRevision;
  final DateTime? writtenAt;
  final String headline, dek;
  final List<String> body;

  /// The figures it rests on, as written: `{kind, team, per100, …}`.
  final List<Map<String, dynamic>> facts;
  final List<LiveChange> moved;

  static const object = 'QuantlayLiveReportV1';

  static LiveQuarterReport decode(Map json, {String? gameId, String? asOf}) {
    if (json['object'] != object) {
      throw const FormatException('Unknown live report.');
    }
    final id = _str(json['gameId']);
    final version = ReportVersion.of(json['asOf'] as String?);
    final headline = _str(json['headline']);
    if (id == null || version == null || headline == null) {
      throw const FormatException('The live report is incomplete.');
    }
    if ((gameId != null && id != gameId) ||
        (asOf != null && version.asOf != asOf)) {
      throw const FormatException('The live report names another game.');
    }
    return LiveQuarterReport(
      gameId: id,
      version: version,
      stateRevision: _int(json['stateRevision']),
      writtenAt: _time(json['writtenAt']),
      headline: headline,
      dek: _str(json['dek']) ?? '',
      body: List.unmodifiable([
        for (final p in json['body'] is List ? json['body'] as List : const [])
          ?_str(p),
      ]),
      facts: List.unmodifiable([
        for (final f
            in json['facts'] is List ? json['facts'] as List : const [])
          if (f is Map) Map<String, dynamic>.unmodifiable(f),
      ]),
      moved: List.unmodifiable(_changes(json['moved'])),
    );
  }
}

// ---------------------------------------------------------------------------
// Words the live surfaces share.

/// "6:14" from seconds left in the period.
String liveClockWords(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

/// The period and clock: "Q3 · 6:14", "OT · 4:02", "Halftime", "Final".
String livePeriodWords({
  required LivePhase phase,
  int? period,
  int? clockSeconds,
}) {
  if (phase == LivePhase.halftime) return 'Halftime';
  if (phase == LivePhase.finalScore) return 'Final';
  if (phase == LivePhase.pregame || period == null || period < 1) {
    return 'Kickoff';
  }
  final name = period <= 4 ? 'Q$period' : 'OT';
  return clockSeconds == null
      ? name
      : '$name · ${liveClockWords(clockSeconds)}';
}

/// The side a state names with the ball, as a team code: `HOME` and `AWAY`
/// become [home] and [away]; a team code stays itself.
String? possessionTeam(
  String? possession, {
  required String home,
  required String away,
}) => switch (possession?.toUpperCase()) {
  'HOME' => home,
  'AWAY' => away,
  final code? when code == home || code == away => code,
  _ => null,
};

String _ordinal(int n) => switch (n) {
  1 => '1st',
  2 => '2nd',
  3 => '3rd',
  _ => '${n}th',
};

/// "2nd & 7 at ATL 34", "1st & goal at NO 6", "3rd & 2 at midfield": where
/// the ball is, from yards to the end zone of the team with the ball.
String? downWords({
  int? down,
  int? toGo,
  int? yardline100,
  required String offense,
  required String defense,
}) {
  if (down == null || toGo == null || down < 1 || down > 4) return null;
  final goal = yardline100 != null && toGo >= yardline100;
  final distance = '${_ordinal(down)} & ${goal ? 'goal' : '$toGo'}';
  if (yardline100 == null) return distance;
  final spot = yardline100 == 50
      ? 'midfield'
      : yardline100 > 50
      ? '$offense ${100 - yardline100}'
      : '$defense $yardline100';
  return '$distance at $spot';
}

/// A count's band on the win-only scale: At risk under 40, Even 40–59,
/// Strong 60 or more.
enum LiveBand {
  atRisk('At risk', 'under 40'),
  even('Even', '40–59'),
  strong('Strong', '60+');

  const LiveBand(this.label, this.range);
  final String label, range;

  static LiveBand of(int per100) => per100 < 40
      ? atRisk
      : per100 < 60
      ? even
      : strong;
}

/// Check B (owner 2026-09-30): the reader's cash-out offer as a share of the
/// ticket's payout, beside the sims' count. Computed on the device; nothing
/// typed is sent or stored. "About the same" is within 3 in 100.
@immutable
class CashOutComparison {
  const CashOutComparison._(this.share, this.sims);

  /// The offer as a whole number in 100 of the payout.
  final int share;
  final int sims;

  /// Null until both amounts read as money, the payout above nothing and
  /// the offer not below nothing.
  static CashOutComparison? of({
    required String offer,
    required String payout,
    required int sims,
  }) {
    final o = parseMoney(offer), p = parseMoney(payout);
    if (o == null || p == null || p <= 0 || o < 0) return null;
    return CashOutComparison._((100 * o / p).round(), sims);
  }

  /// "$1,234.50" or "18" as a number; null when it is not one.
  static double? parseMoney(String text) {
    final cleaned = text.replaceAll(RegExp(r'[\s$,£€]'), '');
    if (cleaned.isEmpty) return null;
    final v = double.tryParse(cleaned);
    return v == null || !v.isFinite ? null : v;
  }

  /// `above`, `about the same as` or `below` what the sims give.
  String get words {
    final d = share - sims;
    if (d.abs() <= 3) return 'about the same as';
    return d > 0 ? 'above' : 'below';
  }

  /// The whole sentence: "The offer is above what the sims give this ticket."
  String get sentence => 'The offer is $words what the sims give this ticket.';
}
