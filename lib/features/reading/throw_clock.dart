import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';

/// A passer's clock (QB_TIMING_HYPERVOLUME_V1, in the reading's passer
/// evidence): his throws by seconds from snap to throw, cut into five
/// layers, each with his completion, rating, interception likelihood,
/// yards, depth and who the ball goes to; the throw region, his usual
/// beside where tonight's defensive play-caller puts it; tonight's
/// receivers by when the ball comes to them; and tonight's coaches (the
/// people, on any team): what their defences did to every passer's clock,
/// and his own games against them. History, never mixed with the sims.
@immutable
class ThrowClock {
  const ThrowClock({
    this.usual,
    this.region,
    this.receivers = const [],
    this.coaches = const [],
  });
  final ClockUsual? usual;
  final ThrowRegion? region;
  final List<ReceiverClock> receivers;
  final List<CoachClock> coaches;

  bool get isEmpty => usual == null && region == null && coaches.isEmpty;

  static ThrowClock? decode(Object? value) {
    if (value is! Map) return null;
    final j = Map<String, dynamic>.from(value);
    final c = ThrowClock(
      usual: j['usual'] is Map ? ClockUsual.decode(_map(j['usual'])) : null,
      region: j['region'] is Map ? ThrowRegion.decode(_map(j['region'])) : null,
      receivers: [
        for (final r in _rows(j['receivers'])) ReceiverClock.decode(r),
      ],
      coaches: [for (final r in _rows(j['coaches'])) CoachClock.decode(r)],
    );
    return c.isEmpty ? null : c;
  }
}

/// One clock layer of a set of throws.
@immutable
class ClockLayer {
  const ClockLayer({
    required this.layer,
    required this.short,
    required this.throws,
    required this.per100,
    required this.touchdowns,
    required this.interceptions,
    this.base,
    this.completion,
    this.perAttempt,
    this.rating,
    this.throwsPerGame,
    this.yardsPerGame,
    this.intLikely,
    this.depth,
    this.receivers,
  });

  /// "Under 2 seconds", and its short form for the chart ("<2").
  final String layer, short;
  final int throws, touchdowns, interceptions;

  /// His share of the set's throws in this layer, in 100, and the share
  /// it is read against (the league's, or his usual), in 100.
  final int per100;
  final int? base;

  /// In 100, once the layer has enough throws to say.
  final int? completion;
  final double? perAttempt, rating;

  /// His throws and yards a game from this layer.
  final double? throwsPerGame, yardsPerGame;

  /// Interceptions in 100 throws, shrunk to the league's rate in the layer.
  final double? intLikely;

  /// Where the throws went, in 100: behind the line, 1 to 9, 10 to 19, 20
  /// or more yards; and to whom: WR, TE, RB.
  final List<int>? depth, receivers;

  static ClockLayer decode(Map<String, dynamic> j) => ClockLayer(
    layer: '${j['layer'] ?? ''}',
    short: '${j['short'] ?? ''}',
    throws: _int(j['throws']),
    per100: _int(j['per100']),
    base: _intOrNull(j['base']),
    completion: _intOrNull(j['completion']),
    perAttempt: _num(j['perAttempt']),
    rating: _num(j['rating']),
    throwsPerGame: _num(j['throwsPerGame']),
    yardsPerGame: _num(j['yardsPerGame']),
    touchdowns: _int(j['touchdowns']),
    interceptions: _int(j['interceptions']),
    intLikely: _num(j['intLikely']),
    depth: _ints(j['depth']),
    receivers: _ints(j['receivers']),
  );
}

/// His usual clock over every clocked throw before tonight.
@immutable
class ClockUsual {
  const ClockUsual({
    required this.since,
    required this.until,
    required this.throws,
    required this.quick,
    required this.leagueQuick,
    required this.sacks,
    required this.scrambles,
    required this.dropbacks,
    required this.layers,
    this.medianSeconds,
    this.leagueSeconds,
    this.volume,
    this.deeperWhenHeld,
  });
  final int since, until, throws, quick, leagueQuick;
  final int sacks, scrambles, dropbacks;
  final double? medianSeconds, leagueSeconds;

  /// His region's volume against the league's (1 = as wide), and how much
  /// deeper his throws go the longer he holds the ball (a correlation).
  final double? volume, deeperWhenHeld;
  final List<ClockLayer> layers;

  static ClockUsual decode(Map<String, dynamic> j) {
    final n = _map(j['niche']);
    return ClockUsual(
      since: _int(j['since']),
      until: _int(j['until']),
      throws: _int(j['throws']),
      medianSeconds: _num(j['medianSeconds']),
      leagueSeconds: _num(j['leagueSeconds']),
      quick: _int(j['quick']),
      leagueQuick: _int(j['leagueQuick']),
      sacks: _int(j['sacks']),
      scrambles: _int(j['scrambles']),
      dropbacks: _int(j['dropbacks']),
      volume: _num(n['volume']),
      deeperWhenHeld: _num(n['deeperWhenHeld']),
      layers: [for (final r in _rows(j['layers'])) ClockLayer.decode(r)],
    );
  }
}

/// An outline region: its centre and the lines holding half (inner) and
/// four fifths (outer) of the throws, in (seconds, air yards).
@immutable
class RegionShape {
  const RegionShape({
    required this.center,
    required this.inner,
    required this.outer,
  });
  final Offset center;
  final List<List<Offset>> inner, outer;

  static RegionShape decode(Map<String, dynamic> j) => RegionShape(
    center: _point(j['center']),
    inner: _lines(j['inner']),
    outer: _lines(j['outer']),
  );
}

/// Where his throws land on seconds x air yards: his usual, tonight's (his
/// usual reweighted by what tonight's defensive play-caller did to every
/// passer and by his own games against him) and those games' throws.
@immutable
class ThrowRegion {
  const ThrowRegion({
    required this.seconds,
    required this.air,
    required this.edges,
    required this.usual,
    this.tonight,
    this.coach,
    this.meetings = const [],
    this.meetingThrows = 0,
    this.tonightLayers = const [],
    this.usualLayers = const [],
    this.tonightDepth = const [],
    this.usualDepth = const [],
  });
  final (double, double) seconds, air;
  final List<double> edges;
  final RegionShape usual;
  final RegionShape? tonight;
  final String? coach;
  final List<Offset> meetings;
  final int meetingThrows;

  /// Tonight's and his usual shares by clock layer and by depth, in 100.
  final List<int> tonightLayers, usualLayers, tonightDepth, usualDepth;

  static ThrowRegion decode(Map<String, dynamic> j) {
    final t = j['tonight'] is Map ? _map(j['tonight']) : null;
    (double, double) span(Object? v) {
      final l = v as List? ?? const [0, 1];
      return ((l[0] as num).toDouble(), (l[1] as num).toDouble());
    }

    return ThrowRegion(
      seconds: span(j['seconds']),
      air: span(j['air']),
      edges: [
        for (final e in j['edges'] as List? ?? const []) (e as num).toDouble(),
      ],
      usual: RegionShape.decode(_map(j['usual'])),
      tonight: t == null ? null : RegionShape.decode(t),
      coach: t?['coach'] as String?,
      meetings: _lines([j['meetings']]).firstOrNull ?? const [],
      meetingThrows: _int(t?['meetingThrows']),
      tonightLayers: _ints(t?['layers']) ?? const [],
      usualLayers: _ints(t?['usualLayers']) ?? const [],
      tonightDepth: _ints(t?['depth']) ?? const [],
      usualDepth: _ints(t?['usualDepth']) ?? const [],
    );
  }
}

/// One of tonight's receivers: where his targets fall by clock layer (any
/// passer), his yards a target in each, and how many came from this passer.
@immutable
class ReceiverClock {
  const ReceiverClock({
    required this.id,
    required this.name,
    required this.position,
    required this.targets,
    required this.withHim,
    required this.since,
    required this.per100,
    required this.perTarget,
  });
  final String id, name, position;
  final int targets, withHim, since;
  final List<int> per100;
  final List<double?> perTarget;

  static ReceiverClock decode(Map<String, dynamic> j) => ReceiverClock(
    id: '${j['id'] ?? ''}',
    name: '${j['name'] ?? ''}',
    position: '${j['position'] ?? ''}',
    targets: _int(j['targets']),
    withHim: _int(j['withHim']),
    since: _int(j['since']),
    per100: _ints(j['per100']) ?? const [],
    perTarget: [for (final v in j['perTarget'] as List? ?? const []) _num(v)],
  );
}

/// A box score of a set of dropbacks.
typedef ThrowBox = ({
  int dropbacks,
  int throws,
  int? completion,
  double? perAttempt,
  double? rating,
  int touchdowns,
  int interceptions,
  int sacks,
  int scrambles,
});

ThrowBox _box(Map<String, dynamic> j) => (
  dropbacks: _int(j['dropbacks']),
  throws: _int(j['throws']),
  completion: _intOrNull(j['completion']),
  perAttempt: _num(j['perAttempt']),
  rating: _num(j['rating']),
  touchdowns: _int(j['touchdowns']),
  interceptions: _int(j['interceptions']),
  sacks: _int(j['sacks']),
  scrambles: _int(j['scrambles']),
);

/// Tonight's coach (the defensive play-caller, the head coach, or both in
/// one person) against passers: every passer's clock against his usual,
/// and this passer's own games against the coach.
@immutable
class CoachClock {
  const CoachClock({
    required this.role,
    required this.name,
    required this.team,
    required this.meetings,
    this.everyone,
  });

  /// 'dc' (called the defence), 'hc' (head coach) or 'both'.
  final String role, name, team;
  final CoachEffect? everyone;
  final CoachMeetings meetings;

  static CoachClock decode(Map<String, dynamic> j) => CoachClock(
    role: '${j['role'] ?? ''}',
    name: '${j['name'] ?? ''}',
    team: '${j['team'] ?? ''}',
    everyone: j['everyone'] is Map
        ? CoachEffect.decode(_map(j['everyone']))
        : null,
    meetings: CoachMeetings.decode(_map(j['his'])),
  );
}

/// What a coach's defences did to every passer's clock, against each
/// passer's own usual; intervals are 95% game bootstraps.
@immutable
class CoachEffect {
  const CoachEffect({
    required this.games,
    required this.passers,
    required this.throws,
    required this.since,
    required this.until,
    required this.layers,
    this.seconds,
    this.secondsLow,
    this.secondsHigh,
    this.completion,
    this.completionLow,
    this.completionHigh,
    this.interceptions,
    this.interceptionsExpected,
  });
  final int games, passers, throws, since, until;

  /// Seconds later than usual (negative: sooner).
  final double? seconds, secondsLow, secondsHigh;

  /// At the same clock, completions in 100 above what each passer usually
  /// completes.
  final double? completion, completionLow, completionHigh;
  final double? interceptions, interceptionsExpected;
  final List<({String short, int per100, int expected})> layers;

  static CoachEffect decode(Map<String, dynamic> j) => CoachEffect(
    games: _int(j['games']),
    passers: _int(j['passers']),
    throws: _int(j['throws']),
    since: _int(j['since']),
    until: _int(j['until']),
    seconds: _num(j['seconds']),
    secondsLow: _num(j['secondsLow']),
    secondsHigh: _num(j['secondsHigh']),
    completion: _num(j['completion']),
    completionLow: _num(j['completionLow']),
    completionHigh: _num(j['completionHigh']),
    interceptions: _num(j['interceptions']),
    interceptionsExpected: _num(j['interceptionsExpected']),
    layers: [
      for (final r in _rows(j['layers']))
        (
          short: '${r['short']}',
          per100: _int(r['per100']),
          expected: _int(r['expected']),
        ),
    ],
  );
}

/// His games against a coach (any team the coach was on).
@immutable
class CoachMeetings {
  const CoachMeetings({
    required this.games,
    this.since,
    this.until,
    this.list = const [],
    this.box,
    this.clock,
  });
  final int games;
  final int? since, until;
  final List<({int season, int week, String team, int throws, bool clocked})>
  list;
  final ThrowBox? box;
  final MeetingClock? clock;

  static CoachMeetings decode(Map<String, dynamic> j) => CoachMeetings(
    games: _int(j['games']),
    since: _intOrNull(j['since']),
    until: _intOrNull(j['until']),
    list: [
      for (final r in _rows(j['list']))
        (
          season: _int(r['season']),
          week: _int(r['week']),
          team: '${r['team'] ?? ''}',
          throws: _int(r['throws']),
          clocked: r['clocked'] == true,
        ),
    ],
    box: j['box'] is Map ? _box(_map(j['box'])) : null,
    clock: j['clock'] is Map ? MeetingClock.decode(_map(j['clock'])) : null,
  );
}

/// His clock in the clocked meetings against his usual outside them; the
/// "as often" numbers are how many in 100 random sets of the same number
/// of his other games differ as much.
@immutable
class MeetingClock {
  const MeetingClock({
    required this.throws,
    required this.games,
    required this.overlap,
    required this.layers,
    this.medianSeconds,
    this.usualSeconds,
    this.later,
    this.overlapAsOften,
    this.laterAsOften,
  });
  final int throws, games, overlap;
  final double? medianSeconds, usualSeconds, later;
  final int? overlapAsOften, laterAsOften;
  final List<ClockLayer> layers;

  static MeetingClock decode(Map<String, dynamic> j) => MeetingClock(
    throws: _int(j['throws']),
    games: _int(j['games']),
    medianSeconds: _num(j['medianSeconds']),
    usualSeconds: _num(j['usualSeconds']),
    later: _num(j['later']),
    overlap: _int(j['overlap']),
    overlapAsOften: _intOrNull(j['overlapAsOften']),
    laterAsOften: _intOrNull(j['laterAsOften']),
    layers: [for (final r in _rows(j['layers'])) ClockLayer.decode(r)],
  );
}

Map<String, dynamic> _map(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
int _int(Object? v) => (v as num? ?? 0).toInt();
int? _intOrNull(Object? v) => (v as num?)?.toInt();
double? _num(Object? v) => (v as num?)?.toDouble();
List<int>? _ints(Object? v) =>
    v is List ? [for (final x in v) (x as num? ?? 0).toInt()] : null;
List<Map<String, dynamic>> _rows(Object? v) => [
  for (final x in v as List? ?? const [])
    if (x is Map) Map<String, dynamic>.from(x),
];
Offset _point(Object? v) {
  final l = v as List? ?? const [0, 0];
  return Offset((l[0] as num? ?? 0).toDouble(), (l[1] as num? ?? 0).toDouble());
}

List<List<Offset>> _lines(Object? v) => [
  for (final line in v as List? ?? const [])
    if (line is List) [for (final p in line) _point(p)],
];
