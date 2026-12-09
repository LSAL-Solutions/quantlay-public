import 'settlement_words.dart';
import 'words_text.dart';

/// The week (Week cutover).
abstract final class WeekWords {
  /// OPEN 4: a week is named for itself; Game of the week is a hero label.
  /// Ahead and next week up are both "Week N".
  static String ahead(int week) => 'Week $week';
  static const inPlay = 'In play';
  static const settled = 'What happened';

  /// The corner tags.
  static const allFinal = 'All final';
  static String live(int n) => '$n live';
  static String weekTag(int week) => 'Week $week';

  /// The week's line: "Sixteen saved forecasts, none played."
  static String aheadLine(int saved) =>
      '${sentenceCase(countInWords(saved))} saved ${_forecasts(saved)}, '
      'none played.';

  /// Once the week has moved on: "Sixteen new forecasts, none played."
  static String nextWeekUpLine(int saved) =>
      '${sentenceCase(countInWords(saved))} new ${_forecasts(saved)}, '
      'none played.';

  /// "Six final, four in play, six to come.", and any the week counted out.
  static String inPlayLine({
    required int finals,
    required int live,
    required int toCome,
    int couldNotLink = 0,
  }) {
    final parts = [
      if (finals > 0) '${countInWords(finals)} final',
      if (live > 0)
        '${countInWords(live)} ${SettlementWords.inPlay.toLowerCase()}',
      if (toCome > 0)
        '${countInWords(toCome)} ${SettlementWords.toCome.toLowerCase()}',
    ];
    return '${sentenceCase(parts.join(', '))}.${_counted(couldNotLink)}';
  }

  /// "All sixteen settled. The recap exists." A week the ceiling counted
  /// games out of says how many; with none settled there is no recap.
  static String settledLine({required int settled, int couldNotLink = 0}) {
    const recap = 'The recap exists.';
    final lost =
        '${countInWords(couldNotLink)} '
        '${SettlementWords.couldNotLink.toLowerCase()}';
    if (couldNotLink == 0) {
      return 'All ${countInWords(settled)} '
          '${SettlementWords.settled.toLowerCase()}. $recap';
    }
    if (settled == 0) return '${sentenceCase(lost)}.';
    return '${sentenceCase(countInWords(settled))} '
        '${SettlementWords.settled.toLowerCase()}, $lost. $recap';
  }

  static String _forecasts(int n) => n == 1 ? 'forecast' : 'forecasts';
  static String _counted(int n) => n == 0
      ? ''
      : ' ${sentenceCase(countInWords(n))} '
            '${SettlementWords.couldNotLink.toLowerCase()}.';

  /// Hero labels, a fact about the game the hero holds.
  static const tonight = 'Tonight';
  static const heroInPlay = 'In play';
  static const gameOfTheWeek = 'Game of the week';
  static const justSettled = 'Just settled';
  static const nextUp = 'Next up';
  static const finalLabel = 'Final';

  /// What happened's week menu, one line per week: how far its finals have
  /// come ("Week 1 · All final", "Week 3 · 1 of 16 final"), or why it does
  /// not open. A week this product published no forecasts for is listed and
  /// says so; it never opens empty.
  static const noForecasts = 'No forecasts published';
  static String finalsLine(int finals, int of) => finals == 0
      ? SettlementWords.toCome
      : finals >= of
      ? 'All final'
      : '$finals of $of final';

  /// An address naming a week that does not open: the page stays where it
  /// is and says why.
  static String notOpened(int week) => 'Week $week · $noForecasts';

  /// A week change keeps the reader's matchup when the new week has it;
  /// otherwise the page lands on the week's headline game (its first game
  /// when it names none) and says so: "No CAR at CLE in week 1 · showing
  /// the week's headline game, DEN at KC".
  static String matchupNotIn(
    String matchup,
    int week,
    String landed, {
    bool headline = true,
  }) =>
      'No $matchup in week $week · showing the week’s '
      '${headline ? 'headline' : 'first'} game, $landed';
}
