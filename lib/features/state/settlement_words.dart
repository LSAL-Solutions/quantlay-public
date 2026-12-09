/// A game's settlement (What happened 5a). OPEN 5.
abstract final class SettlementWords {
  static const toCome = 'To come';
  static const inPlay = 'In play';
  static const linking = 'Linking';
  static const linkingLine = 'Waiting for the forecast to be linked.';

  /// A final waiting on its forecast, after its result: "JAX 24 · CLE 13 —
  /// waiting for the forecast to be linked".
  static String linkingCard(String result) =>
      '$result — waiting for the forecast to be linked';
  static const settled = 'Settled';
  static const couldNotLinkKicker = 'Could not be linked';
  static const couldNotLink = 'Could not link';
  static const couldNotLinkLine = 'No saved forecast matched this game';

  /// Counts on the week's line: "13 settled", "2 linking".
  static String settledCount(int n) => '$n settled';
  static String linkingCount(int n) => '$n linking';
  static String couldNotLinkCount(int n) => '$n could not link';

  /// The week's line on What happened, after "Week 3": "1 of 16 final",
  /// "6 final · 4 in play", "15 final · 2 linking", or All final.
  static String finalsOf(int n, int of) => '$n of $of final';
  static String finals(int n) => '$n final';
  static String inPlayCount(int n) => '$n in play';
  static String linkingKicker(int n) => '$n linking';

  /// A saved question against its final, as What happened's RESULT column
  /// reads it; the Games list reads its questions the same once the game
  /// is over.
  static const result = 'Result';
  static const happened = 'Happened';
  static const didNot = 'Did not';
  static const unresolved = 'Unresolved';

  /// What resolved's other heads, the table's columns or, on a narrow
  /// card, one line of them: "QUESTION · PREGAME · RESULT".
  static const question = 'Question';
  static const pregame = 'Pregame';

  /// On a narrow card, a question's saved number beneath its label, the
  /// same words inside a line: "Pregame 45.2%".
  static String pregameLine(String chance) => 'Pregame $chance';

  /// Where a final landed among the saved games, as the players'
  /// settlement heads it.
  static const percentile = 'Pctile';
  static const percentileTies = 'Percentile includes ties.';

  /// The players' settlement heads: the table's columns, or on a narrow
  /// card the first two in one line, "PLAYER · LINE · PREGAME RANGE ·
  /// ACTUAL MARKED", over each player's ACTUAL, PREGAME and PCTILE.
  static const playerLine = 'Player · Line';
  static const pregameRange = 'Pregame range · Actual marked';
  static const actual = 'Actual';

  /// What happened's two game cards, by the labels they wear at every
  /// width: where the final landed, and the questions it resolved. The
  /// phone's opening card takes the reader to the second by its name.
  static const landedCard = 'Game · Where it landed';
  static const resolvedName = 'What resolved';
  static const resolvedCard = '$resolvedName · Game level';

  /// A linked final's headline: "Pittsburgh won by 7", or level.
  static String wonBy(String winner, int margin) => margin == 0
      ? 'The game finished level'
      : '$winner won by ${margin.abs()}';

  /// The actual value's line beneath it: "Actual combined points", or
  /// "Actual margin · PIT − ATL".
  static String actualOf({
    required bool total,
    required String home,
    required String away,
  }) => total ? 'Actual combined points' : 'Actual margin · $home − $away';

  /// Where a final landed, named for its measure: the landing's kicker,
  /// "PERCENTILE FOR PIT", and the same words inside a line, "percentile for
  /// PIT". The measure is the home side for a margin, TOTAL for the total.
  static String percentileFor(String? of) =>
      of == null ? 'Percentile' : 'Percentile for $of';
  static String percentileForLine(String of) => 'percentile for $of';

  /// "77.9% of saved games finished at or below this result."
  static String landedAt(String share) =>
      '$share of saved games finished at or below this result.';

  /// A sealed summary's landing, bounded by its unresolved mass.
  static String landedWithin(String shares) =>
      '$shares of original-world mass finished at or below this result; '
      'unresolved mass remains in the bounds.';
  static const undecided = 'The final score does not decide this question.';

  /// The chart lights no path for a result none of its drawn paths ends
  /// near.
  static const noPathNear = 'No drawn path ends near this result.';

  /// The Games list's footer once its game is over: "50 questions ·
  /// resolved against the final".
  static const resolved = 'resolved against the final';

  /// A saved bundle's own game questions, as What resolved lists them when
  /// a receipt carries none, in the Games list's words: "ARI wins", "Total
  /// over 46.5".
  static String wins(String team) => '$team wins';
  static String totalOver(String line) => 'Total over $line';

  /// Where such a question's number comes from: "2,431 of 8,192 games in
  /// the saved population".
  static String savedBasis(String count, String of) =>
      '$count of $of games in the saved population';

  /// What resolved's note beneath questions read from the saved bundle.
  static const fromSavedPopulation =
      'Read from the saved population the forecast’s digest names: each '
      'share is the one it held before kickoff, not a number computed now.';

  /// A bounded forecast's margin questions, in the landing card's measure:
  /// "GB − ATL over −14".
  static String marginOver(String home, String away, String line) =>
      '$home − $away over ${line.replaceFirst('-', '−')}';

  /// Where a bounded question's range comes from: "the saved range
  /// 22.5–93.9% of the original population, 71.4% of it unresolved".
  static String savedBounds(String range, String unresolved) =>
      'the saved range $range of the original population, $unresolved of it '
      'unresolved';

  /// What resolved's note beneath a bounded forecast's questions.
  static const fromSavedBounds =
      'Read from the saved forecast the receipt names: each range is the one '
      'it saved before kickoff, its unresolved share on neither side, never '
      'a number computed now.';

  /// Where a final landed in a bounded forecast: a range of percentiles,
  /// never a point, and why.
  static const landedBetween = 'This result sat between the';
  static String boundedRank(String unresolved) =>
      '$unresolved of the saved games never reached a final the forecast '
      'can name. They could sit on either side of this result, so its rank '
      'is a range, not a point.';
  static String thresholdsOnly(String lines) =>
      'This forecast saved its shares at set lines ($lines), not at every '
      'result.';

  /// The phone's settled card for a forecast that saved bounds, beneath its
  /// range of percentiles: "percentile for GB · a range, 71.4% of the saved
  /// games unresolved", the landing's own words.
  static String boundedMeta(String of, String unresolved) =>
      '${percentileForLine(of)} · a range, $unresolved of the saved games '
      'unresolved';

  /// The surprises, for a forecast that saved bounds rather than every
  /// final.
  static const noRarity =
      'This forecast saved ranges, not every final, so no result is ranked '
      'by rarity.';

  /// The week's recap, for settled finals a bounded forecast can only place
  /// as a range: "Two read only as a range."
  static String readAsRange(String count, int n) =>
      '$count ${n == 1 ? 'reads' : 'read'} only as a range.';

  /// A waiting card (the board "Waiting cards · the shape is already
  /// ours"): the saved figure drawn grey, the final's axis drawn and empty,
  /// and one line saying what the world has not delivered yet.
  static const finalLandsHere = 'The final lands on this line';
  static String savedCount(String n) => '$n saved';
  static const whistleGone =
      'The whistle has gone; the result has not arrived yet.';

  /// A card with no saved forecast to draw yet, said once.
  static const questionsOnLink =
      'Saved questions appear here once this game’s final is linked to its '
      'pregame publication.';
  static const playersOnLink =
      'Player lines appear here once this game’s final is linked to its '
      'pregame publication.';
  static const forecastUnread =
      'The saved forecast for this game could not be read.';

  /// The saved player lines could not be read, and the way to ask again.
  static const playerLinesUnread =
      'The player lines saved with this forecast could not be read.';
  static const readAgain = 'Read them again';

  /// Player settlements once a forecast is linked, each state saying which
  /// thing is missing: the forecast saved no player lines before kickoff; or
  /// it did and the final's box score is not sourced yet; or the saved lines
  /// are still being read.
  static const noPlayerForecast =
      'No player forecast was saved before kickoff for this game.';
  static const noBoxScore =
      'No box score is sourced for this final yet, so no player line has '
      'settled.';
  static const readingPlayerLines =
      'Reading the player lines saved with this forecast.';

  /// Where the player rows come from, beneath them.
  static const playerLinesSource =
      'Each line is a reference line saved with the forecast, not a verified '
      'sportsbook quote. Its pregame chance and percentile are read from the '
      'same saved population; its actual is ESPN’s box score, joined to the '
      'player by roster id, never by name.';

  /// A player line's measure, as the line says it: "Over 57 receiving
  /// yards".
  static String playerUnit(String metric) => switch (metric) {
    'passingYards' => 'passing yards',
    'rushingYards' => 'rushing yards',
    'receivingYards' => 'receiving yards',
    'receptions' => 'receptions',
    'passingTouchdowns' => 'passing touchdowns',
    _ => 'touchdowns',
  };

  /// Where a final's margin sat, when the saved games at or beyond it are
  /// one side's wins alone: "A Kansas City win by 21 or more happened in
  /// 13 of every 100 games we ran: 1,065 of 8,192 saved games."
  static String winTail(
    String team,
    int points,
    int per100,
    String count,
    String of,
  ) =>
      '${'AEIOU'.contains(team[0]) ? 'An' : 'A'} $team win by $points or '
      'more happened in ${per100 < 1 ? 'fewer than 1' : '$per100'} of every '
      '100 games we ran: $count of $of saved games.';

  /// The phone's settled card counts only the claims a receipt itself
  /// published, and says so: "2 of 3 claims published on the receipt came
  /// true".
  static String receiptClaims(int held, int of) =>
      '$held of $of claims published on the receipt came true';

  /// An earlier week whose finals the feed did not return: the page says
  /// so and asks again.
  static String weekFinalsUnread(int week) =>
      'Week $week’s finals could not be read from the feed. The page asks again.';
}
