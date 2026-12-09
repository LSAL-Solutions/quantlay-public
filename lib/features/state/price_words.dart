import 'words_text.dart';

/// Prices on the threshold curve (The threshold curve). OPEN 1, 2, 3.
abstract final class PriceWords {
  static const noneYetKicker = 'No prices yet';
  static const noneYet = 'No prices for this question yet.';
  static const comingKicker = 'Prices coming';
  static const coming = 'Prices for this question are on their way.';
  static const interpolatedKicker = 'Nearest quoted line';

  /// "No price at −7. The nearest quoted lines are −10.5 and −3.5, shown
  /// hollow."
  static String interpolated(String line, List<String> nearest) =>
      'No price at $line.${switch (nearest) {
        [] => '',
        [final one] => ' The nearest quoted line is $one, shown hollow.',
        [final below, final above, ...] =>
          ' The nearest quoted lines are $below and $above, shown hollow.',
      }}';
  static const pricedKicker = 'Quoted';
  static String pricedAt(String time) => 'Quoted · $time';

  /// "Three quoted lines on this curve. Price as of 08:42."
  static String priced(int lines, String? time) =>
      '${sentenceCase(countInWords(lines))} quoted '
      '${lines == 1 ? 'line' : 'lines'} on this curve.'
      '${time == null ? '' : ' Price as of $time.'}';
  static const notPricedKicker = 'Not priced';
  static const notPriced =
      'No book prices this question. The count stands alone.';
}
