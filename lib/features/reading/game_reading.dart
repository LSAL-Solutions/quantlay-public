/// Tonight's reading of one game (`QuantlayGameReadingV1`): the published
/// translation of the game's simulated population into the words, numbers
/// and pictures the game pages show. The publisher builds it from the same
/// population source the market population was exported from
/// (quantmodel `src/hypervolume/reading.py`), so every number here agrees
/// with the population the page's own counts read.
///
/// Win-only: every chance is a count of simulated games per hundred. A book
/// line only says where a number sits; no price is carried.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../markets/market_contract.dart' show MarketDefinition, measureLabel;

import 'player_evidence.dart';
import 'team_evidence.dart';

/// A lean's side, and the ink that goes with it.
enum LeanSide {
  over,
  under;

  static LeanSide parse(Object? value) => switch (value) {
    'over' => over,
    'under' => under,
    _ => throw const FormatException('Unknown lean side.'),
  };
}

/// Which way one reason points: toward the over, the under, or neither.
enum ReasonDirection {
  over,
  under,
  none;

  static ReasonDirection parse(Object? value) => switch (value) {
    'over' => over,
    'under' => under,
    _ => none,
  };
}

int? _propCount(Object? value) {
  if (value == null) return null;
  if (value is! int || value < 0 || value > 100000) {
    throw const FormatException('Invalid forecast prop count.');
  }
  return value;
}

int _per100(Object? value, String what) {
  if (value is! num || !value.isFinite || value < 0 || value > 100) {
    throw FormatException('$what is not a count per hundred.');
  }
  return value.round();
}

double _number(Object? value, String what) {
  if (value is! num || !value.isFinite) {
    throw FormatException('$what is not a number.');
  }
  return value.toDouble();
}

double? _optionalNumber(Object? value) =>
    value is num && value.isFinite ? value.toDouble() : null;

String _text(Object? value, String what) {
  if (value is! String || value.isEmpty) {
    throw FormatException('$what is missing.');
  }
  return value;
}

List<double> _dots(Object? value, String what) {
  if (value is! List || value.length != 20) {
    throw FormatException('$what does not hold 20 dots.');
  }
  final dots = [for (final v in value) _number(v, what)];
  for (var i = 1; i < dots.length; i++) {
    if (dots[i] < dots[i - 1]) throw FormatException('$what is not sorted.');
  }
  return List.unmodifiable(dots);
}

List<double> _pair(Object? value, String what) {
  if (value is! List || value.length != 2) {
    throw FormatException('$what is not a pair.');
  }
  return List.unmodifiable([_number(value[0], what), _number(value[1], what)]);
}

List<T> _list<T>(Object? value, T Function(Map<String, dynamic>) decode) {
  if (value == null) return const [];
  if (value is! List) throw const FormatException('A list is malformed.');
  return List.unmodifiable([
    for (final v in value) decode(Map<String, dynamic>.from(v as Map)),
  ]);
}

Map<String, int> _sides(Object? value, String what, String home, String away) {
  if (value is! Map) throw FormatException('$what is missing.');
  return Map.unmodifiable({
    home: _per100(value[home], what),
    away: _per100(value[away], what),
  });
}

Map<String, double> _sideNumbers(
  Object? value,
  String what,
  String home,
  String away,
) {
  if (value is! Map) throw FormatException('$what is missing.');
  return Map.unmodifiable({
    home: _number(value[home], what),
    away: _number(value[away], what),
  });
}

/// A spread of simulated values: the middle game, the middle half, the
/// middle 80 (where published) and 20 dots, each dot five games in a
/// hundred.
class ReadingRange {
  const ReadingRange({
    required this.middle,
    required this.likely,
    this.range,
    this.dots,
  });
  final double middle;
  final List<double> likely;
  final List<double>? range;
  final List<double>? dots;

  static ReadingRange decode(Map<String, dynamic> json, String what, {bool marginal = false}) {
    final result = ReadingRange(
      middle: _number(json['middle'], what),
      likely: _pair(json['likely'], what),
      range: json['range'] == null ? null : _pair(json['range'], what),
      dots: json['dots'] == null ? null : _dots(json['dots'], what),
    );
    if (marginal && (result.dots != null || result.likely[0] > result.middle ||
        result.middle > result.likely[1] || (result.range != null &&
        (result.range![0] > result.likely[0] || result.range![1] < result.likely[1])))) {
      throw FormatException('$what has inconsistent quantiles.');
    }
    return result;
  }
}

/// Where the board sits: the consensus spread and total main lines. They
/// place a number; they never price one.
class ReadingBoard {
  const ReadingBoard({this.favourite, this.spread, this.total});
  final String? favourite;
  final double? spread, total;

  static ReadingBoard? decode(Object? value) {
    if (value is! Map) return null;
    final spread = value['spread'];
    return ReadingBoard(
      favourite: spread is Map ? spread['favourite'] as String? : null,
      spread: spread is Map ? _optionalNumber(spread['line']) : null,
      total: _optionalNumber(value['total']),
    );
  }
}

/// One halftime script: how often the game is in it at the half, and who
/// wins from there.
class ReadingScript {
  const ReadingScript({
    required this.key,
    required this.name,
    required this.share,
    required this.sims,
    required this.win,
    required this.finalScore,
  });
  final String key, name;
  final int share, sims;
  final Map<String, int> win;
  final Map<String, double> finalScore;
}

/// A moment that swings the game: how often it happens and the win chance
/// when it does.
class ReadingTipping {
  const ReadingTipping({
    required this.key,
    required this.label,
    required this.share,
    required this.sims,
    required this.win,
  });
  final String key, label;
  final int share, sims;
  final Map<String, int> win;
}

/// One layer's edge: which side it leans to (a team code, or `even`,
/// `none`, `waiting`), how strongly (0 to 1), one sentence with its number,
/// and how much the layer counts in the model ("A lot", "Some", "A little",
/// "Most with backups").
class ReadingEdge {
  const ReadingEdge({
    required this.key,
    required this.name,
    required this.side,
    required this.strength,
    required this.text,
    required this.matters,
    required this.rho,
  });
  final String key, name, side, text, matters;
  final double strength, rho;

  /// Leans to neither team: even, no reading yet, or waiting for data.
  bool get neutral => side == 'even' || side == 'none' || side == 'waiting';
}

class ReadingGame {
  const ReadingGame({
    required this.win,
    required this.tie,
    required this.scoreMiddle,
    required this.total,
    required this.marginDots,
    required this.scripts,
    required this.tipping,
    required this.overtime,
    required this.firstScore,
    required this.edges,
    required this.featured,
    this.shortVersion,
    this.board,
  });
  final Map<String, int> win;
  final int? tie, overtime;
  final Map<String, double> scoreMiddle;
  final ReadingRange? total;

  /// Twenty dots of the away side's final margin (away minus home).
  final List<double> marginDots;
  final List<ReadingScript> scripts;
  final List<ReadingTipping> tipping;
  final Map<String, int> firstScore;
  final ReadingBoard? board;

  /// Every layer's edge, most counted first.
  final List<ReadingEdge> edges;

  /// The props to watch (market identities), strongest lean first.
  final List<String> featured;

  /// One sentence a fan reads first.
  final String? shortVersion;

  static ReadingGame decodeMarginal(
    Map<String, dynamic> json,
    String home,
    String away,
  ) {
    Map<String, int> sides(Object? value) => value == null ? const {} : {
      for (final side in [home, away])
        if ((value as Map)[side] != null)
          side: _per100(value[side], 'A forecast count'),
    };
    if ((json['scripts'] as List? ?? const []).isNotEmpty ||
        (json['tipping'] as List? ?? const []).isNotEmpty ||
        (json['margin'] as Map?)?['dots'] != null) {
      throw const FormatException('Marginal forecasts cannot supply shared paths.');
    }
    return ReadingGame(
      win: sides(json['win']),
      tie: json['tie'] == null ? null : _per100(json['tie'], 'A tie'),
      scoreMiddle: {
        for (final side in [home, away])
          if ((json['scoreMiddle'] as Map?)?[side] != null)
            side: _number(json['scoreMiddle'][side], 'A score'),
      },
      total: json['total'] == null ? null : ReadingRange.decode(
        Map<String, dynamic>.from(json['total'] as Map), 'Total points', marginal: true),
      marginDots: const [],
      scripts: const [],
      tipping: const [],
      overtime: json['overtime'] == null ? null : _per100(json['overtime'], 'Overtime'),
      firstScore: sides(json['firstScore']),
      edges: const [],
      featured: List<String>.from(json['featured'] as List? ?? const []),
      board: ReadingBoard.decode(json['board']),
    );
  }

  static ReadingGame decode(
    Map<String, dynamic> json,
    String home,
    String away,
  ) => ReadingGame(
    win: _sides(json['win'], 'The win chance', home, away),
    tie: _per100(json['tie'] ?? 0, 'The tie chance'),
    scoreMiddle: _sideNumbers(json['scoreMiddle'], 'The score', home, away),
    total: ReadingRange.decode(
      Map<String, dynamic>.from(json['total'] as Map),
      'The total',
    ),
    marginDots: _dots((json['margin'] as Map?)?['dots'], 'The margin'),
    scripts: _list(
      json['scripts'],
      (s) => ReadingScript(
        key: _text(s['key'], 'A script'),
        name: _text(s['name'], 'A script'),
        share: _per100(s['share'], 'A script share'),
        sims: (s['sims'] as num).toInt(),
        win: _sides(s['win'], 'A script win', home, away),
        finalScore: _sideNumbers(s['final'], 'A script final', home, away),
      ),
    ),
    tipping: _list(
      json['tipping'],
      (t) => ReadingTipping(
        key: _text(t['key'], 'A tipping point'),
        label: _text(t['label'], 'A tipping point'),
        share: _per100(t['share'], 'A tipping share'),
        sims: (t['sims'] as num).toInt(),
        win: _sides(t['win'], 'A tipping win', home, away),
      ),
    ),
    overtime: _per100(json['overtime'] ?? 0, 'The overtime chance'),
    firstScore: _sides(json['firstScore'], 'The first score', home, away),
    board: ReadingBoard.decode(json['board']),
    edges: _list(
      json['edges'],
      (e) => ReadingEdge(
        key: _text(e['key'], 'An edge'),
        name: _text(e['name'], 'An edge'),
        side: _text(e['side'], 'An edge side'),
        strength: _number(e['strength'], 'An edge strength'),
        text: _text(e['text'], 'An edge'),
        matters: _text(e['matters'], 'An edge weight'),
        rho: _number(e['rho'] ?? 0, 'An edge weight'),
      ),
    ),
    featured: [for (final f in json['featured'] as List? ?? const []) '$f'],
    shortVersion: json['shortVersion'] as String?,
  );
}

class ReadingReason {
  const ReadingReason({
    required this.layer,
    required this.direction,
    required this.text,
    this.swing,
  });

  /// The model layer the reason names: workload, matchup, game_flow, line.
  final String layer;
  final ReasonDirection direction;
  final String text;

  /// The chance at the two ends the reason moves between, per hundred.
  final List<int>? swing;
}

/// What would flip the call: a scene from tonight's sims, how often it
/// happens, and the over's chance in it.
class ReadingFlip {
  const ReadingFlip({
    required this.scene,
    required this.share,
    required this.sims,
    required this.over,
  });
  final String scene;
  final int share, sims, over;
}

/// A leg that moves with this one in the same simulated games.
class ReadingTogether {
  const ReadingTogether({
    required this.withId,
    required this.withLabel,
    required this.both,
    required this.unrelated,
  });
  final String withId, withLabel;

  /// Both legs hit, per hundred; and what that would be if they were
  /// unrelated.
  final int both, unrelated;
}

/// His past games in this stat, oldest first, against tonight's line.
class ReadingPast {
  const ReadingPast({
    required this.values,
    required this.opponents,
    required this.dates,
    required this.over,
    this.average,
  });
  final List<int> values;
  final List<String> opponents, dates;
  final int over;
  final double? average;
  int get window => values.length;
}

/// His splits from past games: history, never mixed with tonight's sims.
class ReadingSplits {
  const ReadingSplits({
    required this.games,
    required this.since,
    required this.rows,
  });
  final int games, since;
  final List<({String label, int carries, double? perCarry})> rows;
}

class ReadingPlayer {
  const ReadingPlayer({
    required this.id,
    required this.name,
    required this.team,
    this.position,
  });
  final String id, name, team;
  final String? position;
}

class ReadingLean {
  const ReadingLean({
    required this.side,
    required this.per100,
    required this.words,
    required this.over,
    required this.under,
  });
  final LeanSide side;
  final int per100, over, under;

  /// "Strong lean", "Lean" or "Close call": never shown without the number.
  final String words;

  /// The reading's chance words for a side's count (the Rules page's table):
  /// 70 or more in 100 a strong lean, 55 to 69 a lean, under that a close
  /// call. A reading that doesn't carry its words reads them by this.
  static String wordsFor(int per100) => per100 >= 70
      ? 'Strong lean'
      : per100 >= 55
      ? 'Lean'
      : 'Close call';

  /// A close call reads as neither side.
  bool get close => per100 < 55;
}

/// One player prop at the books' main line.
class ReadingProp {
  const ReadingProp({
    required this.id,
    required this.stat,
    required this.words,
    required this.line,
    required this.books,
    required this.booksOf,
    required this.player,
    required this.lean,
    required this.reasons,
    required this.flip,
    required this.together,
    required this.byScript,
    this.range,
    this.past,
    this.splits,
    this.tag,
    this.alternates = const [],
    this.isMarginal = false,
    this.probability,
    this.source = const {},
    this.lineDetails = const {},
    this.target,
    this.marketId,
  });

  /// The market identity the population measures this prop under
  /// (`SPECIES:playerId`).
  final String id;

  /// The backend market its main line is quoted in: what a saved pick of it follows to its settlement.
  final String? marketId;
  final String stat, words;
  final String? target;
  final double? line;

  /// How many of the books quote this main line, of those quoting any.
  final int books, booksOf;
  final ReadingPlayer player;
  final ReadingLean? lean;
  final bool isMarginal;
  final double? probability;
  final Map<String, dynamic> source;
  final Map<String, dynamic> lineDetails;
  int? get per100 => probability == null ? null : (100 * probability!).round();
  bool get available => range != null || probability != null || lean != null;
  final ReadingRange? range;
  final ReadingPast? past;
  final List<ReadingReason> reasons;
  final List<ReadingFlip> flip;
  final ReadingSplits? splits;
  final List<ReadingTogether> together;

  /// The over's chance per hundred in each halftime script, by script key.
  final Map<String, int> byScript;

  /// The one thing that makes this prop worth a look, when there is one.
  final String? tag;

  /// Every other line the books offer him in this stat, lowest first, each
  /// with its over and under per hundred in the same sims and how many books
  /// quote it.
  final List<({double line, int over, int under, int books})> alternates;

  /// A yes-or-no prop (scores a touchdown) has no range and no dots.
  bool get binary => range == null;

  static ReadingProp decodeMarginal(
    Map<String, dynamic> json,
    Map<String, ReadingPlayer> players, {
    Map<String, dynamic>? book,
    Map<String, dynamic> probabilityMethods = const {},
  }) {
    final player = players[json['playerId']];
    if (player == null) throw const FormatException('Unknown forecast player.');
    final stat = _text(json['stat'], 'A forecast stat');
    final target = _text(json['target'], 'A forecast target');
    final probability = json['probability'];
    if (probability != null && (probability is! num ||
        !probability.isFinite || probability < 0 || probability > 1)) {
      throw const FormatException('Invalid forecast count.');
    }
    if ((json['byScript'] as Map? ?? const {}).isNotEmpty ||
        (json['together'] as List? ?? const []).isNotEmpty) {
      throw const FormatException('Unsupported conditional readout.');
    }
    final source = Map<String, dynamic>.from(json['source'] as Map);
    if (source['ordinal'] is! int || source['ordinal'] < 0 ||
        source['status'] is! String) {
      throw const FormatException('Missing forecast row provenance.');
    }
    final range = json['range'] == null ? null : ReadingRange.decode(
      Map<String, dynamic>.from(json['range'] as Map), 'A forecast range', marginal: true);
    if (range?.dots != null || (range != null && probability != null)) {
      throw const FormatException('Invalid marginal forecast distribution.');
    }
    final line = json['line'] == null ? null : _number(json['line'], 'A book line');
    final details = Map<String, dynamic>.from(json['lineDetails'] as Map? ?? const {});
    ReadingLean? lean;
    var books = 0, booksOf = 0;
    if (line != null || json['lean'] != null || details.isNotEmpty) {
      if (line == null || book == null || book['sha256'] is! String ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(book['sha256']) ||
          book['asOf'] is! String || DateTime.tryParse(book['asOf']) == null ||
          book['revision'] is! String || book['revision'].isEmpty ||
          !const {'before', 'after', 'unknown', 'at', 'before_query', 'after_query', 'at_query'}.contains(book['sourceTimeRelation'])) {
        throw const FormatException('A book line has no pinned source.');
      }
      final ordinals = details['offerOrdinals'];
      if (ordinals is! List || ordinals.isEmpty ||
          ordinals.any((v) => v is! int || v < 0) ||
          ordinals.toSet().length != ordinals.length) {
        throw const FormatException('A book line has no offer references.');
      }
      for (final side in const ['over', 'under', 'push']) {
        final d = details[side];
        if (d is! Map || probabilityMethods[d['method']] is! String) {
          throw const FormatException('Unknown marginal line method.');
        }
        final low = _number(d['lower'], 'A line bound');
        final high = _number(d['upper'], 'A line bound');
        final value = d['value'] == null ? null : _number(d['value'], 'A line value');
        if (low < 0 || high > 1 || low > high ||
            (value != null && (value < low - 1e-9 || value > high + 1e-9)) ||
            (value != null && d['status'] != 'available') ||
            (value == null && d['status'] == 'available')) {
          throw const FormatException('Invalid marginal line bounds.');
        }
      }
      final b = json['books'], all = json['booksOf'];
      if (b is! int || all is! int || b < 1 || all < b) {
        throw const FormatException('Invalid book coverage.');
      }
      books = b; booksOf = all;
      if (json['lean'] case final Map l) {
        final over = _number(l['over'], 'An over readout');
        final under = _number(l['under'], 'An under readout');
        final per100 = _number(l['per100'], 'A line readout');
        final side = LeanSide.parse(l['side']);
        final dv = (details['over'] as Map)['value'];
        final uv = (details['under'] as Map)['value'];
        if (dv is! num || uv is! num || over < 0 || under < 0 ||
            over > 100 || under > 100 || (over - 100 * dv).abs() > 1e-7 ||
            (under - 100 * uv).abs() > 1e-7 ||
            (per100 - (side == LeanSide.over ? over : under)).abs() > 1e-7) {
          throw const FormatException('A line readout disagrees with its source.');
        }
        lean = ReadingLean(side: side, per100: per100.round(),
          words: '', over: over.round(), under: under.round());
      }
    }
    return ReadingProp(
      id: _text(json['id'], 'A forecast row'),
      stat: stat,
      words: target == 'defensive_interceptions' ? 'defensive interceptions' : measureLabel(stat).toLowerCase(),
      target: target,
      line: line, books: books, booksOf: booksOf, player: player, lean: lean,
      lineDetails: Map.unmodifiable(details),
      reasons: const [], flip: const [], together: const [], byScript: const {},
      range: range,
      isMarginal: true,
      probability: probability == null ? null : (probability as num).toDouble(),
      source: Map.unmodifiable(source),
    );
  }

  static ReadingProp decode(Map<String, dynamic> json) {
    final player = Map<String, dynamic>.from(json['player'] as Map);
    final lean = Map<String, dynamic>.from(json['lean'] as Map);
    final past = json['past'] as Map?;
    final splits = json['splits'] as Map?;
    return ReadingProp(
      id: _text(json['id'], 'A prop'),
      stat: _text(json['stat'], 'A prop stat'),
      words: _text(json['words'], 'A prop stat'),
      line: _number(json['line'], 'A prop line'),
      books: (json['books'] as num? ?? 0).toInt(),
      booksOf: (json['booksOf'] as num? ?? 0).toInt(),
      player: ReadingPlayer(
        id: _text(player['id'], 'A player'),
        name: _text(player['name'], 'A player'),
        team: _text(player['team'], 'A player team'),
        position: player['position'] as String?,
      ),
      lean: ReadingLean(
        side: LeanSide.parse(lean['side']),
        per100: _per100(lean['per100'], 'A lean'),
        words: _text(lean['words'], 'A lean'),
        over: _per100(lean['over'], 'A lean'),
        under: _per100(lean['under'], 'A lean'),
      ),
      range: json['range'] == null
          ? null
          : ReadingRange.decode(
              Map<String, dynamic>.from(json['range'] as Map),
              'A prop range',
            ),
      alternates: [
        for (final a in json['alternates'] as List? ?? const [])
          (
            line: _number((a as Map)['line'], 'An alternate line'),
            over: _per100(a['over'], 'An alternate'),
            under: _per100(a['under'], 'An alternate'),
            books: (a['books'] as num? ?? 0).toInt(),
          ),
      ],
      past: past == null
          ? null
          : ReadingPast(
              values: [
                for (final v in past['values'] as List) (v as num).toInt(),
              ],
              opponents: [for (final v in past['opponents'] as List) '$v'],
              dates: [for (final v in past['dates'] as List) '$v'],
              over: (past['over'] as num? ?? 0).toInt(),
              average: _optionalNumber(past['avg']),
            ),
      reasons: _list(
        json['reasons'],
        (r) => ReadingReason(
          layer: _text(r['layer'], 'A reason'),
          direction: ReasonDirection.parse(r['dir']),
          text: _text(r['text'], 'A reason'),
          swing: r['swing'] is List
              ? [for (final v in r['swing'] as List) _per100(v, 'A swing')]
              : null,
        ),
      ),
      flip: _list(
        json['flip'],
        (f) => ReadingFlip(
          scene: _text(f['scene'], 'A flip'),
          share: _per100(f['share'], 'A flip share'),
          sims: (f['sims'] as num).toInt(),
          over: _per100(f['over'], 'A flip chance'),
        ),
      ),
      splits: splits == null
          ? null
          : ReadingSplits(
              games: (splits['games'] as num).toInt(),
              since: (splits['since'] as num).toInt(),
              rows: [
                for (final r in splits['rows'] as List)
                  (
                    label: '${(r as Map)['label']}',
                    carries: (r['carries'] as num).toInt(),
                    perCarry: _optionalNumber(r['perCarry']),
                  ),
              ],
            ),
      byScript: {
        for (final e in (json['byScript'] as Map? ?? const {}).entries)
          '${e.key}': _per100(e.value, 'A script chance'),
      },
      tag: json['tag'] as String?,
      together: _list(
        json['together'],
        (t) => ReadingTogether(
          withId: _text(t['withId'], 'A together leg'),
          withLabel: _text(t['withLabel'], 'A together leg'),
          both: _per100(t['both'], 'A together chance'),
          unrelated: _per100(t['unrelated'], 'A together chance'),
        ),
      ),
    );
  }
}

/// A rate per hundred, tonight's against the league's.
typedef ReadingRate = ({double tonight, double league});

ReadingRate? _rate(Object? value) {
  if (value is! List || value.length != 2) return null;
  final a = _optionalNumber(value[0]), b = _optionalNumber(value[1]);
  return a == null || b == null ? null : (tonight: a, league: b);
}

/// A threshold found in 2023–24 that the model watches but never folds into
/// a chance.
class ReadingWatch {
  const ReadingWatch({
    required this.key,
    required this.name,
    required this.unit,
    required this.threshold,
    required this.value,
    required this.past,
  });
  final String key, name, unit;
  final double threshold, value;

  /// Tonight's value sits past the threshold.
  final bool past;
}

/// One side of the game: its offence against the other's defence.
class ReadingTeam {
  const ReadingTeam({
    required this.team,
    required this.name,
    required this.vs,
    required this.points,
    required this.touchdowns,
    required this.plays,
    required this.passPer100,
    required this.carries,
    required this.targets,
    required this.rates,
    required this.watch,
    this.quarterback,
    this.staff,
    this.opponentDefense,
    this.evidence,
  });
  final String team, name, vs;
  final ReadingRange? points, touchdowns;
  final double? plays, carries, targets;
  final int? passPer100;

  /// Touchdowns per 100 drives, big plays, sacks, interceptions and lost
  /// fumbles per 100 plays: tonight's matchup against the league. A rate
  /// the publisher could not read is absent.
  final Map<String, ReadingRate> rates;
  final ({String starter, double touchdownRate})? quarterback;
  final ({String? headCoach, String? offense, String? defense})? staff;

  /// The defence this side faces, this season: yards allowed a game and
  /// its rank of 32 (1 = fewest).
  final ({int games, double rush, int rushRank, double pass, int passRank})?
  opponentDefense;
  final List<ReadingWatch> watch;

  /// The side's coaches as the team hypervolumes read them: its calls, its
  /// head coach's game management and its flags (TEAM_EVIDENCE_V1).
  final TeamEvidence? evidence;

  static ReadingTeam decodeMarginal(Map<String, dynamic> json) => ReadingTeam(
    team: _text(json['team'], 'A team'),
    name: _text(json['name'], 'A team name'),
    vs: _text(json['vs'], 'An opponent'),
    points: json['points'] == null ? null : ReadingRange.decode(
      Map<String, dynamic>.from(json['points'] as Map), 'Team points', marginal: true),
    touchdowns: json['touchdowns'] == null ? null : ReadingRange.decode(
      Map<String, dynamic>.from(json['touchdowns'] as Map), 'Team touchdowns', marginal: true),
    plays: _optionalNumber(json['plays']),
    carries: _optionalNumber(json['carries']),
    targets: _optionalNumber(json['targets']),
    passPer100: json['passPer100'] == null ? null : _per100(json['passPer100'], 'Pass share'),
    rates: const {}, watch: const [],
  );

  static ReadingTeam decode(Map<String, dynamic> json) {
    final rates = Map<String, dynamic>.from(json['rates'] as Map? ?? const {});
    final qb = json['qb'] as Map?;
    final staff = json['staff'] as Map?;
    final defense = json['opponentDefense'] as Map?;
    return ReadingTeam(
      team: _text(json['team'], 'A team'),
      name: _text(json['name'], 'A team name'),
      vs: _text(json['vs'], 'An opponent'),
      points: ReadingRange.decode(
        Map<String, dynamic>.from(json['points'] as Map),
        'Team points',
      ),
      touchdowns: ReadingRange.decode(
        Map<String, dynamic>.from(json['touchdowns'] as Map),
        'Team touchdowns',
      ),
      plays: _number(json['plays'], 'Plays'),
      passPer100: _per100(json['passPer100'], 'Pass share'),
      carries: _number(json['carries'], 'Carries'),
      targets: _number(json['targets'], 'Targets'),
      rates: Map.unmodifiable({
        for (final e in rates.entries) e.key: ?_rate(e.value),
      }),
      quarterback: qb == null
          ? null
          : (
              starter: _text(qb['starter'], 'A starter'),
              touchdownRate: _number(qb['tdRateX'], 'A starter rate'),
            ),
      staff: staff == null
          ? null
          : (
              headCoach: staff['hc'] as String?,
              offense: staff['oc'] as String?,
              defense: staff['dc'] as String?,
            ),
      opponentDefense: defense == null
          ? null
          : (
              games: (defense['games'] as num).toInt(),
              rush: _number(defense['rush'], 'Rush allowed'),
              rushRank: (defense['rushRank'] as num).toInt(),
              pass: _number(defense['passYards'], 'Pass allowed'),
              passRank: (defense['passRank'] as num).toInt(),
            ),
      watch: _list(
        json['watch'],
        (w) => ReadingWatch(
          key: _text(w['key'], 'A watch row'),
          name: _text(w['name'], 'A watch row'),
          unit: _text(w['unit'], 'A watch unit'),
          threshold: _number(w['threshold'], 'A watch threshold'),
          value: _number(w['value'], 'A watch value'),
          past: w['past'] == true,
        ),
      ),
      evidence: TeamEvidence.decode(json['evidence']),
    );
  }
}

/// The held-out 2025 check.
class ReadingRecord {
  const ReadingRecord({
    required this.season,
    required this.games,
    required this.playerWorkloads,
    required this.summary,
    this.miss,
    this.checks = const [],
  });
  final int season, games;
  final String playerWorkloads, summary;
  final String? miss;

  /// What landed where the model said ([ReadingCheck.ok]) and every miss,
  /// each a subject and the rest of its sentence, from the season's receipt.
  final List<ReadingCheck> checks;
}

class ReadingCheck {
  const ReadingCheck({
    required this.ok,
    required this.subject,
    required this.text,
  });
  final bool ok;
  final String subject, text;
}

/// Which side of its line a settled prop landed on.
enum PropOutcome { over, under, push, voided }

/// What happened, beside what the reading said (the publisher's
/// `settlement`): the final by period and each prop's value. Provisional is
/// ESPN's box score; official is the league's record (nflverse). A prop of a
/// player who did not play is void, as books settle it.
class ReadingSettlement {
  const ReadingSettlement({
    required this.official,
    required this.source,
    required this.home,
    required this.away,
    required this.overtime,
    required this.periods,
    required this.values,
    this.at,
  });
  final bool official, overtime;
  final String source;
  final DateTime? at;

  /// The final score, by side and by period (per period, not running).
  final int home, away;
  final List<({int home, int away})> periods;

  /// Each prop's value, keyed by prop id; null when its player did not play.
  final Map<String, double?> values;

  /// The halftime score as the reading's scripts read it: the away side's
  /// lead after two periods.
  int? get awayLeadAtHalf => periods.length < 2
      ? null
      : periods[0].away + periods[1].away - periods[0].home - periods[1].home;

  /// The reading's halftime script this game played out (its `scripts` keys).
  String? get halftimeScript {
    final lead = awayLeadAtHalf;
    if (lead == null) return null;
    return lead >= 4
        ? 'away_lead_half'
        : lead <= -4
        ? 'home_lead_half'
        : 'close_half';
  }

  PropOutcome? outcome(ReadingProp p) {
    if (!values.containsKey(p.id) || p.line == null) return null;
    final v = values[p.id];
    if (v == null) return PropOutcome.voided;
    return v > p.line!
        ? PropOutcome.over
        : v < p.line!
        ? PropOutcome.under
        : PropOutcome.push;
  }

  /// Whether the lean went the way it leaned; null for a push or a void.
  bool? leanHeld(ReadingProp p) => switch (outcome(p)) {
    PropOutcome.over => p.lean == null ? null : p.lean!.side == LeanSide.over,
    PropOutcome.under => p.lean == null ? null : p.lean!.side == LeanSide.under,
    _ => null,
  };

  static ReadingSettlement? decode(Object? json) {
    if (json is! Map) return null;
    final f = json['final'];
    if (f is! Map) return null;
    final status = json['status'];
    if (status != 'official' && status != 'provisional') {
      throw const FormatException('Unknown settlement status.');
    }
    return ReadingSettlement(
      official: status == 'official',
      source: '${json['source']}',
      at: DateTime.tryParse('${json['at']}'),
      home: (f['home'] as num).toInt(),
      away: (f['away'] as num).toInt(),
      overtime: f['overtime'] == true,
      periods: [
        for (final q in f['periods'] as List? ?? const [])
          (
            home: ((q as Map)['home'] as num).toInt(),
            away: (q['away'] as num).toInt(),
          ),
      ],
      values: {
        for (final e in (json['props'] as Map? ?? const {}).entries)
          '${e.key}': switch ((e.value as Map)['value']) {
            final num v when (e.value as Map)['played'] != false =>
              v.toDouble(),
            _ => null,
          },
      },
    );
  }
}

/// Tonight's board: the books' lines on it, how many the site's population
/// answers (the market kernel's own rule, counted by the publisher), and the
/// families they fall in, most lines first.
class ReadingCoverage {
  const ReadingCoverage({
    required this.books,
    required this.lines,
    required this.answered,
    required this.families,
  });
  final int books, lines, answered;
  final List<({String label, int lines})> families;

  static ReadingCoverage? decode(Object? json) {
    if (json is! Map) return null;
    final books = json['books'], lines = json['lines'];
    final answered = json['answered'];
    if (books is! int || lines is! int || answered is! int) return null;
    if (books <= 0 || lines <= 0 || answered < 0 || answered > lines) {
      throw const FormatException('The board count is malformed.');
    }
    return ReadingCoverage(
      books: books,
      lines: lines,
      answered: answered,
      families: [
        for (final f in json['families'] as List? ?? const [])
          (label: '${(f as Map)['label']}', lines: (f['lines'] as num).toInt()),
      ],
    );
  }
}

/// The four rings of the between-team read, from the line out.
enum MatchupRingKind {
  line,
  run,
  pocket,
  coverage;

  static MatchupRingKind parse(Object? value) => switch (value) {
    'line' => line,
    'run' => run,
    'pocket' => pocket,
    'coverage' => coverage,
    _ => throw const FormatException('Unknown matchup ring.'),
  };
}

/// A measure's football unit: a share (0 to 1), yards or seconds.
enum MatchupUnit {
  share,
  yards,
  seconds,
  number;

  static MatchupUnit parse(Object? value) => switch (value) {
    'pct' => share,
    'yds' => yards,
    'sec' => seconds,
    _ => number,
  };
}

/// A football number behind a ring: the offence's usual, what the defence
/// usually allows, this matchup and the league, in the measure's own unit.
class MatchupMeasure {
  const MatchupMeasure({
    required this.key,
    required this.label,
    required this.unit,
    this.offence,
    this.defence,
    this.matchup,
    this.league,
    this.offenceWantsHigher,
  });
  final String key, label;
  final MatchupUnit unit;
  final double? offence, defence, matchup, league;

  /// Whether more of it suits the offence; null when the reading does not
  /// say.
  final bool? offenceWantsHigher;
}

/// One ring: what meets there, and its push on the offence's points
/// against an average matchup, in parts: the offence's usual, what the
/// defence usually allows, and what the rings inside it carry out.
class MatchupRing {
  const MatchupRing({
    required this.kind,
    required this.label,
    required this.offencePts,
    required this.defencePts,
    required this.carriedPts,
    required this.pts,
    required this.measures,
    this.offenceUnit,
    this.defenceUnit,
    this.untracked = 0,
  });
  final MatchupRingKind kind;

  /// "At the line", "Run game", "In the pocket", "In coverage".
  final String label;

  /// What meets here, in reader words ("Offensive line", "Pass rush and
  /// front").
  final String? offenceUnit, defenceUnit;
  final double offencePts, defencePts, carriedPts;

  /// The ring's net push: offencePts + defencePts + carriedPts.
  final double pts;

  /// Two or three football numbers behind the ring; empty while the
  /// reading has none.
  final List<MatchupMeasure> measures;

  /// The share of this ring's usage read from a prior (rookies, new
  /// players), 0 to 1.
  final double untracked;

  /// How far the ring reaches either side of an average matchup when parts
  /// that push the same way stack.
  double get reach {
    var up = 0.0, down = 0.0;
    for (final v in [offencePts, defencePts, carriedPts]) {
      if (v > 0) up += v;
      if (v < 0) down -= v;
    }
    return math.max(math.max(up, down), pts.abs());
  }
}

/// One offence against the other side's defence, the four rings from the
/// line out.
class MatchupDirection {
  const MatchupDirection({
    required this.offence,
    required this.defence,
    required this.totalPts,
    required this.rings,
  });
  final String offence, defence;

  /// The sum of the rings' pushes: this matchup against an average one.
  final double totalPts;
  final List<MatchupRing> rings;
}

/// Where each offence's points come from in this matchup (`matchupRings`,
/// docs/handoffs/matchup-rings.md): each offence against the other's
/// defence, ring by ring from the line out, in points against an average
/// matchup. It explains the matchup; it is not a pick and carries no score.
/// Optional: older weeks and failed builds have none, and a block that
/// breaks the contract is left out, never the reading.
class MatchupRings {
  const MatchupRings({
    required this.directions,
    this.version = 1,
    this.asOf,
    this.throughSeason,
    this.throughWeeks = const [],
    this.provisional = false,
    this.note,
  });
  final int version;

  /// Kickoff: only games strictly before it were read.
  final DateTime? asOf;
  final int? throughSeason;
  final List<int> throughWeeks;
  final bool provisional;
  final String? note;

  /// Home offence first, then away, as published.
  final List<MatchupDirection> directions;

  /// The widest reach of any ring either way: the one scale every bar
  /// shares.
  double get reach {
    var most = 0.0;
    for (final d in directions) {
      for (final r in d.rings) {
        most = math.max(most, r.reach);
      }
    }
    return most;
  }

  /// The direction with [offence] on the ball.
  MatchupDirection? forOffence(String offence) {
    for (final d in directions) {
      if (d.offence == offence) return d;
    }
    return null;
  }

  static const _rings = 4;

  /// Parts and sums agree within the contract's 0.05, with room for the
  /// published rounding.
  static const _slack = .075;

  static MatchupRings? decode(
    Object? json, {
    required String home,
    required String away,
  }) {
    if (json is! Map) return null;
    try {
      return _decode(Map<String, dynamic>.from(json), home, away);
    } on Object catch (error) {
      // A block that breaks the contract is left out; the section shows
      // its waiting state and the rest of the reading stands.
      if (kDebugMode) debugPrint('matchupRings left out: $error');
      return null;
    }
  }

  static MatchupRings _decode(
    Map<String, dynamic> json,
    String home,
    String away,
  ) {
    if ((json['version'] ?? 1) != 1) {
      throw const FormatException('Unknown matchupRings version.');
    }
    final through = json['through'];
    final directions = [
      for (final d in json['directions'] as List)
        _direction(Map<String, dynamic>.from(d as Map)),
    ];
    if (directions.length != 2 ||
        {for (final d in directions) d.offence}.length != 2 ||
        !directions.every(
          (d) =>
              (d.offence == home && d.defence == away) ||
              (d.offence == away && d.defence == home),
        )) {
      throw const FormatException('The matchup rings name other teams.');
    }
    return MatchupRings(
      version: 1,
      asOf: DateTime.tryParse('${json['asOf']}'),
      throughSeason: through is Map
          ? (through['season'] as num?)?.toInt()
          : null,
      throughWeeks: [
        if (through is Map)
          for (final w in through['weeks'] as List? ?? const [])
            (w as num).toInt(),
      ],
      provisional: json['provisional'] == true,
      note: switch (json['note']) {
        final String n when n.trim().isNotEmpty => n.trim(),
        _ => null,
      },
      directions: List.unmodifiable(directions),
    );
  }

  static MatchupDirection _direction(Map<String, dynamic> json) {
    final byKind = <MatchupRingKind, MatchupRing>{};
    for (final r in json['rings'] as List) {
      final ring = _ring(Map<String, dynamic>.from(r as Map));
      if (byKind.containsKey(ring.kind)) {
        throw const FormatException('A matchup ring repeats.');
      }
      byKind[ring.kind] = ring;
    }
    if (byKind.length != _rings) {
      throw const FormatException('A matchup direction lacks a ring.');
    }
    // From the line out, whatever order they were written in.
    final rings = [for (final k in MatchupRingKind.values) byKind[k]!];
    final total = _number(json['totalPts'], 'A matchup total');
    final sum = rings.fold<double>(0, (s, r) => s + r.pts);
    if ((sum - total).abs() > _slack) {
      throw const FormatException('The matchup rings do not add up.');
    }
    return MatchupDirection(
      offence: _text(json['offence'], 'A matchup offence'),
      defence: _text(json['defence'], 'A matchup defence'),
      totalPts: total,
      rings: List.unmodifiable(rings),
    );
  }

  static MatchupRing _ring(Map<String, dynamic> json) {
    final ring = MatchupRing(
      kind: MatchupRingKind.parse(json['ring']),
      label: _text(json['label'], 'A matchup ring'),
      offenceUnit: json['offenceUnit'] as String?,
      defenceUnit: json['defenceUnit'] as String?,
      offencePts: _number(json['offencePts'], 'A ring part'),
      defencePts: _number(json['defencePts'], 'A ring part'),
      carriedPts: _number(json['carriedPts'] ?? 0, 'A ring part'),
      pts: _number(json['pts'], 'A ring'),
      untracked: (_optionalNumber(json['untracked']) ?? 0).clamp(0.0, 1.0),
      measures: _list(
        json['measures'],
        (m) => MatchupMeasure(
          key: _text(m['key'], 'A ring measure'),
          label: _text(m['label'], 'A ring measure'),
          unit: MatchupUnit.parse(m['unit']),
          offence: _optionalNumber(m['offence']),
          defence: _optionalNumber(m['defence']),
          matchup: _optionalNumber(m['matchup']),
          league: _optionalNumber(m['league']),
          offenceWantsHigher: m['offenceWantsHigher'] as bool?,
        ),
      ),
    );
    final parts = ring.offencePts + ring.defencePts + ring.carriedPts;
    if ((parts - ring.pts).abs() > _slack) {
      throw const FormatException('A matchup ring does not add up.');
    }
    return ring;
  }
}

@immutable
class ReadingPropsRef {
  const ReadingPropsRef({required this.key, required this.forecastDigest, required this.horizon,
    required this.propsCount, this.lines, this.file});

  /// What names the deferred rows: the backend forecast they belong to, or a saved file's digest.
  final String key;
  final String forecastDigest, horizon;
  final int propsCount;

  /// The rows' saved file, for bundled readings: its name, size and digest.
  final ({String path, String sha256, int bytes})? file;

  /// How much of the books' board the deferred rows answer; none from a
  /// publisher that does not count it yet.
  final LineCoverage? lines;
}

/// How much of the books' board a forecast answers, as its summary carries
/// it so a first read needs no rows (the landing never loads them): the
/// players with at least one main book line, and the forecasts that carry
/// one; from the backend, how far the sims lean at those lines too.
@immutable
class LineCoverage {
  const LineCoverage({required this.players, required this.props, this.leans});
  final int players, props;

  /// Each priced over/under prop's lean at its main line, in 100 (yes/no props left out, as a reading's strong
  /// calls leave them): the week's strong calls without reading every row. None when the summary does not carry
  /// them; the reading's own props say then.
  final List<int>? leans;

  /// The summary's `propsRef.lines`: none when absent; refused when it
  /// cannot describe [propsCount] rows (more lined players than lined rows,
  /// or more lined rows than rows).
  static LineCoverage? decode(Object? json, {required int propsCount}) {
    if (json == null) return null;
    final players = json is Map ? json['players'] : null;
    final props = json is Map ? json['props'] : null;
    if (players is! int || props is! int || players < 0 || props < players ||
        props > propsCount) {
      throw const FormatException('Invalid line coverage.');
    }
    return LineCoverage(players: players, props: props);
  }
}

/// One book line of a game or team market, read out by the forecast: its
/// exact event, the forecast's chance it holds, and whether it is the line
/// most books call main. A backend reading carries every such line of the
/// game, both teams and every horizon, whichever engine made the forecast;
/// the page files them into Game lines, Game props, Halves and Quarters
/// ([GameMarkets.file]) as it filed the books' offers before.
@immutable
class ReadingMarketLine {
  const ReadingMarketLine({
    required this.definition,
    required this.chance,
    this.main = false,
  });
  final MarketDefinition definition;

  /// The chance, in [0, 1], that the line's question holds.
  final double chance;
  final bool main;
}

class GameReading {
  const GameReading({
    required this.gameId,
    required this.season,
    required this.week,
    required this.home,
    required this.away,
    required this.sims,
    required this.populationSha256,
    required this.game,
    required this.props,
    required this.teams,
    required this.record,
    required this.gaps,
    this.forecastDigest,
    this.propsCount,
    this.propsRef,
    this.coverage,
    this.settlement,
    this.players = const {},
    this.matchupRings,
    this.source = const {},
    this.horizon = 'fullGame',
    this.availability = const {},
    this.playerIdentities = const {},
    this.methods = const {},
    this.forecastMetadata = const {},
    this.marketLines = const [],
  });
  final String gameId, home, away;
  final String? populationSha256;
  final int season, week;
  final int? sims;
  /// Complete displayed row count from the same forecast's metadata.
  final int? propsCount;
  final ReadingPropsRef? propsRef;
  bool get propsLoaded => propsRef == null;
  final Map<String, dynamic> source;
  final String horizon;
  final Map<String, String> availability;
  final Map<String, ReadingPlayer> playerIdentities;
  final Map<String, dynamic> methods;
  /// Same prediction header in the summary and deferred full body.
  final Map<String, dynamic> forecastMetadata;

  /// The game's and the teams' book lines in every horizon, each with the
  /// forecast's chance; loaded with the props.
  final List<ReadingMarketLine> marketLines;
  bool get isMarginal => source['kind'] == 'tensorlens_marginal';

  /// The summary's line coverage; none once the full rows are loaded (they
  /// carry the lines themselves) or before the publisher counts them.
  LineCoverage? get lineCoverage => propsRef?.lines;

  /// The stretches the marginal engine forecasts every target over: the
  /// game, both halves and each quarter (its seven-way horizon input).
  static const marginalHorizons = {
    'fullGame',
    'firstHalf',
    'secondHalf',
    'q1',
    'q2',
    'q3',
    'q4',
  };

  /// The published forecast (explorer bundle) this reading was built
  /// beside; the page checks it against the forecast it shows.
  final String? forecastDigest;
  final ReadingGame game;

  /// Main-line player props, strongest lean first.
  final List<ReadingProp> props;
  final Map<String, ReadingTeam> teams;
  final ReadingRecord? record;

  /// Tonight's board, when the game has a catalog and a population.
  final ReadingCoverage? coverage;

  /// What happened, once the game is final.
  final ReadingSettlement? settlement;

  /// What the model does not know yet, in plain words.
  final List<({String key, String text})> gaps;

  /// Each named player's history by his position's questions (his
  /// coverage, his lanes, his dropbacks), by player id.
  final Map<String, PlayerEvidence> players;

  /// Where each offence's points come from against this defence; absent in
  /// older weeks and failed builds.
  final MatchupRings? matchupRings;

  ReadingProp? prop(String id) {
    for (final p in props) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// The stats a player's workload is read in: his dropbacks, carries and
  /// catches (the rules' "Usage volume").
  static const workloadStats = {'PASS_ATTEMPTS', 'RUSH_ATTEMPTS', 'RECEPTIONS'};

  /// What the sims give each player to do, by player id: the middles of his
  /// workload ranges, summed. A backup the books still list reads 0 (owner
  /// 2026-10-16: "show only players with usage"); a player with no workload
  /// range (a defender, a kicker) is not in it, and a reading that reads no
  /// workload at all (the old reading) gives an empty map.
  Map<String, double> workloads() {
    final work = <String, double>{};
    for (final p in props) {
      if (workloadStats.contains(p.stat) && p.range != null) {
        work[p.player.id] = (work[p.player.id] ?? 0) + p.range!.middle;
      }
    }
    return work;
  }

  static const object = 'QuantlayGameReadingV1';
  static const marginalObject = 'QuantlayGameForecastV2';

  static GameReading decode(Map<String, dynamic> json, {String? gameId}) {
    if (json['object'] == marginalObject) return _decodeMarginal(json, gameId);
    if (json['object'] != object) {
      throw const FormatException('Unknown game reading.');
    }
    final id = _text(json['gameId'], 'The game');
    if (gameId != null && id != gameId) {
      throw const FormatException('The reading names another game.');
    }
    final home = _text(json['home'], 'The home side');
    final away = _text(json['away'], 'The away side');
    final sims = json['sims'];
    if (sims is! int || sims <= 0) {
      throw const FormatException('The reading counts no simulated games.');
    }
    final population = _text(json['populationSha256'], 'The population');
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(population)) {
      throw const FormatException('The population digest is malformed.');
    }
    final teams = Map<String, dynamic>.from(json['teams'] as Map);
    final record = Map<String, dynamic>.from(json['record'] as Map);
    return GameReading(
      gameId: id,
      season: (json['season'] as num).toInt(),
      week: (json['week'] as num).toInt(),
      home: home,
      away: away,
      sims: sims,
      populationSha256: population,
      forecastDigest: json['forecastDigest'] as String?,
      propsCount: _propCount(json['propsCount']),
      game: ReadingGame.decode(
        Map<String, dynamic>.from(json['game'] as Map),
        home,
        away,
      ),
      props: _list(json['props'], ReadingProp.decode),
      teams: Map.unmodifiable({
        for (final e in teams.entries)
          e.key: ReadingTeam.decode(Map<String, dynamic>.from(e.value as Map)),
      }),
      record: ReadingRecord(
        season: (record['season'] as num).toInt(),
        games: (record['games'] as num).toInt(),
        playerWorkloads: '${record['playerWorkloads']}',
        summary: _text(record['summary'], 'The record'),
        miss: record['miss'] as String?,
        checks: [
          for (final c in record['checks'] as List? ?? const [])
            ReadingCheck(
              ok: (c as Map)['ok'] == true,
              subject: '${c['subject']}',
              text: '${c['text']}',
            ),
        ],
      ),
      coverage: ReadingCoverage.decode(json['coverage']),
      settlement: ReadingSettlement.decode(json['settlement']),
      gaps: [
        for (final g in json['gaps'] as List? ?? const [])
          (key: '${(g as Map)['key']}', text: '${g['text']}'),
      ],
      players: Map.unmodifiable({
        for (final e in (json['players'] as Map? ?? const {}).entries)
          '${e.key}': ?PlayerEvidence.decode(e.value),
      }),
      matchupRings: MatchupRings.decode(
        json['matchupRings'],
        home: home,
        away: away,
      ),
    );
  }

  static GameReading _decodeMarginal(Map<String, dynamic> json, String? expectedGame) {
    final id = _text(json['gameId'], 'The game');
    final home = _text(json['home'], 'The home side');
    final away = _text(json['away'], 'The away side');
    final season = json['season'], week = json['week'];
    final digest = json['forecastDigest'];
    final source = Map<String, dynamic>.from(json['source'] as Map);
    final capability = json['capabilities'] as Map;
    final horizon = json['horizon'];
    if ((expectedGame != null && id != expectedGame) || season is! int ||
        week is! int || week < 1 || week > 22 || home == away ||
        !RegExp(r'^[A-Z]{2,3}$').hasMatch(home) ||
        !RegExp(r'^[A-Z]{2,3}$').hasMatch(away) ||
        id != '${season}_${week.toString().padLeft(2, '0')}_${away}_$home' ||
        digest is! String || !RegExp(r'^[a-f0-9]{64}$').hasMatch(digest) ||
        source['predictionId'] != digest || source['kind'] != 'tensorlens_marginal' ||
        json['sims'] != null || json['populationSha256'] != null ||
        !GameReading.marginalHorizons.contains(horizon) ||
        capability['jointDistribution'] != false || capability['conditionalOutcomes'] != false ||
        capability['marginalReadouts'] != true || capability['marketPricing'] != false) {
      throw const FormatException('Invalid marginal game identity or capabilities.');
    }
    for (final field in ['nativeArtifactSha256', 'completionReceiptSha256']) {
      if (source[field] is! String || !RegExp(r'^[a-f0-9]{64}$').hasMatch(source[field])) {
        throw const FormatException('Missing marginal source digest.');
      }
    }
    if (source['computedAtNs'] is! String ||
        !RegExp(r'^\d+$').hasMatch(source['computedAtNs']) ||
        source['calibrated'] is! bool || source['productionQualified'] is! bool ||
        source['sourceAvailabilityStatus'] is! String ||
        (source['forecastTime'] != null &&
          (source['forecastTime'] is! String || DateTime.tryParse(source['forecastTime']) == null))) {
      throw const FormatException('Invalid marginal forecast provenance.');
    }
    for (final field in ['modelRevision', 'bundleId', 'runtimeReleaseId']) {
      _text(source[field], 'The forecast $field');
    }
    final identities = <String, ReadingPlayer>{};
    for (final entry in (json['players'] as Map).entries) {
      final row = entry.value as Map;
      if (entry.key != row['id'] ||
          (row['team'] != null && row['team'] != home && row['team'] != away)) {
        throw const FormatException('Invalid forecast player identity.');
      }
      identities[entry.key as String] = ReadingPlayer(
        id: _text(row['id'], 'A player'),
        name: row['name'] == null ? row['id'] as String : _text(row['name'], 'A player name'),
        team: row['team'] as String? ?? '', position: row['position'] as String?,
      );
    }
    final methods = Map<String, dynamic>.from(json['methods'] as Map? ?? const {});
    final props = _list(json['props'], (p) => ReadingProp.decodeMarginal(p, identities,
      book: source['book'] == null ? null : Map<String, dynamic>.from(source['book'] as Map),
      probabilityMethods: Map<String, dynamic>.from(methods['probabilityCodes'] as Map? ?? const {})));
    if (props.map((p) => p.id).toSet().length != props.length ||
        props.map((p) => p.source['ordinal']).toSet().length != props.length) {
      throw const FormatException('Duplicate marginal forecast rows.');
    }
    final count = _propCount(json['propsCount']) ?? props.length;
    ReadingPropsRef? propsRef;
    if (json['propsRef'] case final Map ref) {
      final path = horizon == 'fullGame' ? '${id}_props.json' : '${id}_${horizon}_props.json';
      if (ref['path'] != path || ref['sha256'] is! String ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(ref['sha256']) ||
          ref['bytes'] is! int || ref['bytes'] < 1 || ref['bytes'] > 512 * 1024 ||
          ref['forecastDigest'] != digest || ref['horizon'] != horizon ||
          _propCount(ref['propsCount']) != count || props.isNotEmpty) {
        throw const FormatException('Invalid deferred forecast props.');
      }
      propsRef = ReadingPropsRef(key: ref['sha256'] as String,
        forecastDigest: digest, horizon: horizon as String, propsCount: count,
        lines: LineCoverage.decode(ref['lines'], propsCount: count),
        file: (path: path, sha256: ref['sha256'] as String, bytes: ref['bytes'] as int));
    } else if (json['propsRef'] != null || count != props.length) {
      throw const FormatException('Forecast prop count does not match its rows.');
    }
    final teams = Map<String, dynamic>.from(json['teams'] as Map);
    if (teams.length != 2 || !teams.keys.toSet().containsAll([home, away]) ||
        teams.entries.any((e) => e.value is! Map || e.value['team'] != e.key ||
          e.value['vs'] != (e.key == home ? away : home))) {
      throw const FormatException('Incomplete forecast team identities.');
    }
    return GameReading(
      gameId: id, season: season, week: week, home: home, away: away,
      sims: null, populationSha256: null, forecastDigest: digest,
      game: ReadingGame.decodeMarginal(Map<String, dynamic>.from(json['game'] as Map), home, away),
      props: props,
      propsCount: count, propsRef: propsRef,
      teams: Map.unmodifiable({for (final e in teams.entries)
        e.key: ReadingTeam.decodeMarginal(Map<String, dynamic>.from(e.value as Map))}),
      record: null,
      gaps: [for (final g in json['gaps'] as List? ?? const [])
        (key: '${(g as Map)['key']}', text: '${g['text']}')],
      source: Map.unmodifiable(source), horizon: horizon as String,
      methods: Map.unmodifiable(methods),
      forecastMetadata: Map.unmodifiable({for (final e in json.entries)
        if (!const {'props', 'propsRef', 'propsCount'}.contains(e.key)) e.key: e.value}),
      availability: Map<String, String>.unmodifiable(json['availability'] as Map),
      playerIdentities: Map.unmodifiable(identities),
    );
  }
}
