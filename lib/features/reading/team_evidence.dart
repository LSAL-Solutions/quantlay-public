import 'package:flutter/foundation.dart';

/// Each side's coaches as the team hypervolumes read them (TEAM_EVIDENCE_V1,
/// in the reading's team, owner 2026-09-29: "do the same thing for team:
/// the OC, DC and HC profile hypervolumes: fronts, coverages, pass routes,
/// run gaps, timeouts, 4th-down aggression"). The offense's calls are keyed
/// to its play-caller and the defense's to its play-caller, on any team they
/// called for (the team is a container, the coach carries the history); the
/// head coach's game management to him; the flags to the team. Every figure
/// sits beside the league's. History, never mixed with the sims.
@immutable
class TeamEvidence {
  const TeamEvidence({this.offense, this.defense, this.coach, this.flags});
  final CallEvidence? offense, defense;
  final CoachEvidence? coach;
  final TeamFlags? flags;

  bool get isEmpty =>
      offense == null && defense == null && coach == null && flags == null;

  static TeamEvidence? decode(Object? value) {
    if (value is! Map) return null;
    T? part<T>(String key, T Function(Map<String, dynamic>) read) =>
        value[key] is Map ? read(Map<String, dynamic>.from(value[key] as Map)) : null;
    try {
      final e = TeamEvidence(
        offense: part('offense', CallEvidence.decode),
        defense: part('defense', CallEvidence.decode),
        coach: part('coach', CoachEvidence.decode),
        flags: part('flags', TeamFlags.decode),
      );
      return e.isEmpty ? null : e;
    } on Object {
      // Evidence that cannot be read leaves the team panel as it was.
      return null;
    }
  }
}

int _int(Object? v) => (v as num? ?? 0).toInt();
int? _intOrNull(Object? v) => (v as num?)?.toInt();
double? _num(Object? v) => (v as num?)?.toDouble();
List<Map<String, dynamic>> _rows(Object? v) => [
  for (final x in v as List? ?? const [])
    if (x is Map) Map<String, dynamic>.from(x),
];

/// Where a coach's games were: a season, its teams (the most games first),
/// the first team's name, and how many games.
typedef CoachedGames = ({
  int season,
  String team,
  String name,
  List<String> teams,
  int games,
});

CoachedGames? _games(Object? v) {
  if (v is! Map) return null;
  return (
    season: _int(v['season']),
    team: '${v['team'] ?? ''}',
    name: '${v['name'] ?? v['team'] ?? ''}',
    teams: [for (final t in v['teams'] as List? ?? const []) '$t'],
    games: _int(v['games']),
  );
}

/// One call against the league: this season's rate and his last season's,
/// each beside the league's that season. `unit` is "%" (in 100 plays of the
/// row's kind) or "s" (seconds).
typedef CallRow = ({
  String key,
  String label,
  String unit,
  double? value,
  double? league,
  double? last,
  double? lastLeague,
});

/// One kind of call's share (a personnel group, a route, a coverage shell,
/// a package), in 100, beside the league's.
typedef MixRow = ({String key, String label, int per100, int league});

List<MixRow> _mix(Object? v) => [
  for (final r in _rows(v))
    (
      key: '${r['key']}',
      label: '${r['label']}',
      per100: _int(r['per100']),
      league: _int(r['league']),
    ),
];

/// Throws by how far the ball travels: the share of his throws, the
/// league's, his yards an attempt and what tonight's opponent allows there.
typedef DepthBand = ({
  String depth,
  int attempts,
  int per100,
  int? league,
  double? perAttempt,
  double? other,
});

/// Runs in one of the seven lanes: the share of the carries, the yards a
/// carry, and the other side's yards there (tonight's defense for an
/// offense, the league for a defense).
typedef TeamLane = ({
  String lane,
  int carries,
  int per100,
  double? perCarry,
  double? other,
});

/// A side's calls: who calls them, the games read (this season's, and his
/// last season's on any team), the calls against the league, and for an
/// offense how far it throws and where it runs; for a defense where the
/// runs against it go. Participation (personnel, routes, coverage,
/// packages) is charted a season late, so it is his last season's.
@immutable
class CallEvidence {
  const CallEvidence({
    required this.caller,
    required this.headCoach,
    required this.rows,
    this.now,
    this.last,
    this.depth = const [],
    this.depthSince,
    this.lanes = const [],
    this.lanesSince,
    this.personnel = const [],
    this.routes = const [],
    this.charted,
    this.man,
    this.shells = const [],
    this.packages = const [],
  });
  final String caller;

  /// The head coach calls these himself.
  final bool headCoach;
  final CoachedGames? now, last;
  final List<CallRow> rows;
  final List<DepthBand> depth;
  final List<TeamLane> lanes;

  /// The season the opponent's (or the league's) side of [depth] and
  /// [lanes] starts.
  final int? depthSince, lanesSince;
  final List<MixRow> personnel, routes;

  /// The season [personnel] and [routes] were charted.
  final int? charted;

  /// A defense's man coverage in 100 dropbacks and the league's, the
  /// season it was charted.
  final ({int season, int per100, int? league})? man;
  final List<MixRow> shells, packages;

  static CallEvidence decode(Map<String, dynamic> m) {
    final depth = m['depth'] is Map ? m['depth'] as Map : const {};
    final lanes = m['lanes'] is Map ? m['lanes'] as Map : const {};
    final coverage = m['coverage'] is Map ? m['coverage'] as Map : null;
    return CallEvidence(
      caller: '${m['caller'] ?? ''}',
      headCoach: m['headCoach'] == true,
      now: _games(m['now']),
      last: _games(m['last']),
      rows: [
        for (final r in _rows(m['rows']))
          (
            key: '${r['key']}',
            label: '${r['label']}',
            unit: '${r['unit'] ?? '%'}',
            value: _num(r['value']),
            league: _num(r['league']),
            last: _num(r['last']),
            lastLeague: _num(r['lastLeague']),
          ),
      ],
      depth: [
        for (final b in _rows(depth['bands']))
          (
            depth: '${b['depth']}',
            attempts: _int(b['attempts']),
            per100: _int(b['per100']),
            league: _intOrNull(b['league']),
            perAttempt: _num(b['perAttempt']),
            other: _num(b['other']),
          ),
      ],
      depthSince: _intOrNull(depth['otherSince']),
      lanes: [
        for (final l in _rows(lanes['lanes']))
          (
            lane: '${l['lane']}',
            carries: _int(l['carries']),
            per100: _int(l['per100']),
            perCarry: _num(l['perCarry']),
            other: _num(l['other']),
          ),
      ],
      lanesSince: _intOrNull(lanes['otherSince']),
      personnel: _mix(m['personnel']),
      routes: _mix(m['routes']),
      charted: _intOrNull(m['charted']),
      man: coverage == null
          ? null
          : (
              season: _int(coverage['season']),
              per100: _int(coverage['man']),
              league: _intOrNull(coverage['manLeague']),
            ),
      shells: _mix(coverage?['shells']),
      packages: _mix(m['packages']),
    );
  }
}

/// The head coach's game management over his last season as a head coach
/// and this season: 4th downs against a league-average coach in the same
/// spots (field, distance, score), long field goals against punts, tries
/// for two against the league at the same scores, early second-half
/// timeouts, the two-minute drill before the half, and running with a late
/// lead.
@immutable
class CoachEvidence {
  const CoachEvidence({
    required this.name,
    this.now,
    this.last,
    this.fourthDowns,
    this.longKicks,
    this.tries,
    this.timeouts,
    this.twoMinute,
    this.lateLead,
  });
  final String name;
  final CoachedGames? now, last;
  final ({int decisions, int went, double leagueWent, int converted})?
  fourthDowns;
  final ({int chances, int kicked, int? league})? longKicks;
  final ({int tries, int twoPoint, double leagueTwoPoint})? tries;
  final ({double perGame, double league})? timeouts;
  final ({double? seconds, double? league})? twoMinute;
  final ({int snaps, int? runs, int? league})? lateLead;

  static CoachEvidence decode(Map<String, dynamic> m) {
    Map? part(String key) => m[key] is Map ? m[key] as Map : null;
    final f = part('fourthDowns'), k = part('longKicks'), t = part('tries');
    final o = part('timeouts'), w = part('twoMinute'), l = part('lateLead');
    return CoachEvidence(
      name: '${m['name'] ?? ''}',
      now: _games(m['now']),
      last: _games(m['last']),
      fourthDowns: f == null
          ? null
          : (
              decisions: _int(f['decisions']),
              went: _int(f['went']),
              leagueWent: _num(f['expected']) ?? 0,
              converted: _int(f['converted']),
            ),
      longKicks: k == null
          ? null
          : (
              chances: _int(k['chances']),
              kicked: _int(k['kicked']),
              league: _intOrNull(k['league']),
            ),
      tries: t == null
          ? null
          : (
              tries: _int(t['tries']),
              twoPoint: _int(t['twoPoint']),
              leagueTwoPoint: _num(t['expected']) ?? 0,
            ),
      timeouts: o == null
          ? null
          : (perGame: _num(o['perGame']) ?? 0, league: _num(o['league']) ?? 0),
      twoMinute: w == null
          ? null
          : (seconds: _num(w['seconds']), league: _num(w['league'])),
      lateLead: l == null
          ? null
          : (
              snaps: _int(l['snaps']),
              runs: _intOrNull(l['runs']),
              league: _intOrNull(l['league']),
            ),
    );
  }
}

/// The team's flags over its last games (the penalty niche's 17), a game,
/// beside the league's.
@immutable
class TeamFlags {
  const TeamFlags({
    required this.games,
    required this.sinceSeason,
    required this.sinceWeek,
    required this.rows,
    required this.yards,
    required this.yardsLeague,
  });
  final int games, sinceSeason, sinceWeek;
  final List<({String key, String label, double perGame, double league})> rows;
  final double yards, yardsLeague;

  static TeamFlags decode(Map<String, dynamic> m) {
    final since = m['since'] is Map ? m['since'] as Map : const {};
    return TeamFlags(
      games: _int(m['games']),
      sinceSeason: _int(since['season']),
      sinceWeek: _int(since['week']),
      rows: [
        for (final r in _rows(m['rows']))
          (
            key: '${r['key']}',
            label: '${r['label']}',
            perGame: _num(r['perGame']) ?? 0,
            league: _num(r['league']) ?? 0,
          ),
      ],
      yards: _num(m['yards']) ?? 0,
      yardsLeague: _num(m['yardsLeague']) ?? 0,
    );
  }
}
