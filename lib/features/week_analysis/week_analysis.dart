import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../platform/main_thread_decode.dart';

/// The week, written for readers (QuantlayWeekAnalysisV1): the pipeline's
/// writer (the Desk) reads the week's published readings and settlements and
/// writes a headline, a dek and a section per story, most of them one game's.
/// Every number in it comes from a source it names; counts are in 100 sims,
/// never a price. The game pages stay the numbers.
///
/// `assets/analysis/index.json` (QuantlayWeekAnalysisIndexV1, its `weeks`
/// each a season, week, path and sha256) points at this document, at
/// `assets/analysis/` plus the row's path.
@immutable
class WeekAnalysis {
  const WeekAnalysis({
    required this.season,
    required this.week,
    required this.headline,
    required this.dek,
    required this.sections,
    required this.writer,
    required this.sources,
    this.model,
    this.generatedAt,
  });
  final int season, week;
  final String headline, dek;
  final List<WeekAnalysisSection> sections;

  /// Who wrote it (the Desk) and on which model; how many published
  /// readings and settlements it read.
  final String writer;
  final String? model;
  final int sources;
  final DateTime? generatedAt;

  static WeekAnalysis decode(Map<String, dynamic> json) {
    if (json['object'] != 'QuantlayWeekAnalysisV1') {
      throw const FormatException('Unknown week analysis.');
    }
    final writer = json['writer'];
    return WeekAnalysis(
      season: (json['season'] as num).toInt(),
      week: (json['week'] as num).toInt(),
      headline: json['headline'] as String,
      dek: json['dek'] as String? ?? '',
      writer: writer is Map ? '${writer['name'] ?? 'the Desk'}' : 'the Desk',
      model: writer is Map ? writer['model'] as String? : null,
      sources: (json['sources'] as List?)?.length ?? 0,
      generatedAt: DateTime.tryParse('${json['generatedAt']}'),
      sections: [
        for (final s in json['sections'] as List)
          WeekAnalysisSection.decode(Map<String, dynamic>.from(s as Map)),
      ],
    );
  }
}

/// One story of the week: most are one game's (with [gameId], opening its
/// numbers), some the week's own.
@immutable
class WeekAnalysisSection {
  const WeekAnalysisSection({
    required this.title,
    required this.body,
    this.gameId,
    this.kicker,
    this.facts = const [],
    this.readFacts = const [],
    this.state,
  });
  final String title;
  final List<String> body;
  final String? gameId, kicker;

  /// The figures the story rests on, as the page shows them: a label and
  /// its value (a count in 100, or a stat with its unit).
  final List<({String label, String value})> facts;

  /// The same figures with what each belongs to (a side's win, the board, a
  /// quarterback's clock, a prop and its lean), so one game view lays out
  /// every game the same way.
  final List<ReadFact> readFacts;

  /// The game's state when it was written: ahead, in_play or final.
  final String? state;

  static WeekAnalysisSection decode(Map<String, dynamic> json) =>
      WeekAnalysisSection(
        title: json['title'] as String,
        body: [for (final p in json['body'] as List? ?? const []) '$p'],
        gameId: json['gameId'] as String?,
        kicker: json['kicker'] as String?,
        state: json['state'] as String?,
        facts: [
          for (final f in json['facts'] as List? ?? const [])
            if (f is Map)
              (
                label: '${f['label']}',
                value: f['unit'] == null
                    ? '${f['value']}'
                    : '${f['value']} ${f['unit']}',
              ),
        ],
        readFacts: [
          for (final f in json['facts'] as List? ?? const [])
            if (f is Map && f['kind'] is String)
              ReadFact.decode(Map<String, dynamic>.from(f)),
        ],
      );
}

/// One figure of a game's read, with its kind: `win` (a side, in 100 sims),
/// `total` (the middle, points), `overtime` (in 100), `boardSpread` (the
/// favourite's line), `boardTotal`, `final` (a side's points), `clock` (a
/// starting quarterback's seconds, beside tonight's defensive play-caller)
/// or `prop` (a player's line and its lean).
@immutable
class ReadFact {
  const ReadFact({
    required this.kind,
    required this.label,
    required this.unit,
    this.value,
    this.team,
    this.player,
    this.playerId,
    this.propId,
    this.words,
    this.side,
    this.per100,
    this.position,
    this.quick,
    this.leagueQuick,
    this.against,
    this.settled,
  });
  final String kind, label, unit;
  final double? value;
  final String? team, player, playerId, propId, words, side, position;

  /// A prop's lean, in 100 sims; a clock's throws out before 2.5 seconds,
  /// his and the league's, in 100.
  final int? per100, quick, leagueQuick;

  /// A clock: tonight's defensive play-caller, what his defenses did to
  /// every passer (seconds later than usual, completions in 100 at the same
  /// clock) and how many times this passer has faced them.
  final ({String name, double seconds, double? completion, int meetings})?
  against;

  /// A settled prop: his number and whether the lean hit (null: a push).
  final ({double? value, bool? hit})? settled;

  static ReadFact decode(Map<String, dynamic> j) {
    final a = j['against'], s = j['settled'];
    return ReadFact(
      kind: '${j['kind']}',
      label: '${j['label'] ?? ''}',
      unit: '${j['unit'] ?? ''}',
      value: (j['value'] as num?)?.toDouble(),
      team: j['team'] as String?,
      player: j['player'] as String?,
      playerId: j['playerId'] as String?,
      propId: j['propId'] as String?,
      words: j['words'] as String?,
      side: j['side'] as String?,
      position: j['position'] as String?,
      per100: (j['per100'] as num?)?.toInt(),
      quick: (j['quick'] as num?)?.toInt(),
      leagueQuick: (j['leagueQuick'] as num?)?.toInt(),
      against: a is Map && a['seconds'] is num
          ? (
              name: '${a['name'] ?? ''}',
              seconds: (a['seconds'] as num).toDouble(),
              completion: (a['completion'] as num?)?.toDouble(),
              meetings: (a['meetings'] as num? ?? 0).toInt(),
            )
          : null,
      settled: s is Map
          ? (value: (s['value'] as num?)?.toDouble(), hit: s['hit'] as bool?)
          : null,
    );
  }
}

/// The published week analyses, read through the same sealed assets as the
/// readings and checked against the index's digest. One week at a time; a
/// week analysis is small (a few KB), well inside the phone's 512 KB decode.
class WeekAnalysisRepository {
  WeekAnalysisRepository({required this.assets});
  final AssetBundle assets;
  Future<WeekAnalysis?>? _latest;

  void invalidate() => _latest = null;

  /// The newest published week, or [week] of [season] when asked; null
  /// while none is published.
  Future<WeekAnalysis?> latest({int? season, int? week}) {
    if (season == null || week == null) return _latest ??= _load(null, null);
    return _load(season, week);
  }

  Future<WeekAnalysis?> _load(int? season, int? week) async {
    final Object? index;
    try {
      index = decodeJson(
        await assets.loadString('assets/analysis/index.json'),
        what: 'The week analysis index',
      );
    } on FlutterError {
      // Not in this build or this week: nothing is published yet.
      return null;
    }
    if (index is! Map || index['object'] != 'QuantlayWeekAnalysisIndexV1') {
      throw const FormatException('Unknown week analysis index.');
    }
    final weeks = [
      for (final row in index['weeks'] as List)
        Map<String, dynamic>.from(row as Map),
    ];
    if (weeks.isEmpty) return null;
    int order(Map<String, dynamic> r) =>
        (r['season'] as num).toInt() * 100 + (r['week'] as num).toInt();
    final row = season == null || week == null
        ? (weeks..sort((a, b) => order(a).compareTo(order(b)))).last
        : weeks.where((r) => order(r) == season * 100 + week).firstOrNull;
    if (row == null) return null;
    final path = '${row['path']}';
    if (path.contains('/') || !path.endsWith('.json')) {
      throw const FormatException('Unknown week analysis source.');
    }
    final data = await assets.load('assets/analysis/$path');
    final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    if (sha256.convert(bytes).toString() != row['sha256']) {
      throw const FormatException('Week analysis source changed.');
    }
    final body = decodeJson(utf8.decode(bytes), what: 'A week analysis');
    return WeekAnalysis.decode(Map<String, dynamic>.from(body as Map));
  }
}
