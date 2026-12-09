import 'words_text.dart';

/// Player lines (The players block).
abstract final class PlayerLineWords {
  /// A row with its line still to come.
  static const rowWaiting = 'waiting for a line';

  /// A recorded player with no saved line.
  static const rowNone = 'recorded, no saved line';

  /// The running readout's word: "Player lines  6 / 15".
  static const readoutWord = 'Player lines';
  static const coming = 'Lines are being saved for this game.';
  static String partial(int saved) =>
      '${sentenceCase(countInWords(saved))} ${saved == 1 ? 'line' : 'lines'} saved '
      'so far. The rest are still coming.';
  static const noPrices =
      'Every player has a saved line. No book price to check them against yet.';
  static const nothingSaved = 'No player lines were saved for this game.';
}
