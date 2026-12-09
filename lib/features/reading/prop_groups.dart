import '../markets/market_contract.dart';
import 'game_reading.dart';

/// The game's markets as the books file them (owner 2026-09-29: "look up
/// how markets are segmented … there are submarkets in the markets"). The
/// categories are the sportsbooks' and The Odds API's: game lines, the
/// touchdown scorers (anytime, first, last, 2+, 3+: scoring touchdowns,
/// never a passer's touchdown passes, which are passing), the players'
/// passing, rushing and receiving, their longest plays, their combos,
/// defense and kicking, then the half, the quarter, team totals and the
/// game's props. A market
/// is in exactly one category, and a period's markets live with the
/// period; within a category each market kind is a sub-market
/// ([subMarketOf]).
///
/// Their order on the page is the reader's (owner 2026-10-14: "order props
/// from game → anytime td → passing → rushing → receiving → then quarters,
/// halves, longest pass, longest …"): the game's lines, the touchdown
/// scorers, the three skill groups, then the periods and the longest plays,
/// then the rest.
enum PropGroup {
  gameLines('Game lines'),
  tdScorers('TD scorers'),
  passing('Passing'),
  rushing('Rushing'),
  receiving('Receiving'),
  quarter('Quarter'),
  half('Half'),
  longest('Longest plays'),
  combos('Combos'),
  defense('Defense'),
  kicking('Kicking'),
  teamTotals('Team totals'),
  gameProps('Game props');

  const PropGroup(this.label);
  final String label;

  /// A player's stat's category: every longest play with the longest plays
  /// (the longest rush is no longer a rushing line), a touchdown scored with
  /// the scorers.
  static PropGroup ofStat(String s) {
    if (s.startsWith('LONGEST_')) return longest;
    if (s == 'PASS_RUSH_YARDS' ||
        s == 'RUSH_RECEIVING_YARDS' ||
        s == 'PASS_RUSH_RECEIVING_YARDS') {
      return combos;
    }
    if (s == 'ANYTIME_TD' ||
        s == 'FIRST_TD' ||
        s == 'LAST_TD' ||
        s == 'TOUCHDOWNS' ||
        s == 'RUSH_TOUCHDOWNS' ||
        s == 'RECEIVING_TOUCHDOWNS') {
      return tdScorers;
    }
    if (s.startsWith('PASS') ||
        s == 'COMPLETIONS' ||
        s == 'INTERCEPTIONS') {
      return passing;
    }
    if (s.startsWith('RUSH')) return rushing;
    if (s.startsWith('RECEIV') || s == 'RECEPTIONS') return receiving;
    if (s == 'SACKS' || s.contains('TACKLE') || s.startsWith('DEF')) {
      return defense;
    }
    if (s == 'FIELD_GOALS' || s == 'EXTRA_POINTS' || s == 'KICKING_POINTS') {
      return kicking;
    }
    return gameProps;
  }

  static PropGroup of(ReadingProp p) =>
      p.target == 'defensive_interceptions' ? defense : ofStat(p.stat);

  /// A book market's category: its period first, then its kind.
  static PropGroup ofMarket(MarketDefinition d) {
    if (halfOf(d.period)) return half;
    if (quarterOf(d.period)) return quarter;
    return switch (d.family) {
      MarketFamily.winner when d.species == 'MONEYLINE' => gameLines,
      MarketFamily.winner => gameProps,
      MarketFamily.spread when d.comparator == MarketComparator.equals =>
        gameProps,
      MarketFamily.spread => gameLines,
      MarketFamily.total when d.species == 'TOTAL' => gameLines,
      MarketFamily.total => gameProps,
      MarketFamily.teamTotal => teamTotals,
      MarketFamily.touchdown => tdScorers,
      MarketFamily.player => ofStat(d.species),
    };
  }

  static bool halfOf(MarketPeriod p) =>
      p == MarketPeriod.firstHalf || p == MarketPeriod.secondHalf;
  static bool quarterOf(MarketPeriod p) =>
      p == MarketPeriod.q1 ||
      p == MarketPeriod.q2 ||
      p == MarketPeriod.q3 ||
      p == MarketPeriod.q4 ||
      p == MarketPeriod.throughQ3;
}

/// The sub-markets of the players' categories, in the books' order, with
/// their names on the page.
const statSubMarkets = {
  'PASS_YARDS': 'Pass yards',
  'PASS_TOUCHDOWNS': 'Pass TDs',
  'COMPLETIONS': 'Completions',
  'PASS_ATTEMPTS': 'Pass attempts',
  'INTERCEPTIONS': 'Interceptions thrown',
  'LONGEST_COMPLETION': 'Longest completion',
  'RUSH_YARDS': 'Rush yards',
  'RUSH_ATTEMPTS': 'Rush attempts',
  'LONGEST_RUSH': 'Longest rush',
  'RECEIVING_YARDS': 'Receiving yards',
  'RECEPTIONS': 'Receptions',
  'LONGEST_RECEPTION': 'Longest reception',
  'PASS_RUSH_YARDS': 'Pass + rush yards',
  'RUSH_RECEIVING_YARDS': 'Rush + receiving yards',
  'PASS_RUSH_RECEIVING_YARDS': 'Pass + rush + receiving yards',
  'ANYTIME_TD': 'Anytime TD',
  'SACKS': 'Sacks',
  'SOLO_TACKLES': 'Solo tackles',
  'TACKLES_ASSISTS': 'Tackles + assists',
  'FIELD_GOALS': 'Field goals',
  'KICKING_POINTS': 'Kicking points',
  'EXTRA_POINTS': 'Extra points',
};

String propSubMarketLabel(ReadingProp prop) => prop.target == 'defensive_interceptions'
    ? 'Defensive interceptions' : statSubMarkets[prop.stat] ?? measureLabel(prop.stat);

/// The game props' sub-markets, in the books' order.
const gamePropSubMarkets = {
  'EXACT_SCORE': 'Correct score',
  'HALF_FULL': 'Half time / full time',
  'FIRST_SCORE': 'First to score',
  'LAST_SCORE': 'Last to score',
  'MARGIN': 'Winning margin',
  'TOUCHDOWNS': 'Total touchdowns',
  'TOTAL_ODD': 'Odd or even total',
  'BOTH_SCORE': 'Both teams score',
  'OVERTIME': 'Overtime',
};

/// A period in the page's words.
String periodWords(MarketPeriod p) => switch (p) {
  MarketPeriod.fullGame => 'Full game',
  MarketPeriod.regulation => 'Regulation',
  MarketPeriod.firstHalf => '1st half',
  MarketPeriod.secondHalf => '2nd half',
  MarketPeriod.q1 => '1st quarter',
  MarketPeriod.q2 => '2nd quarter',
  MarketPeriod.q3 => '3rd quarter',
  MarketPeriod.q4 => '4th quarter',
  MarketPeriod.throughQ3 => 'Through 3 quarters',
  MarketPeriod.overtime => 'Overtime',
};
