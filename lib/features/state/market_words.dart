import 'settlement_words.dart';

/// A game's questions as its lists and cards read them: the table beside the
/// fan, the phone's list of questions under the game, the desktop's
/// Questions card and Market & model. One set of words at every width; a
/// phone may show fewer columns, never other names for them.
abstract final class MarketWords {
  /// The block the questions stand in under the game, its loading place
  /// included, and the page index's name for it.
  static const title = 'Questions';

  /// The column heads, each named once over the rows.
  static const question = 'Question';

  /// A row's share of all the saved games: "ALL 8,192".
  static String all(String population) => 'All $population';
  static const bookChance = 'Book chance';
  static const gap = 'Gap';
  static const ifItHolds = 'If it holds';

  /// The list's foot: "50 questions · Quantlay counts", with "· no verified
  /// prices" when no row has a price; once the game is over, "50 questions ·
  /// resolved against the final".
  static String footer(int count, {required bool settled, required bool priced}) =>
      settled
      ? '$count questions · ${SettlementWords.resolved}'
      : '$count questions · Quantlay counts${priced ? '' : ' · no verified prices'}';

  /// The way to every question: "All 50 questions".
  static String allQuestions(int count) => 'All $count questions';

  /// The same way beneath the table, "View all"; named in full where it
  /// stands alone, for a screen reader and as a phone card's one action.
  static const viewAll = 'View all';
  static const viewAllQuestions = 'View all questions';
  static const allQuestionsTip = 'All questions';

  /// A list with no row to show.
  static const noneInGroup = 'No saved contracts in this group.';

  /// The question's verbs, at every width: see the games it keeps (all of
  /// them before any question), and edit its filters, counted once applied.
  static const viewMatches = 'View matches';
  static const viewAllGames = 'View all games';
  static String filters(int applied) =>
      'Market filters${applied == 0 ? '' : ' $applied'}';

  /// Market & model, at every width: the retained games on their way, the
  /// way to ask for them again, and a question with no line to move.
  static const matchingGames = 'Matching saved games';
  static const retryPopulation = 'Retry population';
  static const noLineToMove = 'This question has no line to move.';

  /// A row whose threshold moves in place, as a screen reader hears it.
  static const moveHint =
      'Drag sideways or use the arrow keys to move the threshold. Tap for its '
      'other lines.';
}
