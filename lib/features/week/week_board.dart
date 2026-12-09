import 'dart:async';

import 'package:flutter/foundation.dart';

import '../reading/game_reading.dart';
import '../reading/game_reading_repository.dart';

/// What the week page shows of one game before it is opened (owner
/// 2026-10-05, the board's "This week"): who wins, the total against the
/// book's line, and how many lines it answers. A few numbers, kept; the
/// reading they come from is let go.
@immutable
class WeekGameSummary {
  const WeekGameSummary({
    required this.gameId,
    required this.away,
    required this.home,
    required this.win,
    required this.tie,
    required this.total,
    required this.lines,
    this.line,
    this.over,
    this.strong = 0,
    this.strongest = 0,
    this.isMarginal = false,
  });
  final String gameId, away, home;
  final Map<String, int> win;
  final int? tie;
  final bool isMarginal;

  /// The middle of the sims' total points, and the book's total line with
  /// how many of 100 sims go over it (from the reading's twenty dots).
  final double? total;
  final double? line;
  final int? over;

  /// The props the books price, as the Props tab lists them (owner 2026-10-14); every forecast prop when the
  /// reading does not count them.
  final int lines;

  /// Its strong calls: props the sims lean to at [strongFrom] in 100 or
  /// more (the reading's own "Strong lean"), and its strongest call's count.
  final int strong, strongest;

  /// Where a reading's lean is called strong.
  static const strongFrom = 70;

  /// The side the sims favour and its count; even reads the home side.
  String? get favourite => win[away] == null || win[home] == null
      ? null : win[away]! > win[home]! ? away : home;
  int? get favouriteWin => favourite == null ? null : win[favourite];

  factory WeekGameSummary.of(GameReading r) {
    final g = r.game;
    final line = g.board?.total;
    final dots = g.total?.dots ?? const <double>[];
    // The summary's leans at the priced lines (a backend summary carries no rows), else the reading's own props.
    final coverage = r.propsRef?.lines;
    final leans = coverage?.leans ??
        [for (final p in r.props) if (!p.binary && p.lean != null) p.lean!.per100];
    return WeekGameSummary(
      gameId: r.gameId,
      away: r.away,
      home: r.home,
      win: Map.unmodifiable(g.win),
      tie: g.tie,
      total: g.total?.middle,
      isMarginal: r.isMarginal,
      line: line,
      over: line == null || dots.length != 20
          ? null
          : dots.where((d) => d > line).length * 5,
      lines: coverage?.props ?? r.propsCount ?? r.props.length,
      strong: leans.where((n) => n >= strongFrom).length,
      strongest: leans.fold(0, (n, l) => l > n ? l : n),
    );
  }
}

/// The week's summaries, read one game at a time in the order asked (the
/// featured game first), each reading let go once its numbers are taken.
/// A game whose reading cannot be read stays without a summary.
class WeekBoard extends ChangeNotifier {
  WeekBoard({required this.readings});
  final GameReadingRepository readings;

  final _summaries = <String, WeekGameSummary>{};
  final _missing = <String>{};
  final _queue = <String>[];
  bool _reading = false, _disposed = false;

  WeekGameSummary? of(String gameId) => _summaries[gameId];

  /// No summary will come for [gameId]: no reading is published for it.
  bool missing(String gameId) => _missing.contains(gameId);

  /// Reads the summaries of [gameIds] not yet read, in this order.
  void want(Iterable<String> gameIds) {
    for (final id in gameIds) {
      if (_summaries.containsKey(id) ||
          _missing.contains(id) ||
          _queue.contains(id)) {
        continue;
      }
      _queue.add(id);
    }
    if (!_reading && _queue.isNotEmpty) unawaited(_drain());
  }

  Future<void> _drain() async {
    _reading = true;
    while (_queue.isNotEmpty && !_disposed) {
      final id = _queue.removeAt(0);
      try {
        _summaries[id] = WeekGameSummary.of(await readings.peek(id));
      } catch (_) {
        _missing.add(id);
      }
      if (!_disposed) notifyListeners();
    }
    _reading = false;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
