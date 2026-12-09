import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'game_lines.dart';
import '../../model/game_clock.dart';
import '../../platform/main_thread_decode.dart';

export 'game_lines.dart';

const leadGameId = '2026_01_DEN_KC';
const checkpointLabels = ['Q1', 'Half', 'Q3', 'Reg.', 'Final'];
String grouped(int value) => value.toString().replaceAllMapped(
  RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
  (m) => '${m[1]},',
);
/// A moment, dated, on the reader's clock (their own American zone, the
/// nearest one to it, or Eastern): "22 Sep 2026 · 4:58 PM ET". Every time a
/// reader is shown, a quote's, a report's or a run's, is told this way.
String readerStamp(DateTime at) =>
    '${snapshotDate(GameClock.readerDay(at))} · ${GameClock.readerTime(at)}';

String snapshotDate(DateTime date) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final utc = date.toUtc();
  return '${utc.day} ${months[utc.month - 1]} ${utc.year}';
}

enum ExplorerMetric { margin, total }

/// The quick questions. [over] is the total over the game's own total line
/// and [homeBySeven] the favourite covering the game's spread, each at the
/// line [GameIdentityLines.lines] reads (the name is historical: it asked
/// "home by 7+" before every game asked at its own line). A game with no
/// line for either does not ask it.
enum ExplorerQuestion { all, over, awayWin, homeBySeven, homeWin }

@immutable
class ExplorerMember {
  ExplorerMember.fromJson(Map<String, dynamic> j)
    : gameId = j['gameId'] as String,
      worldRef = j['worldRef'] as String,
      populationRef = j['populationRef'] as String,
      generation = j['generation'] as String,
      sourceSha256 = j['sourceSha256'] as String,
      digest = j['sha256'] as String,
      file = j['path'] as String,
      issueAt = DateTime.parse(j['issueAt'] as String),
      home = (j['home'] as Map)['name'] as String,
      away = (j['away'] as Map)['name'] as String,
      homeCode = (j['home'] as Map)['code'] as String,
      awayCode = (j['away'] as Map)['code'] as String,
      week = j['week'] as int? ?? 0,
      season = j['season'] as int? ?? 0,
      kickoff = null,
      stadium = j['stadium'] as String?,
      currentMatchup = false;

  /// A game the season schedule lists but the catalog has not saved: it can
  /// sit in the calendar, never open a population.
  ExplorerMember.scheduled(ScheduleGame g, {this.currentMatchup = false})
    : gameId = g.gameId,
      worldRef = '',
      populationRef = '',
      generation = '',
      sourceSha256 = '',
      digest = '',
      file = '',
      issueAt = g.kickoff,
      home = g.home,
      away = g.away,
      homeCode = g.homeCode,
      awayCode = g.awayCode,
      week = g.week,
      season = g.season,
      kickoff = g.kickoff,
      stadium = g.stadium;

  const ExplorerMember._(
    this.gameId,
    this.worldRef,
    this.populationRef,
    this.generation,
    this.sourceSha256,
    this.digest,
    this.file,
    this.issueAt,
    this.home,
    this.away,
    this.homeCode,
    this.awayCode,
    this.week,
    this.season,
    this.kickoff,
    this.currentMatchup,
    this.stadium,
  );

  /// The same saved game carrying the schedule's kickoff.
  ExplorerMember withKickoff(DateTime? at) => ExplorerMember._(
    gameId,
    worldRef,
    populationRef,
    generation,
    sourceSha256,
    digest,
    file,
    issueAt,
    home,
    away,
    homeCode,
    awayCode,
    week,
    season,
    at ?? kickoff,
    currentMatchup,
    stadium,
  );
  final String gameId, worldRef, populationRef, generation, sourceSha256;
  final String digest, file, home, away, homeCode, awayCode;
  final int week, season;
  final DateTime issueAt;

  /// The schedule's kickoff, when the schedule knows this game. The live feed
  /// remains the authority for a game it reports.
  final DateTime? kickoff;

  /// Where the schedule says the game is played, when it says: a game away
  /// from the home club's ground (London, Mexico City) names its own.
  final String? stadium;

  /// A saved population stands behind this game.
  bool get saved => digest.isNotEmpty;

  /// A verified current matchup is openable without posing as a saved population.
  final bool currentMatchup;
  bool get openable => saved || currentMatchup;
  String get title => '$away at $home';
}

/// One regular-season game as the canonical schedule lists it.
@immutable
class ScheduleGame {
  ScheduleGame.fromJson(Map<String, dynamic> j)
    : gameId = j['gameId'] as String,
      season = j['season'] as int,
      week = j['week'] as int,
      kickoff = DateTime.parse(j['kickoff'] as String).toUtc(),
      home = (j['home'] as Map)['name'] as String,
      away = (j['away'] as Map)['name'] as String,
      homeCode = (j['home'] as Map)['code'] as String,
      awayCode = (j['away'] as Map)['code'] as String,
      stadium = j['stadium'] as String?;
  final String gameId, home, away, homeCode, awayCode;
  final String? stadium;
  final int season, week;
  final DateTime kickoff;
}

@immutable
class ExplorerPath {
  ExplorerPath(this.ordinal, List<int> margin, List<int> total, this.overtime)
    : margin = List.unmodifiable(margin),
      total = List.unmodifiable(total);

  /// A population row read in place from typed storage. Both lists are views
  /// of that storage, so building a population copies no checkpoints; nothing
  /// writes through them.
  const ExplorerPath.view(this.ordinal, this.margin, this.total, this.overtime);
  final int ordinal;
  final List<int> margin, total;
  final bool overtime;
  int homeAt(int i) => (total[i] + margin[i]) ~/ 2;
  int awayAt(int i) => (total[i] - margin[i]) ~/ 2;
  List<int> values(ExplorerMetric metric) =>
      metric == ExplorerMetric.margin ? margin : total;
}

@immutable
class OutcomeMass {
  const OutcomeMass(this.value, this.count);
  final int value, count;
}

/// Identity shared by the scene/header; it grants no probability authority.
abstract interface class GameIdentity {
  ExplorerMember get member;
  String get home;
  String get away;
  String get homeCode;
  String get awayCode;
  int get week;
  int get season;
  DateTime get issueAt;
  String get snapshotKey;
}

/// Labels require identity only; they grant no population/count capability.
extension GameIdentityLabels on GameIdentity {
  String get title => '$away at $home';
}

/// Each game's quick questions at its own lines. Every surface that asks,
/// labels, counts or draws the total or the margin question reads them
/// here, so no surface can ask at a line the game does not have.
extension GameIdentityLines on GameIdentity {
  /// This game's lines as the resolver reads them now: the forecast's own
  /// saved total, else a book's pregame main lines (GameLines.resolve).
  GameLines get lines {
    final self = this;
    return GameLines.resolve(
      gameId: member.gameId,
      savedTotal: self is ExplorerBundle ? self.sourceLine : null,
      kickoff: member.kickoff,
    );
  }

  /// Whether this game asks [q]: every game asks who wins; the total and
  /// the margin only at a line the game has.
  bool asks(ExplorerQuestion q) => switch (q) {
    ExplorerQuestion.over => lines.total != null,
    ExplorerQuestion.homeBySeven => lines.margin != null,
    _ => true,
  };

  /// The question a read asks when none is chosen: the favourite covering
  /// the spread, or, without a spread, the home side winning.
  ExplorerQuestion get leadQuestion => asks(ExplorerQuestion.homeBySeven)
      ? ExplorerQuestion.homeBySeven
      : ExplorerQuestion.homeWin;

  /// The margin question's side and the points it needs: ("KC", 3) for KC
  /// at −2.5; null without a spread.
  (String, int)? get marginClaim => switch (lines.margin) {
    final m? => (m.home ? homeCode : awayCode, m.by),
    null => null,
  };

  /// Whether a final home-minus-away [margin] and [total] answer [q] yes at
  /// this game's lines. A withdrawn question answers no game.
  bool finalMeets(
    ExplorerQuestion q, {
    required int margin,
    required int total,
    GameLines? at,
  }) {
    final l = at ?? lines;
    return switch (q) {
      ExplorerQuestion.all => true,
      ExplorerQuestion.over => l.total != null && total > l.total!.value,
      ExplorerQuestion.awayWin => margin < 0,
      ExplorerQuestion.homeWin => margin > 0,
      ExplorerQuestion.homeBySeven => l.margin?.coveredBy(margin) ?? false,
    };
  }

  /// Where [q] divides its own axis (the total, or the home-minus-away
  /// margin): the total line, the spread, or half a point either side of a
  /// tie. Null for all games and for a withdrawn question.
  double? questionLine(ExplorerQuestion q) => switch (q) {
    ExplorerQuestion.all => null,
    ExplorerQuestion.over => lines.total?.value,
    ExplorerQuestion.awayWin => -.5,
    ExplorerQuestion.homeWin => .5,
    ExplorerQuestion.homeBySeven => lines.margin?.homeMargin,
  };
}

@immutable
class ExplorerBundle implements GameIdentity {
  ExplorerBundle._(
    Map<String, dynamic> j,
    this.member,
    this.paths,
    this.distributions,
  ) : _source = Map.unmodifiable(j),
      populationCount = j['N'] as int,
      home = (j['home'] as Map)['name'] as String,
      away = (j['away'] as Map)['name'] as String,
      homeCode = (j['home'] as Map)['code'] as String,
      awayCode = (j['away'] as Map)['code'] as String,
      issueAt = DateTime.parse(j['issueAt'] as String),
      week = j['week'] as int,
      season = j['season'] as int,
      sourceLine = (j['totalLine'] as num).toDouble(),
      samplingRule = j['samplingRule'] as String;
  final Map<String, dynamic> _source;
  @override
  final ExplorerMember member;
  final int populationCount;
  @override
  final int week, season;
  @override
  final String home, away, homeCode, awayCode;
  final String samplingRule;
  @override
  final DateTime issueAt;
  final double sourceLine;
  final List<ExplorerPath> paths;
  final Map<ExplorerMetric, List<OutcomeMass>> distributions;
  String get title => '$away at $home';
  @override
  String get snapshotKey =>
      '${member.worldRef}|${member.populationRef}|${member.digest}';
  String pathId(int ordinal) => '${member.populationRef}:row:$ordinal';
  String get dateLabel => snapshotDate(GameClock.readerDay(issueAt));
  String get timeLabel => GameClock.readerTime(issueAt);

  static ExplorerBundle decode(List<int> bytes, ExplorerMember member) =>
      _decode(bytes, member, member.digest);

  /// A versioned summary of the same sealed uniform population. Missing paths
  /// do not relax any probability, identity or full-distribution admission.
  static ExplorerBundle decodeSummary(
    List<int> bytes,
    ExplorerMember member,
    String digest,
  ) => _decode(bytes, member, digest, summary: true);

  ExplorerBundle withDeclaredPaths(List<dynamic> paths) {
    final data = {
      ..._source,
      'object': 'QuantlayExplorerBundleV1',
      'paths': paths,
      'display': paths.length,
    };
    if (paths.isEmpty) return this;
    final bytes = utf8.encode(jsonEncode(data));
    return _decode(bytes, member, sha256.convert(bytes).toString());
  }

  static ExplorerBundle _decode(
    List<int> bytes,
    ExplorerMember member,
    String digest, {
    bool summary = false,
  }) {
    if (sha256.convert(bytes).toString() != digest) {
      throw const FormatException(
        'The saved game did not pass its source check.',
      );
    }
    final j = decodeJson(utf8.decode(bytes)) as Map<String, dynamic>;
    for (final entry in {
      'gameId': member.gameId,
      'worldRef': member.worldRef,
      'populationRef': member.populationRef,
      'generation': member.generation,
      'sourceSha256': member.sourceSha256,
    }.entries) {
      if (j[entry.key] != entry.value) {
        throw const FormatException(
          'The game and its population do not agree.',
        );
      }
    }
    final n = j['N'];
    if (j['object'] !=
            (summary
                ? 'QuantlayExplorerSummaryV1'
                : 'QuantlayExplorerBundleV1') ||
        (summary && j['sourceBundleSha256'] != member.digest) ||
        n is! int ||
        n <= 0 ||
        j['probabilityLaw'] != 'EXACT_UNIFORM_RETAINED_SIMULATION' ||
        j['personnelScope'] != 'PUBLISHED_FIXED_PERSONNEL_CONDITIONAL' ||
        j['productBettingProbabilityAuthorized'] != false) {
      throw const FormatException(
        'This game has an unsupported measurement scope.',
      );
    }
    final paths = <ExplorerPath>[];
    for (final raw in j['paths'] as List) {
      final ordinal = raw['ordinal'];
      final m = List<int>.from(raw['margin'] as List);
      final t = List<int>.from(raw['total'] as List);
      if (ordinal != paths.length ||
          m.length != 5 ||
          t.length != 5 ||
          ordinal >= n) {
        throw const FormatException(
          'Path identities or checkpoints are incomplete.',
        );
      }
      int lastH = 0, lastA = 0;
      for (var i = 0; i < 5; i++) {
        final h = (t[i] + m[i]) / 2, a = (t[i] - m[i]) / 2;
        if (h != h.roundToDouble() ||
            a != a.roundToDouble() ||
            h < lastH ||
            a < lastA) {
          throw const FormatException('Invalid retained score checkpoints.');
        }
        lastH = h.toInt();
        lastA = a.toInt();
      }
      paths.add(ExplorerPath(ordinal as int, m, t, raw['overtime'] as bool));
    }
    if ((!summary && paths.isEmpty) ||
        (summary && (paths.isNotEmpty || j['display'] != 0)) ||
        paths.length != j['display'] ||
        paths.length > n) {
      throw const FormatException('The display sample is incomplete.');
    }
    final distributions = <ExplorerMetric, List<OutcomeMass>>{};
    for (final metric in ExplorerMetric.values) {
      final values = <OutcomeMass>[];
      for (final row in (j['distributions'] as Map)[metric.name] as List) {
        final value = row[0] as int, count = row[1] as int;
        if (count <= 0 || (values.isNotEmpty && value <= values.last.value)) {
          throw const FormatException('Invalid discrete outcome support.');
        }
        values.add(OutcomeMass(value, count));
      }
      if (values.isEmpty || values.fold<int>(0, (s, v) => s + v.count) != n) {
        throw const FormatException(
          'The outcome distribution does not cover the population.',
        );
      }
      if (paths.any(
        (p) =>
            p.values(metric).last < values.first.value ||
            p.values(metric).last > values.last.value,
      )) {
        throw const FormatException(
          'A path falls outside its population support.',
        );
      }
      distributions[metric] = List.unmodifiable(values);
    }
    return ExplorerBundle._(
      j,
      member,
      List.unmodifiable(paths),
      Map.unmodifiable(distributions),
    );
  }

  /// Each quick question at this game's own lines: "Total over 42.5" at
  /// the saved total line, "KC by 3+" for KC at −2.5. A question the game
  /// has no line for keeps its family's name and no number; it is not
  /// offered.
  String questionLabel(ExplorerQuestion q) => switch (q) {
    ExplorerQuestion.all => 'All paths',
    ExplorerQuestion.over => switch (lines.total) {
      final t? => 'Total over ${t.number}',
      null => 'Total',
    },
    ExplorerQuestion.awayWin => '$away wins',
    ExplorerQuestion.homeWin => '$home wins',
    ExplorerQuestion.homeBySeven => switch (marginClaim) {
      (final side, final by)? => '$side by $by+',
      null => 'Spread',
    },
  };
  ExplorerMetric metricFor(ExplorerQuestion q) =>
      q == ExplorerQuestion.over ? ExplorerMetric.total : ExplorerMetric.margin;

  /// Whether a final [value] on [q]'s axis answers it, at this game's
  /// lines ([at] when the caller has read them once for a loop).
  bool valueMatches(int value, ExplorerQuestion q, [GameLines? at]) =>
      finalMeets(q, margin: value, total: value, at: at);
  bool matches(ExplorerPath path, ExplorerQuestion q, [GameLines? at]) =>
      valueMatches(path.values(metricFor(q)).last, q, at);
  int countFor(ExplorerQuestion q) {
    final at = lines;
    return distributions[metricFor(q)]!
        .where((v) => valueMatches(v.value, q, at))
        .fold<int>(0, (n, v) => n + v.count);
  }

  List<int> shownFor(ExplorerQuestion q) {
    final at = lines;
    return paths
        .where((p) => matches(p, q, at))
        .map((p) => p.ordinal)
        .toList(growable: false);
  }
  (double, double) domain(ExplorerMetric metric) {
    var lo = 0.0, hi = 0.0;
    for (final p in paths) {
      for (final value in p.values(metric)) {
        lo = math.min(lo, value.toDouble());
        hi = math.max(hi, value.toDouble());
      }
    }
    final padding = math.max(2.0, (hi - lo) * .07);
    return ((lo - padding).floorToDouble(), (hi + padding).ceilToDouble());
  }

  String renderJson() => jsonEncode({
    'snapshotKey': snapshotKey,
    'gameId': member.gameId,
    'paths': paths
        .map(
          (p) => {
            'ordinal': p.ordinal,
            'margin': p.margin,
            'total': p.total,
            'ot': p.overtime,
          },
        )
        .toList(),
  });
}

/// Identity formatting shared by uniform and weighted published reads.
extension GameIdentityDates on GameIdentity {
  String get dateLabel => snapshotDate(GameClock.readerDay(issueAt));
  String get timeLabel => GameClock.readerTime(issueAt);
}
