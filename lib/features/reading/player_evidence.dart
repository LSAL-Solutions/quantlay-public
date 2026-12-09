import 'package:flutter/foundation.dart';

import 'throw_clock.dart';

/// The old player sheet's evidence for one player (PLAYER_EVIDENCE_V1, in
/// the reading): his history by the questions his position asks. Receivers:
/// his targets against man and zone, by shell and by route, beside the
/// opponent's coverage. Backs: his carries by the seven lanes beside what
/// the opponent allows there, and against a stacked or light box. Passers:
/// clean and pressured, blitzed or not, off play action, by depth, beside
/// the opponent's blitz rate. History, never mixed with the sims.
@immutable
class PlayerEvidence {
  const PlayerEvidence({
    this.name = '',
    this.position,
    this.team = '',
    this.receiving,
    this.rushing,
    this.passing,
  });

  /// Who he is: every skill player a side simulates has evidence, the ones
  /// with no line posted too.
  final String name, team;
  final String? position;
  final ReceivingEvidence? receiving;
  final RushingEvidence? rushing;
  final PassingEvidence? passing;

  bool get isEmpty => receiving == null && rushing == null && passing == null;

  static PlayerEvidence? decode(Object? value) {
    if (value is! Map) return null;
    Map<String, dynamic>? part(String key) => value[key] is Map
        ? Map<String, dynamic>.from(value[key] as Map)
        : null;
    try {
      final e = PlayerEvidence(
        name: '${value['name'] ?? ''}',
        position: value['position'] as String?,
        team: '${value['team'] ?? ''}',
        receiving: switch (part('receiving')) {
          final r? => ReceivingEvidence.decode(r),
          null => null,
        },
        rushing: switch (part('rushing')) {
          final r? => RushingEvidence.decode(r),
          null => null,
        },
        passing: switch (part('passing')) {
          final p? => PassingEvidence.decode(p),
          null => null,
        },
      );
      return e.isEmpty ? null : e;
    } on Object {
      // Evidence that cannot be read leaves the sheet as it was.
      return null;
    }
  }
}

int _int(Object? v) => (v as num? ?? 0).toInt();
double? _num(Object? v) => (v as num?)?.toDouble();
List<Map<String, dynamic>> _rows(Object? v) => [
  for (final x in v as List? ?? const [])
    if (x is Map) Map<String, dynamic>.from(x),
];

/// Targets, catches, yards, and yards a target once the split is big
/// enough to say.
typedef TargetSplit = ({int targets, int catches, int yards, double? perTarget});

TargetSplit _targets(Object? v) {
  final m = v is Map ? v : const {};
  return (
    targets: _int(m['targets']),
    catches: _int(m['catches']),
    yards: _int(m['yards']),
    perTarget: _num(m['perTarget']),
  );
}

@immutable
class ReceivingEvidence {
  const ReceivingEvidence({
    required this.season,
    required this.vsMan,
    required this.vsZone,
    required this.shells,
    required this.routes,
    required this.opponent,
    this.opponentMan,
    this.opponentShells = const [],
    this.thisSeason,
  });
  final int season;

  /// Last season's coverage; a rookie has none (both splits empty).
  final TargetSplit vsMan, vsZone;
  bool get charted => vsMan.targets + vsZone.targets > 0;

  /// This season's targets: how many, his share of his team's in 100, the
  /// red zone, and week by week.
  final ThisSeasonTargets? thisSeason;
  final List<({String shell, TargetSplit split})> shells;
  final List<({String route, TargetSplit split})> routes;
  final String opponent;

  /// The opponent defence's man share of its charted dropbacks, in 100.
  final int? opponentMan;
  final List<({String shell, int per100})> opponentShells;

  static ReceivingEvidence decode(Map<String, dynamic> j) {
    final o = j['opponent'] is Map ? j['opponent'] as Map : const {};
    return ReceivingEvidence(
      season: _int(j['season']),
      vsMan: _targets(j['vsMan']),
      vsZone: _targets(j['vsZone']),
      shells: [
        for (final s in _rows(j['shells']))
          (shell: '${s['shell']}', split: _targets(s)),
      ],
      routes: [
        for (final s in _rows(j['routes']))
          (route: '${s['route']}', split: _targets(s)),
      ],
      opponent: '${o['team'] ?? ''}',
      opponentMan: (o['man'] as num?)?.toInt(),
      opponentShells: [
        for (final s in _rows(o['shells']))
          (shell: '${s['shell']}', per100: _int(s['per100'])),
      ],
      thisSeason: j['thisSeason'] is Map
          ? ThisSeasonTargets.decode(
              Map<String, dynamic>.from(j['thisSeason'] as Map),
            )
          : null,
    );
  }
}

@immutable
class ThisSeasonTargets {
  const ThisSeasonTargets({
    required this.split,
    required this.games,
    required this.redZoneTargets,
    required this.redZoneTouchdowns,
    required this.weeks,
    this.share,
  });
  final TargetSplit split;
  final int games, redZoneTargets, redZoneTouchdowns;

  /// His share of his team's targets in the games he played, in 100.
  final int? share;
  final List<({int week, int targets})> weeks;

  static ThisSeasonTargets decode(Map<String, dynamic> j) {
    final red = j['redZone'] is Map ? j['redZone'] as Map : const {};
    return ThisSeasonTargets(
      split: _targets(j),
      games: _int(j['games']),
      share: (j['share'] as num?)?.toInt(),
      redZoneTargets: _int(red['targets']),
      redZoneTouchdowns: _int(red['touchdowns']),
      weeks: [
        for (final w in _rows(j['weeks']))
          (week: _int(w['week']), targets: _int(w['targets'])),
      ],
    );
  }
}

/// Carries, and yards a carry once the split is big enough to say.
typedef CarrySplit = ({int carries, double? perCarry});

CarrySplit _carries(Object? v) {
  final m = v is Map ? v : const {};
  return (carries: _int(m['carries']), perCarry: _num(m['perCarry']));
}

@immutable
class RushingEvidence {
  const RushingEvidence({
    required this.since,
    required this.carries,
    required this.lanes,
    required this.opponent,
    required this.opponentSince,
    required this.stacked,
    required this.light,
  });
  final int since, carries;

  /// The seven lanes, left end to right end: his share of carries in 100,
  /// his yards a carry, and what the opponent allows there.
  final List<({String lane, int carries, int per100, double? perCarry, double? allowed})>
  lanes;
  final String opponent;
  final int opponentSince;

  /// Against eight or more in the box, and six or fewer.
  final CarrySplit stacked, light;

  static RushingEvidence decode(Map<String, dynamic> j) {
    final o = j['opponent'] is Map ? j['opponent'] as Map : const {};
    final box = j['box'] is Map ? j['box'] as Map : const {};
    return RushingEvidence(
      since: _int(j['since']),
      carries: _int(j['carries']),
      lanes: [
        for (final l in _rows(j['lanes']))
          (
            lane: '${l['lane']}',
            carries: _int(l['carries']),
            per100: _int(l['per100']),
            perCarry: _num(l['perCarry']),
            allowed: _num(l['allowed']),
          ),
      ],
      opponent: '${o['team'] ?? ''}',
      opponentSince: _int(o['since']),
      stacked: _carries(box['stacked']),
      light: _carries(box['light']),
    );
  }
}

/// Dropbacks, attempts, completion in 100 and yards an attempt once the
/// split is big enough to say, and sacks.
typedef ThrowSplit = ({
  int dropbacks,
  int attempts,
  int? completion,
  double? perAttempt,
  int sacks,
});

ThrowSplit _throws(Object? v) {
  // An absent split (no dropbacks) reads as empty, and the page hides it.
  final m = v is Map ? v : const {};
  return (
    dropbacks: _int(m['dropbacks']),
    attempts: _int(m['attempts']),
    completion: (m['completion'] as num?)?.toInt(),
    perAttempt: _num(m['perAttempt']),
    sacks: _int(m['sacks']),
  );
}

@immutable
class PassingEvidence {
  const PassingEvidence({
    required this.since,
    required this.clean,
    required this.pressured,
    required this.blitzed,
    required this.notBlitzed,
    required this.playAction,
    required this.noPlayAction,
    required this.depth,
    required this.opponent,
    required this.opponentSince,
    this.opponentBlitz,
    this.timing,
  });
  final int since;
  final ThrowSplit clean, pressured, blitzed, notBlitzed;
  final ThrowSplit playAction, noPlayAction;
  final List<({String depth, ThrowSplit split})> depth;
  final String opponent;
  final int opponentSince;

  /// The opponent's blitz share of its charted dropbacks, in 100.
  final int? opponentBlitz;

  /// His clock by time to throw, beside tonight's coaches.
  final ThrowClock? timing;

  static PassingEvidence decode(Map<String, dynamic> j) {
    final o = j['opponent'] is Map ? j['opponent'] as Map : const {};
    return PassingEvidence(
      since: _int(j['since']),
      clean: _throws(j['clean']),
      pressured: _throws(j['pressured']),
      blitzed: _throws(j['blitzed']),
      notBlitzed: _throws(j['notBlitzed']),
      playAction: _throws(j['playAction']),
      noPlayAction: _throws(j['noPlayAction']),
      depth: [
        for (final d in _rows(j['depth']))
          (depth: '${d['depth']}', split: _throws(d)),
      ],
      opponent: '${o['team'] ?? ''}',
      opponentSince: _int(o['since']),
      opponentBlitz: (o['blitz'] as num?)?.toInt(),
      timing: ThrowClock.decode(j['timing']),
    );
  }
}
