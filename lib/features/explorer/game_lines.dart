import 'package:flutter/foundation.dart';

/// Where a game's line comes from: the forecast's own saved line, or a
/// book's pregame main line from the game's market catalog.
enum GameLineSource { forecast, book }

/// One line a game's quick question is asked at, and where it came from.
///
/// A total is its points line (over 42.5). A spread is the favourite and its
/// handicap in points: 2.5 for a favourite at −2.5, whose cover reads "by
/// 3+". Every line is read from a source, never assumed: a game with no line
/// for a question does not ask it.
@immutable
class GameLine {
  const GameLine.forecast(this.value)
    : side = 'G',
      source = GameLineSource.forecast,
      book = null,
      quotedAt = null,
      kickoff = null;
  const GameLine.book(
    this.value, {
    required this.side,
    required String this.book,
    required DateTime this.quotedAt,
    required DateTime this.kickoff,
  }) : source = GameLineSource.book;

  /// The total's points, or the favourite's handicap in points.
  final double value;

  /// 'G' for the game's total; for a spread, the favourite: 'H' or 'A'.
  final String side;
  final GameLineSource source;

  /// The book, as its catalog names it, the time of the quote the line was
  /// read from and the kickoff it came before; null for the forecast's own.
  final String? book;
  final DateTime? quotedAt, kickoff;

  bool get home => side == 'H';

  /// The line as a book writes it: 42.5, 3.
  String get number => value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toString();

  /// The winning margin that covers the spread: 3 at −2.5, 4 at −3.
  int get by => value.floor() + 1;

  /// The spread on the home-minus-away margin axis: +2.5 for a home
  /// favourite at −2.5, −2.5 for an away one.
  double get homeMargin => side == 'A' ? -value : value;

  /// Whether a final home-minus-away [margin] covers this spread.
  bool coveredBy(int margin) => side == 'A' ? margin < -value : margin > value;

  /// How long before kickoff the book's quote was taken.
  Duration? get lead => quotedAt == null || kickoff == null
      ? null
      : kickoff!.difference(quotedAt!);

  @override
  bool operator ==(Object other) =>
      other is GameLine &&
      other.value == value &&
      other.side == side &&
      other.source == source &&
      other.book == book &&
      other.quotedAt == quotedAt &&
      other.kickoff == kickoff;
  @override
  int get hashCode =>
      Object.hash(value, side, source, book, quotedAt, kickoff);
}

/// One main line a book quoted, as the game's market catalog carries it:
/// the full-game total ('TOTAL', entity 'G', over [line]) or one side's
/// spread ('SPREAD', entity 'H' or 'A': that side's margin over [line]),
/// with the time of the quote.
@immutable
class BookLine {
  const BookLine({
    required this.book,
    required this.species,
    required this.entity,
    required this.line,
    required this.quotedAt,
  });
  final String book, species, entity;
  final double line;
  final DateTime quotedAt;

  @override
  bool operator ==(Object other) =>
      other is BookLine &&
      other.book == book &&
      other.species == species &&
      other.entity == entity &&
      other.line == line &&
      other.quotedAt == quotedAt;
  @override
  int get hashCode => Object.hash(book, species, entity, line, quotedAt);
}

/// A game's lines for its quick questions: the total and the spread.
///
/// One resolver ([resolve]) reads both, the way What resolved reads the
/// total: the forecast's own saved line first; else the pregame main line
/// of the first book, in [bookOrder], that quoted one before kickoff; else
/// none. No forecast saves a spread, so the spread is a book's or none. A
/// question without a line is withdrawn, never asked at a default.
@immutable
class GameLines {
  const GameLines({this.total, this.margin});
  final GameLine? total, margin;

  /// The books the resolver reads, in order; any other book follows, by
  /// name.
  static const bookOrder = [
    'draftkings',
    'fanduel',
    'betmgm',
    'williamhill_us',
    'betrivers',
    'fanatics',
    'bovada',
    'betonlineag',
    'lowvig',
    'mybookieag',
    'betus',
  ];

  /// The main lines read from each game's catalog, and each game's kickoff
  /// from the schedule. A catalog's lines are kept once read, so a page
  /// that no longer holds the catalog still asks at the same line.
  static final _book = <String, List<BookLine>>{};
  static final _kickoffs = <String, DateTime>{};
  static final _resolved = <String, (int, double?, DateTime?, GameLines)>{};

  /// Moves whenever a game's lines may have: a catalog's lines or the
  /// schedule's kickoffs read. Pages that ask questions listen to it.
  static final revision = ValueNotifier<int>(0);

  /// Keeps the main lines one catalog quotes for [gameId]. A catalog that
  /// quotes none leaves the lines already read in place, as does any
  /// catalog when [replace] is false and the game has lines already.
  static void rememberBook(
    String gameId,
    List<BookLine> lines, {
    bool replace = true,
  }) {
    final held = _book[gameId];
    if (lines.isEmpty ||
        (held != null && (!replace || listEquals(held, lines)))) {
      return;
    }
    _book[gameId] = List.unmodifiable(lines);
    revision.value++;
  }

  /// Keeps the schedule's kickoffs: a book's line is admitted only from a
  /// quote taken before its game's kickoff. Only a game whose book lines are
  /// already held can ask anew, so only that moves [revision].
  static void rememberKickoffs(Map<String, DateTime> kickoffs) {
    var moved = false;
    for (final e in kickoffs.entries) {
      if (_kickoffs[e.key] == e.value) continue;
      _kickoffs[e.key] = e.value;
      moved = moved || _book.containsKey(e.key);
    }
    if (moved) revision.value++;
  }

  @visibleForTesting
  static void forget() {
    _book.clear();
    _kickoffs.clear();
    _resolved.clear();
    revision.value++;
  }

  /// [gameId]'s lines: [savedTotal], the forecast's own total line, when it
  /// saved one; otherwise, and for the spread, the first book's newest main
  /// line quoted at or before [kickoff] (the schedule's when not given). A
  /// game whose kickoff is unknown admits no book line: nothing shows the
  /// quote came before the game.
  static GameLines resolve({
    required String gameId,
    double? savedTotal,
    DateTime? kickoff,
  }) {
    final at = kickoff ?? _kickoffs[gameId];
    final held = _resolved[gameId];
    if (held != null &&
        held.$1 == revision.value &&
        held.$2 == savedTotal &&
        held.$3 == at) {
      return held.$4;
    }
    final quoted = at == null
        ? const <BookLine>[]
        : [
            for (final l in _book[gameId] ?? const <BookLine>[])
              if (!l.quotedAt.isAfter(at)) l,
          ];
    final lines = GameLines(
      total: savedTotal != null && savedTotal.isFinite
          ? GameLine.forecast(savedTotal)
          : _bookTotal(quoted, at),
      margin: _bookSpread(quoted, at),
    );
    _resolved[gameId] = (revision.value, savedTotal, at, lines);
    return lines;
  }

  static List<String> _books(List<BookLine> lines) {
    final named = {for (final l in lines) l.book};
    return [
      for (final book in bookOrder)
        if (named.contains(book)) book,
      ...(named.difference(bookOrder.toSet()).toList()..sort()),
    ];
  }

  static BookLine? _newest(Iterable<BookLine> lines) {
    BookLine? newest;
    for (final l in lines) {
      if (newest == null ||
          l.quotedAt.isAfter(newest.quotedAt) ||
          // The same moment on both sides of a spread: the favourite's own
          // offer, which carries the positive line.
          (l.quotedAt == newest.quotedAt && l.line > newest.line)) {
        newest = l;
      }
    }
    return newest;
  }

  static GameLine? _bookTotal(List<BookLine> quoted, DateTime? at) {
    for (final book in _books(quoted)) {
      final l = _newest(
        quoted.where((l) => l.book == book && l.species == 'TOTAL'),
      );
      if (l != null) {
        return GameLine.book(
          l.line,
          side: 'G',
          book: book,
          quotedAt: l.quotedAt,
          kickoff: at!,
        );
      }
    }
    return null;
  }

  static GameLine? _bookSpread(List<BookLine> quoted, DateTime? at) {
    for (final book in _books(quoted)) {
      final l = _newest(
        quoted.where((l) => l.book == book && l.species == 'SPREAD'),
      );
      if (l == null) continue;
      // A pick'em names no favourite; who wins is already asked.
      if (l.line == 0) return null;
      return GameLine.book(
        l.line.abs(),
        side: l.line > 0 ? l.entity : (l.entity == 'H' ? 'A' : 'H'),
        book: book,
        quotedAt: l.quotedAt,
        kickoff: at!,
      );
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is GameLines && other.total == total && other.margin == margin;
  @override
  int get hashCode => Object.hash(total, margin);
}
