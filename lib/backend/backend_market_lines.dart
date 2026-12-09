import '../features/markets/market_contract.dart';
import '../features/reading/game_reading.dart';

/// A forecast's game and team lines (`api.line_readouts`, every horizon) as the page's market definitions, in the
/// shapes the books' catalog gave them before the backend (quantlay `data/odds` catalogs, which the page filed into
/// Game lines, Game props, Halves and Quarters): each side of a market its own yes/no question.
///
/// The backend holds a game market on the home team's margin or on the game (backend `sources/odds.py`): a moneyline
/// is the home margin above 0, a spread the home margin over a line, the 3-way tie the margin at 0, a total the
/// game's points over a line, a team total that team's points. The readout's yes is the home (or over) side and its
/// no the away side, so a moneyline gives both teams' chances and a spread both teams' lines. Whichever engine made
/// the forecast, the same readouts arrive: nothing here knows the engine.
class BackendMarketLines {
  BackendMarketLines({required this.gameId, required this.home, required this.away});
  final String gameId, home, away;

  static const periods = <String, MarketPeriod>{
    'full_game': MarketPeriod.fullGame,
    'first_half': MarketPeriod.firstHalf,
    'second_half': MarketPeriod.secondHalf,
    'q1': MarketPeriod.q1,
    'q2': MarketPeriod.q2,
    'q3': MarketPeriod.q3,
    'q4': MarketPeriod.q4,
  };

  /// Yes/no questions of the game, read at 0.5 (backend: over 0.5, a boolean question).
  static const _gameQuestions = {'total_odd': 'TOTAL_ODD', 'both_score': 'BOTH_SCORE', 'overtime': 'OVERTIME'};

  /// Every line of [readouts] this page files; a readout of a player, of another game, or without a chance is not.
  List<ReadingMarketLine> read(Iterable<Map<String, dynamic>> readouts) =>
      List.unmodifiable([for (final r in readouts) ..._lines(r)]);

  Iterable<ReadingMarketLine> _lines(Map<String, dynamic> r) sync* {
    final period = periods[r['horizon']];
    final line = (r['line'] as num?)?.toDouble();
    if (period == null || line == null || (r['game_id'] != null && r['game_id'] != gameId)) return;
    final main = r['main'] == true;
    final yes = _point(r['yes']), no = _point(r['no']);
    final team = r['team_id'];

    ReadingMarketLine? at(String species, String entity, MarketComparator comparator, double? value, double? chance,
        {String? subject}) {
      if (chance == null) return null;
      return ReadingMarketLine(
        definition: MarketDefinition(
          gameId: gameId,
          family: familyOfSpecies(species, entity),
          period: period,
          entity: entity,
          subject: subject ?? (entity == 'H' ? home : entity == 'A' ? away : 'Game'),
          species: species,
          comparator: comparator,
          line: value,
        ),
        chance: chance,
        main: main,
      );
    }

    final lines = switch ((r['subject_kind'], '${r['target']}', r['comparator'])) {
      ('team', 'team_margin', 'wins') when team == home => [
        at('MONEYLINE', 'H', MarketComparator.wins, null, yes),
        at('MONEYLINE', 'A', MarketComparator.wins, null, no),
      ],
      // home −x covers when the home margin is over x; away +x covers when it is under x
      ('team', 'team_margin', 'over') when team == home => [
        at('SPREAD', 'H', MarketComparator.over, line, yes),
        at('SPREAD', 'A', MarketComparator.over, line == 0 ? 0.0 : -line, no),
      ],
      ('team', 'team_margin', 'equals') when team == home && line == 0 => [
        at('SPREAD', 'H', MarketComparator.equals, 0, yes, subject: 'Tie'),
      ],
      ('team', 'team_points', 'over') when team == home || team == away => [
        at('TEAM_TOTAL', team == home ? 'H' : 'A', MarketComparator.over, line, yes),
      ],
      ('game', 'total_points', 'over') => [at('TOTAL', 'G', MarketComparator.over, line, yes)],
      ('game', 'touchdowns', 'over') => [at('TOUCHDOWNS', 'G', MarketComparator.over, line, yes)],
      ('game', final String target, 'over') when _gameQuestions.containsKey(target) && line == .5 => [
        at(_gameQuestions[target]!, 'G', MarketComparator.over, line, yes),
      ],
      _ => const <ReadingMarketLine?>[],
    };
    for (final l in lines) {
      if (l != null) yield l;
    }
  }

  /// A readout's chance (`{point, lower, upper, status, method}`): its point, or none while it is only bounded.
  static double? _point(Object? chance) =>
      chance is Map && chance['point'] is num ? (chance['point'] as num).toDouble() : null;
}
