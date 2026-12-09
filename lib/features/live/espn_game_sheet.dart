import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

/// A game as ESPN's summary tells it while it is played (owner 2026-10-15:
/// "for live we need to pull box score from espn and display that … pull
/// highlights as well if available"): the score by quarter, where it stands,
/// the drive, the box (both teams' numbers and each side's leaders), the
/// scoring and ESPN's highlights. Read straight from ESPN's public summary,
/// which any page may read; every part is optional, and a part ESPN has not
/// served is simply left out.
@immutable
class EspnGameSheet {
  const EspnGameSheet({
    required this.event,
    required this.away,
    required this.home,
    required this.state,
    this.detail,
    this.drive,
    this.lastPlay,
    this.stats = const [],
    this.leaders = const [],
    this.scoring = const [],
    this.highlights = const [],
  });

  /// ESPN's event id.
  final String event;
  final EspnTeamLine away, home;

  /// ESPN's own state: `pre`, `in` or `post`.
  final String state;

  /// Where the game stands in ESPN's words ("1:43 - 2nd", "Halftime",
  /// "Final").
  final String? detail;

  /// The drive under way, in ESPN's words ("3 plays, 4 yards, 0:41"), and
  /// its newest play.
  final String? drive, lastPlay;
  final List<EspnStat> stats;
  final List<EspnLeader> leaders;
  final List<EspnScoringPlay> scoring;
  final List<EspnHighlight> highlights;

  bool get live => state == 'in';
  bool get over => state == 'post';

  /// The side with the ball, when ESPN says.
  EspnTeamLine? get possession => away.possession
      ? away
      : home.possession
      ? home
      : null;

  /// The team stats the box leads with, in the order a box score reads them;
  /// the rest follow when the reader asks for them.
  static const leading = [
    'totalYards',
    'netPassingYards',
    'rushingYards',
    'firstDowns',
    'thirdDownEff',
    'turnovers',
    'totalPenaltiesYards',
    'possessionTime',
  ];

  /// The leaders the box shows, by ESPN's category name.
  static const leaderCategories = [
    'passingYards',
    'rushingYards',
    'receivingYards',
  ];

  /// ESPN's summary for [event], or null where it is not a game ESPN can
  /// tell (a summary without its two teams).
  static EspnGameSheet? parse(String event, Object? json) {
    try {
      return _parse(event, json);
    } on Object catch (error) {
      if (kDebugMode) debugPrint('ESPN summary left out: $error');
      return null;
    }
  }

  static EspnGameSheet? _parse(String event, Object? json) {
    if (json is! Map) return null;
    final competition = _first(_map(json['header'])?['competitions']);
    if (competition == null) return null;
    final sides = <String, EspnTeamLine>{};
    for (final c in _list(competition['competitors'])) {
      if (c is! Map) continue;
      final side = c['homeAway'];
      final team = _map(c['team']);
      final code = _code(team?['abbreviation']);
      if ((side != 'home' && side != 'away') || code == null) continue;
      sides[side as String] = EspnTeamLine(
        code: code,
        score: int.tryParse('${c['score']}'),
        quarters: [
          for (final q in _list(c['linescores']))
            if (q is Map && q['displayValue'] != null) '${q['displayValue']}',
        ],
        possession: c['possession'] == true,
      );
    }
    final away = sides['away'], home = sides['home'];
    if (away == null || home == null) return null;
    final status = _map(competition['status']);
    final type = _map(status?['type']);

    // Both teams' numbers, side by side, in ESPN's own order.
    final teams = {
      for (final t in _list(_map(json['boxscore'])?['teams']))
        if (t is Map && (t['homeAway'] == 'home' || t['homeAway'] == 'away'))
          t['homeAway'] as String: {
            for (final s in _list(t['statistics']))
              if (s is Map && s['name'] is String && s['displayValue'] != null)
                s['name'] as String: (
                  label: '${s['label'] ?? s['name']}',
                  value: '${s['displayValue']}',
                ),
          },
    };
    final stats = <EspnStat>[];
    final seen = <String>{};
    for (final entry in (teams['away'] ?? const {}).entries) {
      final other = teams['home']?[entry.key];
      if (other == null || !seen.add(entry.key)) continue;
      stats.add(
        EspnStat(
          name: entry.key,
          label: entry.value.label,
          away: entry.value.value,
          home: other.value,
        ),
      );
    }

    // Each side's leader in passing, rushing and receiving.
    final leadersBySide = <String, Map<String, EspnLeaderLine>>{};
    for (final l in _list(json['leaders'])) {
      if (l is! Map) continue;
      final code = _code(_map(l['team'])?['abbreviation']);
      final side = code == away.code
          ? 'away'
          : code == home.code
          ? 'home'
          : null;
      if (side == null) continue;
      for (final g in _list(l['leaders'])) {
        if (g is! Map || g['name'] is! String) continue;
        final top = _first(g['leaders']);
        final athlete = _map(top?['athlete']);
        final name = athlete?['displayName'] ?? athlete?['shortName'];
        if (top == null || name is! String) continue;
        (leadersBySide[side] ??= {})[g['name'] as String] = EspnLeaderLine(
          name: name,
          line: '${top['displayValue'] ?? ''}',
          headshot: _https(_map(athlete?['headshot'])?['href']),
        );
      }
    }
    final names = {
      for (final l in _list(json['leaders']))
        if (l is Map)
          for (final g in _list(l['leaders']))
            if (g is Map && g['name'] is String)
              g['name'] as String: '${g['displayName'] ?? g['name']}',
    };
    final leaders = [
      for (final category in leaderCategories)
        if (leadersBySide['away']?[category] != null ||
            leadersBySide['home']?[category] != null)
          EspnLeader(
            category: category,
            label: names[category] ?? category,
            away: leadersBySide['away']?[category],
            home: leadersBySide['home']?[category],
          ),
    ];

    final scoring = [
      for (final p in _list(json['scoringPlays']))
        if (p is Map && p['text'] is String)
          EspnScoringPlay(
            period: (_map(p['period'])?['number'] as num?)?.toInt(),
            clock: _map(p['clock'])?['displayValue'] as String?,
            team: _code(_map(p['team'])?['abbreviation']),
            kind: '${_map(p['type'])?['abbreviation'] ?? ''}',
            text: p['text'] as String,
            away: (p['awayScore'] as num?)?.toInt(),
            home: (p['homeScore'] as num?)?.toInt(),
          ),
    ];

    final highlights = [
      for (final v in _list(json['videos']))
        if (v is Map && v['headline'] is String)
          if (_https(
                _map(_map(v['links'])?['web'])?['href'] ??
                    _map(_map(v['links'])?['mobile'])?['href'],
              )
              case final url?)
            EspnHighlight(
              headline: v['headline'] as String,
              url: url,
              thumbnail: _https(v['thumbnail']),
              seconds: (v['duration'] as num?)?.toInt(),
            ),
    ];

    final current = _map(_map(json['drives'])?['current']);
    final plays = _list(current?['plays']);
    final last = plays.isEmpty ? null : _map(plays.last)?['text'];
    return EspnGameSheet(
      event: event,
      away: away,
      home: home,
      state: '${type?['state'] ?? ''}',
      detail: (type?['shortDetail'] ?? type?['detail']) as String?,
      drive: current?['description'] as String?,
      lastPlay: last is String && last.trim().isNotEmpty ? last.trim() : null,
      stats: List.unmodifiable(stats),
      leaders: List.unmodifiable(leaders),
      scoring: List.unmodifiable(scoring),
      highlights: List.unmodifiable(highlights),
    );
  }

  static Map? _map(Object? v) => v is Map ? v : null;
  static List _list(Object? v) => v is List ? v : const [];
  static Map? _first(Object? v) =>
      v is List && v.isNotEmpty && v.first is Map ? v.first as Map : null;

  /// The league's codes as the app writes them: ESPN's LAR and WSH are LA
  /// and WAS here, as the live worker maps them.
  static String? _code(Object? v) => switch (v) {
    'LAR' => 'LA',
    'WSH' => 'WAS',
    final String s when s.isNotEmpty => s,
    _ => null,
  };
  static String? _https(Object? v) =>
      v is String && Uri.tryParse(v)?.scheme == 'https' ? v : null;
}

/// One side's line: its code, its points, its points by quarter (overtime
/// after the fourth) and whether it has the ball.
@immutable
class EspnTeamLine {
  const EspnTeamLine({
    required this.code,
    this.score,
    this.quarters = const [],
    this.possession = false,
  });
  final String code;
  final int? score;
  final List<String> quarters;
  final bool possession;
}

/// A team stat, both sides, in ESPN's words ("Total Yards": "277", "301").
@immutable
class EspnStat {
  const EspnStat({
    required this.name,
    required this.label,
    required this.away,
    required this.home,
  });
  final String name, label, away, home;
}

/// One side's leader in a category: the player and ESPN's line for him
/// ("16/22, 187 YDS, 1 TD").
@immutable
class EspnLeaderLine {
  const EspnLeaderLine({required this.name, required this.line, this.headshot});
  final String name, line;
  final String? headshot;
}

/// A category's leaders, each side's.
@immutable
class EspnLeader {
  const EspnLeader({
    required this.category,
    required this.label,
    this.away,
    this.home,
  });
  final String category, label;
  final EspnLeaderLine? away, home;
}

/// A score, as ESPN lists it: when, who, what kind, ESPN's words, and the
/// score after it.
@immutable
class EspnScoringPlay {
  const EspnScoringPlay({
    required this.text,
    required this.kind,
    this.period,
    this.clock,
    this.team,
    this.away,
    this.home,
  });
  final String text, kind;
  final int? period, away, home;
  final String? clock, team;
}

/// One of ESPN's highlights: its headline, where it plays, its picture and
/// its length.
@immutable
class EspnHighlight {
  const EspnHighlight({
    required this.headline,
    required this.url,
    this.thumbnail,
    this.seconds,
  });
  final String headline, url;
  final String? thumbnail;
  final int? seconds;
}

/// Where the sheet comes from: the game's ESPN event, found on ESPN's own
/// scoreboard for its week by its two teams (the app keeps no ESPN ids: the
/// backend's live worker holds them and the site does not serve them), and
/// ESPN's public summary for it.
abstract final class EspnGameSource {
  static const summary =
      'https://site.api.espn.com/apis/site/v2/sports/football/nfl/summary';
  static const scoreboard =
      'https://site.api.espn.com/apis/site/v2/sports/football/nfl/scoreboard';

  /// Each week's events by "AWAY@HOME" in ESPN's codes, read once a week;
  /// a read that fails is let go, so the next poll asks again.
  static final _weeks = <String, Future<Map<String, String>>>{};

  /// ESPN's codes for the app's: LA and WAS are LAR and WSH there.
  static String _espn(String code) => switch (code) {
    'LA' => 'LAR',
    'WAS' => 'WSH',
    _ => code,
  };

  /// The ESPN event for [gameId] ("2026_06_SEA_DEN"); null where ESPN's week
  /// has no such game, or ESPN does not answer.
  static Future<String?> eventFor(String gameId, {http.Client? client}) async {
    final m = RegExp(r'^(\d{4})_(\d{2})_([A-Z]+)_([A-Z]+)$').firstMatch(gameId);
    if (m == null) return null;
    final season = int.parse(m[1]!), week = int.parse(m[2]!);
    final key = '$season-$week';
    final events = await (_weeks[key] ??= _week(season, week, client));
    if (events.isEmpty) _weeks.remove(key);
    return events['${_espn(m[3]!)}@${_espn(m[4]!)}'];
  }

  /// A week's events: the regular season's 18 weeks, then the playoffs.
  static Future<Map<String, String>> _week(
    int season,
    int week,
    http.Client? client,
  ) async {
    final ask = client ?? http.Client();
    try {
      final playoffs = week > 18;
      final response = await ask
          .get(
            Uri.parse(
              '$scoreboard?dates=$season&seasontype=${playoffs ? 3 : 2}'
              '&week=${playoffs ? week - 18 : week}',
            ),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return const {};
      final j = jsonDecode(response.body);
      return {
        for (final e in (j is Map ? j['events'] : null) as List? ?? const [])
          if (e is Map && e['id'] != null)
            if (EspnGameSheet._first(e['competitions']) case final c?)
              if ({
                    for (final t in EspnGameSheet._list(c['competitors']))
                      if (t is Map && t['homeAway'] is String)
                        t['homeAway'] as String:
                            EspnGameSheet._map(t['team'])?['abbreviation'],
                  }
                  case {'away': final String away, 'home': final String home})
                '$away@$home': '${e['id']}',
      };
    } on Object {
      return const {};
    } finally {
      if (client == null) ask.close();
    }
  }

  /// Forgets the weeks read, for a test.
  @visibleForTesting
  static void forget() => _weeks.clear();

  /// A game's sheet by its Quantlay id: its event on ESPN's scoreboard, then the event's summary.
  static Future<EspnGameSheet?> sheetFor(String gameId) async {
    final event = await eventFor(gameId);
    return event == null ? null : fetch(event);
  }

  /// ESPN's summary for [event]; null where ESPN does not answer with one.
  static Future<EspnGameSheet?> fetch(String event, {http.Client? client}) async {
    final ask = client ?? http.Client();
    try {
      final response = await ask
          .get(Uri.parse('$summary?event=${Uri.encodeQueryComponent(event)}'))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return null;
      return EspnGameSheet.parse(event, jsonDecode(response.body));
    } on Object {
      return null;
    } finally {
      if (client == null) ask.close();
    }
  }
}

/// A game's ESPN sheet, read when it opens and again every [every] while
/// ESPN has it in play; it rests once ESPN calls it final. Until the first
/// read lands, and wherever ESPN has nothing for the game, [builder] gets
/// null.
class EspnGameSheetBuilder extends StatefulWidget {
  const EspnGameSheetBuilder({
    super.key,
    required this.gameId,
    required this.builder,
    this.every = const Duration(seconds: 30),
    this.read,
  });
  final String gameId;
  final Widget Function(BuildContext context, EspnGameSheet? sheet) builder;
  final Duration every;

  /// Reads the sheet for a game; [EspnGameSource] where none is given.
  final Future<EspnGameSheet?> Function(String gameId)? read;

  @override
  State<EspnGameSheetBuilder> createState() => _EspnGameSheetBuilderState();
}

class _EspnGameSheetBuilderState extends State<EspnGameSheetBuilder> {
  EspnGameSheet? sheet;
  Timer? timer;
  bool reading = false;

  Future<void> refresh() async {
    if (reading) return;
    reading = true;
    final gameId = widget.gameId;
    try {
      final next = await (widget.read ?? EspnGameSource.sheetFor)(gameId);
      // A read that comes back for another game, or after the page has gone,
      // is let go; a failed read keeps the sheet it had.
      if (!mounted || gameId != widget.gameId || next == null) return;
      setState(() => sheet = next);
      if (next.over) timer?.cancel();
    } finally {
      reading = false;
    }
  }

  void start() {
    timer?.cancel();
    timer = Timer.periodic(widget.every, (_) => refresh());
    refresh();
  }

  @override
  void initState() {
    super.initState();
    start();
  }

  @override
  void didUpdateWidget(covariant EspnGameSheetBuilder old) {
    super.didUpdateWidget(old);
    if (old.gameId != widget.gameId) {
      sheet = null;
      start();
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, sheet);
}
