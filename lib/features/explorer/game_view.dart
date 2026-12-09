import 'dart:convert';
import '../../platform/preferences_service.dart';

import '../markets/market_contract.dart';
import '../markets/market_population.dart';
import '../markets/market_result.dart';
import '../what_if/conditioned_view.dart' show ViewSnapshot;
import 'explorer_bundle.dart';
import 'path_window.dart';
import '../../platform/main_thread_decode.dart';

/// A sentence describes a subset of one immutable saved population.
class GameViewQuestion {
  const GameViewQuestion(this.label, this.definition);
  final String label;
  final MarketDefinition definition;
  Map<String, dynamic> toJson() => {
    'label': label,
    'definition': definition.toJson(),
  };
  factory GameViewQuestion.fromJson(Map<String, dynamic> j) => GameViewQuestion(
    j['label'] as String,
    MarketDefinition.fromJson(j['definition'] as Map<String, dynamic>),
  );
}

enum GameViewCompare { none, baseline, market }

class GameView {
  const GameView({
    required this.id,
    required this.snapshot,
    required this.first,
    this.second,
    this.join = MarketJoin.all,
    this.period = MarketPeriod.fullGame,
    this.population,
    this.compare = GameViewCompare.none,
    this.name,
    this.windows = const [],
    this.windowSentence,
  });
  final String id;
  final ViewSnapshot snapshot;
  final GameViewQuestion first;
  final GameViewQuestion? second;
  final MarketJoin join;
  final MarketPeriod period;
  final GameView? population;
  final GameViewCompare compare;
  final String? name;
  final List<PathWindow> windows;
  final String? windowSentence;
  String get connector => switch (join) {
    MarketJoin.all => 'and',
    MarketJoin.any => 'or',
    MarketJoin.without => 'without',
  };
  String get sentence => windows.isNotEmpty
      ? windowSentence!
      : '${first.label}${second == null ? '' : ' $connector ${second!.label}'}'
            '${period == MarketPeriod.fullGame ? '' : ' · ${periodLabel(period)}'}';
  String get label => name?.trim().isNotEmpty == true ? name!.trim() : sentence;
  String get description =>
      '${population == null ? '' : 'Among ${population!.label}, '}$sentence';
  MarketQuery get query => MarketQuery(
    snapshotKey:
        '${snapshot.worldRef}|${snapshot.populationRef}|${snapshot.digest}',
    revision: 0,
    join: second == null ? MarketJoin.all : join,
    population: population?.query,
    displayLabel: description,
    clauses: windows.isNotEmpty
        ? [
            for (final (i, window) in windows.indexed)
              ..._windowClauses(window, i),
          ]
        : [
            MarketClause(
              id: 'view-first',
              definition: first.definition.during(period),
            ),
            if (second != null)
              MarketClause(
                id: 'view-second',
                definition: second!.definition.during(period),
              ),
          ],
  );
  List<MarketClause> _windowClauses(PathWindow w, int i) {
    MarketDefinition at(int value, MarketComparator comparator) =>
        MarketDefinition(
          gameId: snapshot.gameId,
          family: MarketFamily.spread,
          period: w.period,
          entity: 'H',
          subject: first.definition.subject,
          species: 'SPREAD',
          comparator: comparator,
          line: value.toDouble(),
        );
    return [
      MarketClause(
        id: 'window-$i-low',
        definition: at(w.low, MarketComparator.atLeast),
      ),
      MarketClause(
        id: 'window-$i-high',
        definition: at(w.high, MarketComparator.atMost),
      ),
    ];
  }

  factory GameView.fromWindows(
    ExplorerBundle b,
    List<PathWindow> windows, {
    String? id,
    String? name,
  }) {
    if (windows.isEmpty || windows.length > PathWindow.limit) {
      throw const FormatException('Choose one or two checkpoint windows.');
    }
    for (final w in windows) {
      w.validate();
    }
    final sentence =
        'Games where ${windows.map((w) => w.sentence(b)).join(' and ')}';
    return GameView(
      id: id ?? 'fan-${DateTime.now().microsecondsSinceEpoch}',
      snapshot: ViewSnapshot.fromMember(b.member),
      first: GameViewQuestion(
        sentence,
        windows.first.clauses(b, 0).first.definition,
      ),
      windows: List.unmodifiable(windows),
      windowSentence: sentence,
      compare: GameViewCompare.baseline,
      name: name,
    );
  }
  GameView copy({
    GameViewQuestion? first,
    GameViewQuestion? second,
    MarketJoin? join,
    MarketPeriod? period,
    GameView? population,
    bool clearSecond = false,
    bool clearPopulation = false,
    GameViewCompare? compare,
    String? name,
    String? id,
  }) => GameView(
    id: id ?? this.id,
    snapshot: snapshot,
    first: first ?? this.first,
    second: clearSecond ? null : second ?? this.second,
    join: join ?? this.join,
    period: period ?? this.period,
    population: clearPopulation ? null : population ?? this.population,
    compare: compare ?? this.compare,
    name: name ?? this.name,
    windows: windows,
    windowSentence: windowSentence,
  );
  void validate(MarketPopulation p) {
    for (final w in windows) {
      w.validate();
    }
    if (windows.isNotEmpty &&
        windowSentence !=
            'Games where ${windows.map((w) => w.sentence(p.bundle)).join(' and ')}') {
      throw const FormatException(
        'The saved sentence does not match its checkpoint ranges.',
      );
    }
    if (windows.length > PathWindow.limit ||
        (windows.isNotEmpty &&
            (windowSentence == null || population != null || second != null)) ||
        !snapshot.matches(p.bundle) ||
        population?.population != null ||
        population?.id == id ||
        id.isEmpty ||
        label.length > 240) {
      throw const FormatException(
        'This view does not match the saved forecast.',
      );
    }
    for (final clause in query.clauses) {
      final reason = p.unavailable(clause.definition);
      if (reason != null) throw FormatException(reason);
    }
    population?.validate(p);
  }

  MarketResult evaluate(MarketPopulation p) {
    validate(p);
    return MarketResult.evaluate(p, query);
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'snapshot': snapshot.toJson(),
    'first': first.toJson(),
    'second': second?.toJson(),
    'join': join.name,
    'period': period.name,
    'population': population?.toJson(),
    'compare': compare.name,
    'name': name,
    if (windows.isNotEmpty) 'windows': windows.map((w) => w.toJson()).toList(),
    if (windows.isNotEmpty) 'windowSentence': windowSentence,
  };
  factory GameView.fromJson(Map<String, dynamic> j, {int depth = 0}) {
    if (depth > 1 || (depth == 1 && j['population'] != null)) {
      throw const FormatException('Only one saved parent is supported.');
    }
    return GameView(
      id: j['id'] as String,
      snapshot: ViewSnapshot.fromJson(j['snapshot'] as Map<String, dynamic>),
      first: GameViewQuestion.fromJson(j['first'] as Map<String, dynamic>),
      second: j['second'] == null
          ? null
          : GameViewQuestion.fromJson(j['second'] as Map<String, dynamic>),
      join: MarketJoin.values.byName(j['join'] as String),
      period: MarketPeriod.values.byName(j['period'] as String),
      population: j['population'] == null
          ? null
          : GameView.fromJson(
              j['population'] as Map<String, dynamic>,
              depth: depth + 1,
            ),
      compare: GameViewCompare.values.byName(j['compare'] as String),
      name: j['name'] as String?,
      windows: [
        for (final w in j['windows'] as List? ?? const [])
          PathWindow.fromJson(w as Map<String, dynamic>),
      ],
      windowSentence: j['windowSentence'] as String?,
    );
  }
  String get token => base64Url.encode(
    utf8.encode(jsonEncode({'version': 1, 'view': toJson()})),
  );
  Uri link(Uri base) =>
      base.replace(queryParameters: {'view': token}, fragment: '');
  static GameView decode(String token) {
    if (token.length > 24000) {
      throw const FormatException('View link is too long.');
    }
    final j = decodeJson(
      utf8.decode(base64Url.decode(base64Url.normalize(token))),
    ) as Map<String, dynamic>;
    if (j['version'] != 1) throw const FormatException('Unknown view version.');
    return GameView.fromJson(j['view'] as Map<String, dynamic>);
  }
}

class GameViewLibrary {
  GameViewLibrary({
    List<GameView>? initial,
    this.preferences = const LocalPreferencesService(),
  }) {
    if (initial != null) {
      entries.addAll(initial);
      return;
    }
    try {
      final raw = preferences.read(key);
      if (raw != null) {
        entries.addAll(
          (decodeJson(raw) as List).map(
            (j) => GameView.fromJson(j as Map<String, dynamic>),
          ),
        );
      }
    } catch (_) {
      /* A corrupt local draft must not stop a saved game opening. */
    }
  }
  static const key = 'quantlay.gameViews.v1', limit = 6;
  final List<GameView> entries = [];
  List<GameView> forGame(ExplorerBundle b) =>
      entries.where((v) => v.snapshot.matches(b)).take(limit).toList();
  bool put(GameView view, {String? replaceId}) {
    final same = entries
        .where(
          (v) =>
              v.snapshot.digest == view.snapshot.digest &&
              v.snapshot.gameId == view.snapshot.gameId,
        )
        .toList();
    final target = entries.indexWhere(
      (v) =>
          v.snapshot.digest == view.snapshot.digest &&
          v.snapshot.gameId == view.snapshot.gameId &&
          v.id == (replaceId ?? view.id),
    );
    if (target < 0 && same.length >= limit) return false;
    if (target < 0) {
      entries.add(view);
    } else {
      entries[target] = view;
    }
    _save();
    return true;
  }

  void remove(GameView view) {
    entries.removeWhere(
      (v) => v.id == view.id && v.snapshot.digest == view.snapshot.digest,
    );
    _save();
  }

  final PreferencesService preferences;
  void _save() =>
      preferences.write(key, jsonEncode(entries.map((v) => v.toJson()).toList()));
}

/// Controls and typed questions resolve to these same admitted definitions.
class GameViewChoices {
  GameViewChoices(this.population) {
    final b = population.bundle;
    // The spread and the total at the game's own lines; a question the game
    // has no line for is not offered.
    for (final q in [
      ExplorerQuestion.homeBySeven,
      ExplorerQuestion.over,
      ExplorerQuestion.awayWin,
      ExplorerQuestion.homeWin,
    ]) {
      final d = MarketDefinition.forQuestion(b, q);
      if (d == null) continue;
      add(
        GameViewQuestion(switch (q) {
          ExplorerQuestion.homeBySeven => switch (b.marginClaim) {
            (final side, final by)? => '$side by $by or more',
            null => d.label,
          },
          ExplorerQuestion.over => b.questionLabel(q),
          ExplorerQuestion.awayWin => '${b.away} wins',
          _ => '${b.home} wins',
        }, d),
      );
    }
    add(
      GameViewQuestion(
        'Overtime',
        MarketDefinition(
          gameId: b.member.gameId,
          family: MarketFamily.total,
          period: MarketPeriod.fullGame,
          entity: 'G',
          subject: 'Game',
          species: 'OVERTIME',
          comparator: MarketComparator.atLeast,
          line: 1,
        ),
      ),
    );
    for (final m in population.measures.values) {
      if (['TOTAL', 'SPREAD', 'MONEYLINE'].contains(m.species)) continue;
      final values = m.values.whereType<int>().toList()..sort();
      if (values.isEmpty) continue;
      final subject = switch (m.entity) {
        'H' => b.homeCode,
        'A' => b.awayCode,
        _ =>
          (population.identities[m.entity] as Map?)?['name'] as String? ??
              m.label,
      };
      final ref = population.references
          .where(
            (r) =>
                r['entity'] == m.entity &&
                r['species'] == m.species &&
                r['line'] is num,
          )
          .firstOrNull;
      final line = m.binary
          ? 1.0
          : (ref?['line'] as num?)?.toDouble() ??
                values[values.length ~/ 2] + .5;
      final d = MarketDefinition(
        gameId: b.member.gameId,
        family: familyOfSpecies(m.species, m.entity),
        period: MarketPeriod.fullGame,
        entity: m.entity,
        subject: subject,
        species: m.species,
        comparator: m.binary ? MarketComparator.atLeast : MarketComparator.over,
        line: line,
      );
      add(GameViewQuestion(d.label, d));
    }
  }
  final MarketPopulation population;
  final List<GameViewQuestion> questions = [];
  final Map<String, MarketResult> _cache = {};

  /// An exact question to type, at the game's own lines: "KC by 3+ and
  /// total over 42.5", or who wins where the game has no spread.
  String get example {
    final b = population.bundle;
    return [
      switch (b.marginClaim) {
        (final side, final by)? => '$side by $by+',
        null => '${b.homeCode} wins',
      },
      if (b.lines.total case final t?) 'total over ${t.number}',
    ].join(' and ');
  }
  void add(GameViewQuestion q) {
    if (population.unavailable(q.definition) == null &&
        !questions.any((v) => v.definition.identity == q.definition.identity)) {
      questions.add(q);
    }
  }

  MarketResult result(GameView v) =>
      _cache.putIfAbsent(v.query.contentKey, () => v.evaluate(population));
  List<MarketPeriod> periods(GameView view) => MarketPeriod.values
      .where(
        (p) => [
          view.first,
          if (view.second != null) view.second!,
        ].every((q) => population.unavailable(q.definition.during(p)) == null),
      )
      .toList();
  List<GameViewQuestion> suggestions(
    GameView draft, {
    required bool second,
    String search = '',
  }) {
    final candidates = [...questions];
    final parsed = parseQuestion(search);
    if (parsed != null &&
        !candidates.any(
          (q) => q.definition.identity == parsed.definition.identity,
        )) {
      candidates.add(parsed);
    }
    final words = search
        .toLowerCase()
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty);
    final legal = candidates.where((q) {
      if (second && q.definition.identity == draft.first.definition.identity) {
        return false;
      }
      if (population.unavailable(q.definition.during(draft.period)) != null) {
        return false;
      }
      if (words.isNotEmpty &&
          q != parsed &&
          !words.every((w) => q.label.toLowerCase().contains(w))) {
        return false;
      }
      return result(second ? draft.copy(second: q) : draft.copy(first: q))
              .contradiction ==
          null;
    }).toList();
    final before = result(draft).count;
    legal.sort((a, b) {
      final ac = result(second ? draft.copy(second: a) : draft.copy(first: a))
          .count;
      final bc = result(second ? draft.copy(second: b) : draft.copy(first: b))
          .count;
      final rank = (bc - before).abs().compareTo((ac - before).abs());
      return rank != 0 ? rank : a.label.compareTo(b.label);
    });
    return legal.take(6).toList();
  }

  GameViewQuestion? parseQuestion(String raw) {
    var text = raw.toLowerCase().trim().replaceAll(RegExp(r'[?.!]$'), '');
    if (text.isEmpty) return null;
    final exact = questions
        .where(
          (q) =>
              q.label.toLowerCase() == text ||
              q.definition.label.toLowerCase() == text,
        )
        .firstOrNull;
    if (exact != null) return exact;
    final b = population.bundle;
    for (final (code, name) in [(b.homeCode, b.home), (b.awayCode, b.away)]) {
      if (text == '${code.toLowerCase()} wins' ||
          text == '${name.toLowerCase()} to win') {
        return questions.firstWhere(
          (q) =>
              q.definition.species == 'MONEYLINE' &&
              q.definition.subject == code,
        );
      }
      final match = RegExp(
        '^(?:${RegExp.escape(code.toLowerCase())}|${RegExp.escape(name.toLowerCase())}) (?:by|ahead by) (\\d+)(?:\\+| or more)?\$',
      ).firstMatch(text);
      if (match != null) {
        final d = MarketDefinition(
          gameId: b.member.gameId,
          family: MarketFamily.spread,
          period: MarketPeriod.fullGame,
          entity: code == b.homeCode ? 'H' : 'A',
          subject: code,
          species: 'SPREAD',
          comparator: MarketComparator.atLeast,
          line: double.parse(match[1]!),
        );
        return GameViewQuestion('$code by ${match[1]} or more', d);
      }
    }
    final total = RegExp(
      r'^(?:total )?(over|under) (\d+(?:\.\d+)?)(?: points)?$',
    ).firstMatch(text);
    if (total != null) {
      final d = MarketDefinition(
        gameId: b.member.gameId,
        family: MarketFamily.total,
        period: MarketPeriod.fullGame,
        entity: 'G',
        subject: 'Game',
        species: 'TOTAL',
        comparator: total[1] == 'over'
            ? MarketComparator.over
            : MarketComparator.under,
        line: double.parse(total[2]!),
      );
      return GameViewQuestion(d.label, d);
    }
    for (final q in questions.where(
      (q) => q.definition.family == MarketFamily.player,
    )) {
      final d = q.definition, name = q.definition.subject.toLowerCase();
      final match = RegExp(
        '^(?:${RegExp.escape(name)}|${RegExp.escape(name.split(' ').last)}) (?:${RegExp.escape(measureLabel(d.species).toLowerCase())} )?(over|under) (\\d+(?:\\.\\d+)?)\$',
      ).firstMatch(text);
      if (match != null) {
        final next = MarketDefinition(
          gameId: d.gameId,
          family: d.family,
          period: d.period,
          entity: d.entity,
          subject: d.subject,
          species: d.species,
          comparator: match[1] == 'over'
              ? MarketComparator.over
              : MarketComparator.under,
          line: double.parse(match[2]!),
        );
        // A surname without a measure must identify exactly one retained stat.
        final ambiguous =
            !text.contains(measureLabel(d.species).toLowerCase()) &&
            questions
                    .where(
                      (p) =>
                          p.definition.entity == d.entity &&
                          p.definition.family == MarketFamily.player,
                    )
                    .length >
                1;
        if (ambiguous) {
          final exactStat = questions
              .where(
                (q) =>
                    q.definition.entity == d.entity &&
                    q.definition.line == next.line &&
                    q.definition.comparator == next.comparator,
              )
              .toList();
          return exactStat.length == 1 ? exactStat.single : null;
        }
        return GameViewQuestion(next.label, next);
      }
    }
    return null;
  }

  GameView? compile(String raw, GameView base) {
    var text = raw.trim().replaceFirst(
      RegExp(r'^(show |where )', caseSensitive: false),
      '',
    );
    var period = base.period;
    for (final p in MarketPeriod.values) {
      final suffix = RegExp(
        ' (?:in|during|sliced by) (?:the )?${RegExp.escape(periodLabel(p).split(' · ').first)}\$',
        caseSensitive: false,
      );
      if (suffix.hasMatch(text)) {
        text = text.replaceFirst(suffix, '');
        period = p;
        break;
      }
    }
    const numbers = {
      'one': '1',
      'two': '2',
      'three': '3',
      'four': '4',
      'five': '5',
      'six': '6',
      'seven': '7',
      'eight': '8',
      'nine': '9',
      'ten': '10',
    };
    for (final word in numbers.entries) {
      text = text.replaceAll(
        RegExp('\\b${word.key}\\b', caseSensitive: false),
        word.value,
      );
    }
    text = text.replaceAllMapped(
      RegExp(r'(\d+)\s+or\s+more', caseSensitive: false),
      (m) => '${m[1]}+',
    );
    final joiner = RegExp(r'\s+(and|or|without)\s+', caseSensitive: false);
    final split = joiner.allMatches(text).toList();
    if (split.length > 1) return null;
    final a = parseQuestion(
      split.isEmpty ? text : text.substring(0, split.single.start),
    );
    final b = split.isEmpty
        ? null
        : parseQuestion(text.substring(split.single.end));
    if (a == null || (split.isNotEmpty && b == null)) return null;
    final view = base.copy(
      first: a,
      second: b,
      clearSecond: b == null,
      join: split.isEmpty
          ? MarketJoin.all
          : switch (split.single[1]!.toLowerCase()) {
              'or' => MarketJoin.any,
              'without' => MarketJoin.without,
              _ => MarketJoin.all,
            },
      period: period,
    );
    if (!periods(view).contains(period)) return null;
    return result(view).contradiction == null ? view : null;
  }
}
