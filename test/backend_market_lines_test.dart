import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/backend/backend_market_lines.dart';
import 'package:quantlay/backend/backend_readings.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/reading/game_markets.dart';
import 'package:quantlay/features/reading/prop_groups.dart';

import 'support/backend_datastore.dart';

/// The game's and the teams' book lines in every horizon, read out by the forecast (`api.line_readouts`), filed as
/// the books' offers were before the backend: Game lines, Game props, Halves, Quarters. Whichever engine made the
/// forecast, the readouts have this one shape.
void main() {
  const game = '2026_05_BAL_ATL';
  const forecastId = '01a12f2a-916c-7067-a2fb-65c17a2cf43e';

  Map<String, dynamic> chance(double p) =>
      {'point': p, 'lower': p, 'upper': p, 'status': 'available', 'method': 'engine_value_counts_v1'};

  // backend sources/odds.py: a game market lives on the home team's margin or on the game
  var n = 0;
  Map<String, dynamic> readout(String kind, String? team, String target, String horizon, String comparator,
          String settlement, double line, double yes, double no, {bool main = true}) =>
      {
        'forecast_id': forecastId, 'game_id': game, 'kind': 'pregame', 'current': true, 'state_revision': 0,
        'market_id': 'm-${n++}', 'subject_kind': kind, 'player_id': null, 'team_id': team, 'target': target,
        'horizon': horizon, 'comparator': comparator, 'settlement': settlement, 'line': line, 'main': main,
        'books': 3, 'books_of': 3, 'yes': chance(yes), 'no': chance(no), 'push': chance(1 - yes - no),
        'lean_side': null, 'lean_per100': null,
      };

  final readouts = [
    readout('team', 'ATL', 'team_margin', 'q1', 'wins', 'tie_push', 0, .43, .41),
    readout('team', 'ATL', 'team_margin', 'q1', 'over', 'push_at_line', -.5, .58, .42),
    readout('team', 'ATL', 'team_margin', 'q1', 'equals', 'boolean_question', 0, .16, .84),
    readout('game', null, 'total_points', 'q1', 'over', 'push_at_line', 9.5, .47, .53),
    readout('team', 'ATL', 'team_margin', 'first_half', 'over', 'push_at_line', 1.5, .45, .55),
    readout('team', 'BAL', 'team_points', 'first_half', 'over', 'push_at_line', 10.5, .52, .48),
    readout('game', null, 'total_odd', 'first_half', 'over', 'boolean_question', .5, .49, .51),
    readout('team', 'ATL', 'team_margin', 'full_game', 'over', 'push_at_line', 2.5, .51, .47),
    readout('team', 'ATL', 'team_margin', 'full_game', 'over', 'push_at_line', 3.5, .44, .53, main: false),
    readout('game', null, 'total_points', 'full_game', 'over', 'push_at_line', 44.5, .55, .45),
  ];

  test("each backend market reads back as the books' offer it was: both sides, each its own question", () {
    final lines = BackendMarketLines(gameId: game, home: 'ATL', away: 'BAL').read(readouts.take(4));
    String shape(MarketDefinition d) =>
        '${d.period.name} ${d.species} ${d.entity} ${d.comparator.name} ${d.line} ${d.subject} ${d.family.name}';
    expect([for (final l in lines) (shape(l.definition), l.chance)], [
      ('q1 MONEYLINE H wins null ATL winner', .43),
      ('q1 MONEYLINE A wins null BAL winner', .41),
      ('q1 SPREAD H over -0.5 ATL spread', .58),
      ('q1 SPREAD A over 0.5 BAL spread', .42),
      ('q1 SPREAD H equals 0.0 Tie spread', .16),
      ('q1 TOTAL G over 9.5 Game total', .47),
    ]);
    // a player's line, another game's, or a chance still bounded is not filed here
    final bounded = {...readouts.first, 'yes': {'point': null, 'lower': .4, 'upper': .5, 'status': 'bounded'}};
    expect(BackendMarketLines(gameId: game, home: 'ATL', away: 'BAL').read([
      {...readouts.first, 'subject_kind': 'player', 'player_id': '00-0039917', 'team_id': null},
      {...readouts.first, 'game_id': '2026_05_BUF_LA'},
      bounded,
    ]).map((l) => l.definition.entity), ['A']);
  });

  test('the quarters, the halves and the game lines come back filed as before', () async {
    final backend = BackendStandIn.fixture(game);
    backend.put('line_readouts', [...backend.rows('line_readouts'), ...readouts]);
    final readings = BackendGameReadings(datastore: backend.datastore);
    final full = await readings.loadProps(await readings.load(game));
    expect(full.marketLines, hasLength(15));
    final filed = GameMarkets.fromLines(full);

    final q1 = filed.sections[PropGroup.quarter]!.singleWhere((s) => s.label == '1st quarter');
    final moneyline = q1.markets.singleWhere((m) => m.kind == MarketKind.sides && m.title == 'Moneyline');
    expect([for (final s in moneyline.sides) (s.code, s.per100)], [('BAL', 41), ('ATL', 43)]);
    final tie = q1.markets.singleWhere((m) => m.kind == MarketKind.outcomes);
    expect(tie.sides.single.per100, 16);
    final atl = q1.markets.singleWhere((m) => m.title == 'Atlanta spread' || m.title == 'ATL spread');
    expect([for (final l in atl.lines) (l.line, l.per100)], [(-.5, 58)]);
    expect(q1.markets.singleWhere((m) => m.title == 'Total points').lines.single.per100, 47);

    final half = filed.sections[PropGroup.half]!.singleWhere((s) => s.label == '1st half');
    expect(half.markets.map((m) => m.kind), containsAll([MarketKind.ladder, MarketKind.sides]));
    expect(half.markets.singleWhere((m) => m.kind == MarketKind.sides).sides.map((s) => s.per100), [49, 51]);

    // the full game's spread ladder keeps the line the books call main
    final spread = filed.gameLines.singleWhere((m) => m.definition.species == 'SPREAD' && m.definition.entity == 'H');
    expect([for (final l in spread.lines) (l.line, l.per100)], [(2.5, 51), (3.5, 44)]);
    expect(spread.lines[spread.main].line, 2.5);
    expect(filed.gameLines.singleWhere((m) => m.definition.species == 'TOTAL').lines.single.per100, 55);
  });

  test('a summary read carries no lines until the props load, and a reading without lines files none', () async {
    final backend = BackendStandIn.fixture(game);
    final readings = BackendGameReadings(datastore: backend.datastore);
    final summary = await readings.load(game);
    expect(summary.marketLines, isEmpty);
    final full = await readings.loadProps(summary);
    expect(full.marketLines, isEmpty);
    expect(GameMarkets.fromLines(full).sections[PropGroup.quarter], isNull);
  });
}
