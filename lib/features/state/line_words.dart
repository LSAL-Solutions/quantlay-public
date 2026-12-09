import '../explorer/game_lines.dart';
import 'provenance_words.dart';
import 'words_text.dart';

/// A game's lines: where the total and the spread its quick questions ask
/// at come from (GameLines). A question is asked at the forecast's own saved
/// line or a book's pregame main line, named; without either it is not
/// asked, and no copy names a number in its place.
abstract final class LineWords {
  /// The books by the names they trade under; any other by its catalog key.
  static String book(String key) => switch (key) {
    'draftkings' => 'DraftKings',
    'fanduel' => 'FanDuel',
    'betmgm' => 'BetMGM',
    'williamhill_us' => 'Caesars',
    'betrivers' => 'BetRivers',
    'fanatics' => 'Fanatics',
    'bovada' => 'Bovada',
    'betonlineag' => 'BetOnline.ag',
    'lowvig' => 'LowVig.ag',
    'mybookieag' => 'MyBookie.ag',
    'betus' => 'BetUS',
    _ => key,
  };

  /// Where a line comes from, mid-sentence: "the forecast’s own saved
  /// line", "DraftKings main line, 5 minutes before kickoff".
  static String _from(GameLine line) => switch (line) {
    GameLine(book: final b?, lead: final lead?) =>
      '${book(b)} main line, ${ProvenanceWords.span(lead)} before kickoff',
    _ => 'the forecast’s own saved line',
  };

  /// Where a line comes from: "The forecast’s own saved line", or
  /// "DraftKings main line, 5 minutes before kickoff". Null without a line.
  static String? source(GameLine? line) =>
      line == null ? null : sentenceCase(_from(line));

  /// A book's line alone, for the places that name a source only where it
  /// is not the forecast's own (a question's tooltip).
  static String? bookSource(GameLine? line) =>
      line?.source == GameLineSource.book ? source(line) : null;

  /// A question and the line it asks at, as the saved world's details list
  /// them: "Total over 42.5: the forecast’s own saved line." or "KC by 3+:
  /// DraftKings main line, 5 minutes before kickoff (KC −2.5)."
  static String askedAt(String question, GameLine line, {String? written}) =>
      '$question: ${_from(line)}${written == null ? '' : ' ($written)'}.';

  /// A spread as the book writes it: "KC −2.5".
  static String written(String side, GameLine line) => '$side −${line.number}';

  /// Both of a game's lines, each with where it comes from or that the game
  /// has none, as the saved world's details and a card's ⓘ list them.
  static String both({
    required String totalQuestion,
    required GameLine? total,
    required String marginQuestion,
    required GameLine? margin,
    String? marginSide,
  }) => [
    total == null ? noTotal : askedAt(totalQuestion, total),
    margin == null
        ? noSpread
        : askedAt(
            marginQuestion,
            margin,
            written: marginSide == null ? null : written(marginSide, margin),
          ),
  ].join(' ');

  /// A threshold curve's ⓘ row on the line it starts at: "The curve starts
  /// at the DraftKings main line, 23 hours 57 minutes before kickoff."
  static const lineTitle = 'Where the line comes from';
  static String curveStartsAt(GameLine line) =>
      'The curve starts at '
      '${line.source == GameLineSource.book ? 'the ' : ''}${_from(line)}.';

  /// The questions withdrawn for want of a line.
  static const noTotal =
      'No total line: this forecast saved none and no book’s pregame line '
      'has been read, so the total is not asked.';
  static const noSpread =
      'No spread line: forecasts save none and no book’s pregame line has '
      'been read, so the margin is not asked.';

  /// What to watch, beside a game's spread: "Winning the game and winning
  /// by three are different questions." Without a spread, the win alone.
  static String watchTitle(int? by) => by == null
      ? 'Winning the game is the first question, not the only one.'
      : 'Winning the game and winning by ${countInWords(by)} are different '
            'questions.';

  /// "Kansas City finishes three or more points ahead in about 44."
  static String watchMargin(String team, int by, String per100) =>
      '$team finishes ${countInWords(by)} or more points ahead in about '
      '$per100.';
}
