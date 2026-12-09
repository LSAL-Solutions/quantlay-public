import '../features/reading/game_reading.dart';
import 'backend_reading.dart' show speciesOf;

/// Tonight's board (`api.forecast_board`, backend 0021), made into the reading's [ReadingCoverage]: the books quoting
/// the game, every book line on its board, the lines the forecast answers, and the families they fall in, most lines
/// first. The landing's "Every line on the board, answered" shows it from the counts alone.
///
/// Before the backend, the old reading counted the same board (quantmodel src/__v1/hypervolume/reading.py coverage)
/// and named each family by the books' market species (FAMILY_WORDS, kept verbatim in [_words]); every half and
/// quarter line was one family, "Halves & quarters".
class BackendBoard {
  const BackendBoard._();

  /// The board of one forecast's row; none when no book quotes the game.
  static ReadingCoverage? coverage(Map<String, dynamic>? row) {
    if (row == null) return null;
    final books = row['books'], lines = row['lines'], answered = row['answered'];
    if (books is! int || lines is! int || answered is! List || books <= 0 || lines <= 0) return null;
    final families = <String, int>{};
    for (final a in answered) {
      if (a is! Map || a['target'] is! String || a['lines'] is! int) {
        throw const FormatException('A board family is malformed.');
      }
      final label = a['horizon'] == 'full_game' ? _label(a['target'] as String) : 'Halves & quarters';
      families[label] = (families[label] ?? 0) + (a['lines'] as int);
    }
    final total = families.values.fold(0, (sum, n) => sum + n);
    if (total > lines) throw const FormatException('The board answers more lines than it has.');
    final ordered = families.entries.toList()
      ..sort((a, b) => b.value != a.value ? b.value.compareTo(a.value) : a.key.compareTo(b.key));
    return ReadingCoverage(
      books: books,
      lines: lines,
      answered: total,
      families: [for (final f in ordered) (label: f.key, lines: f.value)],
    );
  }

  /// A full-game line's family: its species' words; a species without words reads as itself ("Kickoff return yards").
  static String _label(String target) {
    final species = _gameSpecies[target] ?? speciesOf(target);
    final words = species.replaceAll('_', ' ').toLowerCase();
    return _words[species] ?? '${words[0].toUpperCase()}${words.substring(1)}';
  }

  /// The books' species of the game's and the teams' targets (a moneyline is a margin market: a spread's family).
  static const _gameSpecies = {
    'team_margin': 'SPREAD', 'home_margin': 'SPREAD', 'total_points': 'TOTAL', 'team_points': 'TEAM_TOTAL',
    'home_points': 'TEAM_TOTAL', 'away_points': 'TEAM_TOTAL', 'overtime': 'OVERTIME', 'total_odd': 'TOTAL_ODD',
    'both_score': 'BOTH_SCORE', 'first_score': 'FIRST_SCORE', 'last_score': 'LAST_SCORE',
  };

  static const _words = {
    'PASS_YARDS': 'Passing yards', 'RUSH_YARDS': 'Rushing yards', 'RECEIVING_YARDS': 'Receiving yards',
    'RECEPTIONS': 'Receptions', 'ANYTIME_TD': 'Anytime TD', 'FIRST_TD': 'First TD', 'LAST_TD': 'Last TD',
    'SPREAD': 'Spreads & totals', 'TOTAL': 'Spreads & totals', 'MONEYLINE': 'Spreads & totals',
    'TEAM_TOTAL': 'Team totals', 'KICKING_POINTS': 'Kicking points', 'FIELD_GOALS': 'Kicking points',
    'EXTRA_POINTS': 'Kicking points', 'SACKS': 'Sacks', 'PASS_ATTEMPTS': 'Pass attempts', 'COMPLETIONS': 'Completions',
    'PASS_TOUCHDOWNS': 'Touchdown passes', 'INTERCEPTIONS': 'Interceptions', 'RUSH_ATTEMPTS': 'Carries',
    'RUSH_RECEIVING_YARDS': 'Combined yards', 'PASS_RUSH_YARDS': 'Combined yards',
    'PASS_RUSH_RECEIVING_YARDS': 'Combined yards', 'LONGEST_RECEPTION': 'Longest plays',
    'LONGEST_RUSH': 'Longest plays', 'LONGEST_COMPLETION': 'Longest plays', 'LONGEST_TOUCHDOWN': 'Longest plays',
    'TOUCHDOWNS': 'Touchdowns', 'TOUCHDOWN_YARDS': 'Touchdowns', 'EXACT_SCORE': 'Exact score',
    'HALF_FULL': 'Half & full time', 'FIRST_SCORE': 'First & last score', 'LAST_SCORE': 'First & last score',
    'TOTAL_ODD': 'Odd or even', 'BOTH_SCORE': 'Both teams score', 'OVERTIME': 'Overtime',
  };
}
