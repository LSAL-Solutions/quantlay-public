import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/backend/backend_readings.dart';
import 'package:quantlay/features/reading/game_reading.dart';

import 'support/backend_datastore.dart';

/// The analytical sections as the producer writes them (`api.insight_*`), read into the components' models: week 5's
/// real forecast for BAL at ATL, with stand-in section rows.
void main() {
  const game = '2026_05_BAL_ATL';

  BackendStandIn withInsights() {
    final backend = BackendStandIn.fixture(game);
    final forecast = backend.rows('forecasts').single['forecast_id'];
    final prop = backend.rows('distributions').firstWhere((d) => d['subject_kind'] == 'player');
    final player = prop['player_id'], target = prop['target'];
    Map<String, dynamic> row(Map<String, dynamic> r) => {'forecast_id': forecast, 'game_id': game, 'kind': 'pregame',
        'current': true, ...r};
    Map<String, dynamic> ring(String offence, String kind, double o, double d) => row({
      'offence_team_id': offence, 'ring': kind, 'label': kind, 'offence_unit': null, 'defence_unit': null,
      'offence_pts': o, 'defence_pts': d, 'carried_pts': 0.0, 'pts': o + d, 'untracked': 0.0});
    const rings = ['line', 'run', 'pocket', 'coverage'];
    backend
      ..put('insight_edges', [
        row({'edge_key': 'run_game', 'ordinal': 1, 'name': 'Run game', 'side': 'BAL', 'strength': .7,
             'text': 'Baltimore runs for 5.1 a carry.', 'matters': 'A lot', 'rho': .4}),
        row({'edge_key': 'pass_rush', 'ordinal': 0, 'name': 'Pass rush', 'side': 'even', 'strength': .1,
             'text': 'Neither front wins often.', 'matters': 'Some', 'rho': null}),
      ])
      ..put('insight_tipping_points', [
        row({'tipping_key': 'first_score', 'ordinal': 0, 'label': 'Baltimore scores first', 'share': 52,
             'home_win': 38, 'away_win': 60}),
      ])
      ..put('insight_scripts', [
        row({'script_key': 'shootout', 'ordinal': 0, 'name': 'A shootout', 'share': 31, 'home_win': 49,
             'away_win': 50, 'home_final': 31.0, 'away_final': 30.0}),
      ])
      ..put('insight_team_volumes', [
        row({'team_id': 'ATL', 'plays': 63.0, 'pass_per100': 58, 'carries': 26.0, 'targets': 34.0,
             'qb_starter': 'M. Penix Jr.', 'qb_td_rate': 4.6, 'head_coach': 'R. Morris',
             'offensive_coordinator': 'Z. Robinson', 'defensive_coordinator': null,
             'opponent_defense_games': 4, 'opponent_rush_allowed': 92.5, 'opponent_rush_rank': 6,
             'opponent_pass_allowed': 231.0, 'opponent_pass_rank': 19}),
      ])
      ..put('insight_team_rates', [row({'team_id': 'ATL', 'rate_key': 'sacks', 'tonight': 6.1, 'league': 6.8})])
      ..put('insight_watch_items', [
        row({'team_id': 'BAL', 'item_key': 'yac', 'ordinal': 0, 'name': 'Yards after catch', 'unit': 'yds',
             'threshold': 5.5, 'value': 6.2, 'past': true}),
      ])
      ..put('insight_matchups', [row({'as_of': '2026-10-11T17:00:00Z', 'through_season': 2026,
          'through_weeks': [1, 2, 3, 4], 'provisional': false, 'note': null, 'summary': ['An even game.']})])
      ..put('insight_matchup_directions', [
        row({'offence_team_id': 'BAL', 'defence_team_id': 'ATL', 'total_pts': 4.0, 'lines': []}),
        row({'offence_team_id': 'ATL', 'defence_team_id': 'BAL', 'total_pts': -2.0, 'lines': ['Atlanta stalls.']}),
      ])
      ..put('insight_matchup_rings', [
        for (final k in rings) ring('BAL', k, .5, .5),
        for (final k in rings) ring('ATL', k, -.25, -.25),
      ])
      ..put('insight_matchup_measures', [
        row({'offence_team_id': 'ATL', 'ring': 'run', 'measure_key': 'ypc', 'ordinal': 0, 'label': 'Yards a carry',
             'unit': 'yds', 'offence': 4.1, 'defence': 4.6, 'matchup': 4.3, 'league': 4.4,
             'offence_wants_higher': true}),
      ])
      ..put('insight_player_reasons', [
        row({'player_id': player, 'target': target, 'ordinal': 0, 'layer': 'matchup', 'direction': 'over',
             'text': 'A soft red-zone defence.', 'swing_from': 41, 'swing_to': 48}),
      ])
      ..put('insight_player_tags', [row({'player_id': player, 'target': target, 'tag': 'Hot hand'})])
      ..put('insight_together', [
        row({'player_id': player, 'target': target, 'with_subject_key': 'BAL', 'with_target': 'team_points',
             'with_label': 'Baltimore over 24.5', 'both_per100': 33, 'unrelated_per100': 27}),
      ])
      ..put('insight_scenes', [
        row({'player_id': player, 'target': target, 'scene': 'Baltimore leads at the half', 'share': 54, 'over': 51}),
      ])
      ..put('insight_script_props', [
        row({'script_key': 'shootout', 'player_id': player, 'target': target, 'over': 58}),
      ]);
    return backend;
  }

  test("the game page's reading carries its sections; a peek reads none", () async {
    final backend = withInsights();
    final readings = BackendGameReadings(datastore: backend.datastore);
    final reading = await readings.load(game);
    expect(reading.game.edges.map((e) => (e.key, e.side)), [('pass_rush', 'even'), ('run_game', 'BAL')]);
    expect(reading.game.tipping.single.win, {'ATL': 38, 'BAL': 60});
    expect(reading.game.scripts.single.finalScore, {'ATL': 31.0, 'BAL': 30.0});
    final atl = reading.teams['ATL']!;
    expect((atl.plays, atl.passPer100, atl.quarterback?.starter), (63.0, 58, 'M. Penix Jr.'));
    expect(atl.staff?.headCoach, 'R. Morris');
    expect(atl.opponentDefense?.passRank, 19);
    expect(atl.rates['sacks'], (tonight: 6.1, league: 6.8));
    expect(reading.teams['BAL']!.watch.single.past, isTrue);
    final rings = reading.matchupRings!;
    expect(rings.directions.map((d) => d.offence), ['ATL', 'BAL']);  // home offence first
    expect(rings.forOffence('ATL')!.rings[1].measures.single.key, 'ypc');
    expect(rings.throughWeeks, [1, 2, 3, 4]);
    final peeked = await BackendGameReadings(datastore: backend.datastore).peek(game);
    expect(peeked.game.edges, isEmpty);
  });

  test("each prop carries its reasons, tag, legs that move with it, scenes and scripts", () async {
    final backend = withInsights();
    final readings = BackendGameReadings(datastore: backend.datastore);
    final full = await readings.loadProps(await readings.load(game));
    final d = backend.rows('distributions').firstWhere((d) => d['subject_kind'] == 'player');
    final prop = full.prop('${d['target']}:${d['player_id']}')!;
    expect(prop.reasons.single.swing, [41, 48]);
    expect(prop.reasons.single.direction, ReasonDirection.over);
    expect(prop.tag, 'Hot hand');
    expect((prop.together.single.withId, prop.together.single.both), ('team_points:BAL', 33));
    expect(prop.flip.single.over, 51);
    expect(prop.byScript, {'shootout': 58});
    expect(full.game.edges, hasLength(2));
  });

  test('a matchup that breaks its contract is left out, and the rest of the reading stands', () async {
    final backend = withInsights();
    backend.put('insight_matchup_rings', backend.rows('insight_matchup_rings').take(7).toList());
    final reading = await BackendGameReadings(datastore: backend.datastore).load(game);
    expect(reading.matchupRings, isNull);
    expect(reading.game.edges, hasLength(2));
  });
}
