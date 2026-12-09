import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/reading/game_reading.dart';
import '../features/reading/team_evidence.dart';
import 'backend_readings.dart' show readAll;

/// A forecast's analytical sections as the ML team writes them (quantlay backend/db 0007, `api.insight_*`): where the
/// edge is, where the points come from, the tipping points, how it might go, each team's volumes, rates, watch list
/// and evidence, and each prop's reasons, tag, legs that move with it and scenes. A section the producer hasn't written
/// is empty, and its component shows its waiting state.
class BackendInsights {
  const BackendInsights(this.rows);

  /// None written: every section waits.
  static const none = BackendInsights({});

  /// The slot rows by slot name (`insight_edges`, …).
  final Map<String, List<Map<String, dynamic>>> rows;

  static const gameSlots = [
    'insight_edges', 'insight_tipping_points', 'insight_scripts', 'insight_team_volumes', 'insight_team_rates',
    'insight_team_evidence', 'insight_watch_items', 'insight_matchups', 'insight_matchup_directions',
    'insight_matchup_rings', 'insight_matchup_measures', 'insight_featured_props',
  ];
  static const playerSlots = [
    'insight_player_reasons', 'insight_player_tags', 'insight_together', 'insight_scenes', 'insight_script_props',
  ];

  /// Each slot's key within its forecast: the order its rows are paged in.
  static const _keys = {
    'insight_edges': ['edge_key'],
    'insight_tipping_points': ['tipping_key'],
    'insight_scripts': ['script_key'],
    'insight_team_volumes': ['team_id'],
    'insight_team_rates': ['team_id', 'rate_key'],
    'insight_team_evidence': ['team_id', 'section'],
    'insight_watch_items': ['team_id', 'item_key'],
    'insight_matchups': ['forecast_id'],
    'insight_featured_props': ['ordinal'],
    'insight_matchup_directions': ['offence_team_id'],
    'insight_matchup_rings': ['offence_team_id', 'ring'],
    'insight_matchup_measures': ['offence_team_id', 'ring', 'measure_key'],
    'insight_player_reasons': ['player_id', 'target', 'ordinal'],
    'insight_player_tags': ['player_id', 'target'],
    'insight_together': ['player_id', 'target', 'with_subject_key', 'with_target'],
    'insight_scenes': ['player_id', 'target', 'scene'],
    'insight_script_props': ['script_key', 'player_id', 'target'],
  };

  /// [forecastId]'s game sections, and its players' too when [players].
  static Future<BackendInsights> read(SupabaseClient db, String forecastId, {bool players = false}) async {
    final slots = [...gameSlots, if (players) ...playerSlots];
    PostgrestTransformBuilder<List<Map<String, dynamic>>> query(String slot) {
      PostgrestTransformBuilder<List<Map<String, dynamic>>> q = db.from(slot).select().eq('forecast_id', forecastId);
      for (final column in _keys[slot]!) {
        q = q.order(column, ascending: true);
      }
      return q;
    }

    final read = await Future.wait([for (final slot in slots) readAll(() => query(slot))])
        .timeout(const Duration(seconds: 30));
    return BackendInsights({for (var i = 0; i < slots.length; i++) slots[i]: read[i]});
  }

  List<Map<String, dynamic>> _slot(String name) => rows[name] ?? const [];

  static List<Map<String, dynamic>> _ordered(List<Map<String, dynamic>> rows) =>
      [...rows]..sort((a, b) => (a['ordinal'] as num? ?? 0).compareTo(b['ordinal'] as num? ?? 0));

  static int _int(Object? v) => (v as num).toInt();
  static double _double(Object? v) => (v as num).toDouble();
  static double? _optional(Object? v) => (v as num?)?.toDouble();

  /// The props to watch, strongest lean first (the old reading's featured), as the reading's prop ids
  /// (`<target>:<player>`).
  List<String> get featured => [
    for (final r in _ordered(_slot('insight_featured_props'))) '${r['target']}:${r['player_id']}',
  ];

  /// Where the edge is: one row per layer.
  List<ReadingEdge> get edges => [
    for (final r in _ordered(_slot('insight_edges')))
      ReadingEdge(key: '${r['edge_key']}', name: '${r['name']}', side: '${r['side']}',
          strength: _double(r['strength']), text: '${r['text']}', matters: '${r['matters']}',
          rho: _optional(r['rho']) ?? 0),
  ];

  /// The moments that swing the game, with who wins when each happens.
  List<ReadingTipping> tipping(String home, String away) => [
    for (final r in _ordered(_slot('insight_tipping_points')))
      ReadingTipping(key: '${r['tipping_key']}', label: '${r['label']}', share: _int(r['share']), sims: 0,
          win: {home: _int(r['home_win']), away: _int(r['away_win'])}),
  ];

  /// How it might go: the halftime scripts.
  List<ReadingScript> scripts(String home, String away) => [
    for (final r in _ordered(_slot('insight_scripts')))
      ReadingScript(key: '${r['script_key']}', name: '${r['name']}', share: _int(r['share']), sims: 0,
          win: {home: _int(r['home_win']), away: _int(r['away_win'])},
          finalScore: {home: _double(r['home_final']), away: _double(r['away_final'])}),
  ];

  /// [base] with its volumes, quarterback, staff, opponent's defence, rates, watch list and evidence.
  ReadingTeam team(ReadingTeam base) {
    final id = base.team;
    final v = _slot('insight_team_volumes').where((r) => r['team_id'] == id).firstOrNull;
    final evidence = {
      for (final r in _slot('insight_team_evidence'))
        if (r['team_id'] == id) '${r['section']}': r['document'],
    };
    return ReadingTeam(
      team: base.team, name: base.name, vs: base.vs, points: base.points, touchdowns: base.touchdowns,
      plays: _optional(v?['plays']) ?? base.plays,
      passPer100: (v?['pass_per100'] as num?)?.toInt() ?? base.passPer100,
      carries: _optional(v?['carries']) ?? base.carries,
      targets: _optional(v?['targets']) ?? base.targets,
      rates: {
        ...base.rates,
        for (final r in _slot('insight_team_rates'))
          if (r['team_id'] == id) '${r['rate_key']}': (tonight: _double(r['tonight']), league: _double(r['league'])),
      },
      watch: [
        ...base.watch,
        for (final r in _ordered(_slot('insight_watch_items')))
          if (r['team_id'] == id)
            ReadingWatch(key: '${r['item_key']}', name: '${r['name']}', unit: '${r['unit']}',
                threshold: _double(r['threshold']), value: _double(r['value']), past: r['past'] == true),
      ],
      quarterback: v?['qb_starter'] is String
          ? (starter: v!['qb_starter'] as String, touchdownRate: _double(v['qb_td_rate']))
          : base.quarterback,
      staff: v != null && (v['head_coach'] ?? v['offensive_coordinator'] ?? v['defensive_coordinator']) != null
          ? (headCoach: v['head_coach'] as String?, offense: v['offensive_coordinator'] as String?,
              defense: v['defensive_coordinator'] as String?)
          : base.staff,
      opponentDefense: v?['opponent_defense_games'] is num
          ? (games: _int(v!['opponent_defense_games']), rush: _double(v['opponent_rush_allowed']),
              rushRank: _int(v['opponent_rush_rank']), pass: _double(v['opponent_pass_allowed']),
              passRank: _int(v['opponent_pass_rank']))
          : base.opponentDefense,
      evidence: TeamEvidence.decode(evidence) ?? base.evidence,
    );
  }

  /// Where each offence's points come from, as the reading's `matchupRings` block; none until it's written, or if
  /// it breaks the block's contract.
  MatchupRings? matchupRings(String home, String away) {
    final m = _slot('insight_matchups').firstOrNull;
    if (m == null) return null;
    final directions = [..._slot('insight_matchup_directions')]
      ..sort((a, b) => (a['offence_team_id'] == home ? 0 : 1).compareTo(b['offence_team_id'] == home ? 0 : 1));
    List<Map<String, dynamic>> of(String slot, Map<String, Object?> keys) => [
      for (final r in _slot(slot))
        if (keys.entries.every((k) => r[k.key] == k.value)) r,
    ];
    return MatchupRings.decode({
      'version': 1,
      'asOf': m['as_of'],
      'through': {'season': m['through_season'], 'weeks': m['through_weeks'] ?? const []},
      'provisional': m['provisional'] == true,
      'note': m['note'],
      'directions': [
        for (final d in directions)
          {
            'offence': d['offence_team_id'],
            'defence': d['defence_team_id'],
            'totalPts': d['total_pts'],
            'rings': [
              for (final r in of('insight_matchup_rings', {'offence_team_id': d['offence_team_id']}))
                {
                  'ring': r['ring'],
                  'label': r['label'],
                  'offenceUnit': r['offence_unit'],
                  'defenceUnit': r['defence_unit'],
                  'offencePts': r['offence_pts'],
                  'defencePts': r['defence_pts'],
                  'carriedPts': r['carried_pts'],
                  'pts': r['pts'],
                  'untracked': r['untracked'],
                  'measures': [
                    for (final x in _ordered(of('insight_matchup_measures',
                        {'offence_team_id': d['offence_team_id'], 'ring': r['ring']})))
                      {
                        'key': x['measure_key'],
                        'label': x['label'],
                        'unit': x['unit'],
                        'offence': x['offence'],
                        'defence': x['defence'],
                        'matchup': x['matchup'],
                        'league': x['league'],
                        'offenceWantsHigher': x['offence_wants_higher'],
                      },
                  ],
                },
            ],
          },
      ],
    }, home: home, away: away);
  }

  bool _isProp(Map<String, dynamic> r, String playerId, String target) =>
      r['player_id'] == playerId && r['target'] == target;

  /// Why [playerId]'s [target] leans: each reason naming its layer and how far it swings the chance.
  List<ReadingReason> reasons(String playerId, String target) => [
    for (final r in _ordered(_slot('insight_player_reasons')))
      if (_isProp(r, playerId, target))
        ReadingReason(layer: '${r['layer']}', direction: ReasonDirection.parse(r['direction']), text: '${r['text']}',
            swing: r['swing_from'] is num ? [_int(r['swing_from']), _int(r['swing_to'])] : null),
  ];

  String? tag(String playerId, String target) =>
      _slot('insight_player_tags').where((r) => _isProp(r, playerId, target)).firstOrNull?['tag'] as String?;

  /// The legs that move with [playerId]'s [target].
  List<ReadingTogether> together(String playerId, String target) => [
    for (final r in _slot('insight_together'))
      if (_isProp(r, playerId, target))
        ReadingTogether(withId: '${r['with_target']}:${r['with_subject_key']}', withLabel: '${r['with_label']}',
            both: _int(r['both_per100']), unrelated: _int(r['unrelated_per100'])),
  ];

  /// What if…: the scenes, how often each happens and the over in it.
  List<ReadingFlip> scenes(String playerId, String target) => [
    for (final r in _slot('insight_scenes'))
      if (_isProp(r, playerId, target))
        ReadingFlip(scene: '${r['scene']}', share: _int(r['share']), sims: 0, over: _int(r['over'])),
  ];

  /// The over in each halftime script, by script.
  Map<String, int> byScript(String playerId, String target) => {
    for (final r in _slot('insight_script_props'))
      if (_isProp(r, playerId, target)) '${r['script_key']}': _int(r['over']),
  };
}
