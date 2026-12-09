import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/live/live_game.dart';
import '../platform/quantlay_datastore.dart';
import 'backend_reading.dart' show speciesOf;
import 'backend_readings.dart' show readAll;

/// A live forecast's summary as the page names it: the forecast and the state revision it was computed for. The
/// summary is built from the backend's rows, never read as a file.
String liveSummaryPointer(String forecastId, int stateRevision) =>
    '/backend/forecasts/$forecastId/$stateRevision.summary.json';

/// The forecast a [liveSummaryPointer] names; none for another pointer.
String? liveSummaryForecast(String? pointer) =>
    pointer == null ? null : RegExp(r'^/backend/forecasts/([0-9a-f-]{36})/\d+\.summary\.json$').firstMatch(pointer)?.group(1);

/// The backend's game phase as the live page names it.
LivePhase livePhaseOf(Object? phase) => switch (phase) {
  'halftime' => LivePhase.halftime,
  'final' => LivePhase.finalScore,
  _ => LivePhase.live,
};

/// Each game's current live forecast (`api.forecasts`, kind live) with the state it was computed for
/// (`api.game_states`), as the live feed's entry for the game ([LiveGameState]).
class BackendLiveEditions {
  /// [datastore]: another client than the page's (tests).
  BackendLiveEditions({this.datastore});
  final Future<SupabaseClient>? datastore;
  Future<SupabaseClient> get client => datastore ?? QuantlayDatastore.client();

  /// [gameId]'s current live forecast as the feed's entry; none before its first.
  Future<LiveGameState?> current(String gameId) async {
    final db = await client;
    final forecasts = await db.from('forecasts')
        .select('forecast_id,prediction_digest,state_revision,production_qualified,published_at')
        .eq('game_id', gameId).eq('kind', 'live').eq('current', true).limit(1)
        .timeout(const Duration(seconds: 20));
    if (forecasts.isEmpty) return null;
    final f = forecasts.first;
    final revision = (f['state_revision'] as num).toInt();
    final states = await db.from('game_states').select()
        .eq('game_id', gameId).eq('revision', revision).limit(1)
        .timeout(const Duration(seconds: 20));
    if (states.isEmpty) return null;
    final s = states.first;
    return LiveGameState(
      gameId: gameId,
      stateRevision: revision,
      phase: livePhaseOf(s['phase']),
      period: (s['period'] as num?)?.toInt(),
      clockSeconds: (s['seconds_remaining'] as num?)?.toInt(),
      possession: s['possession'] as String?,
      down: (s['down'] as num?)?.toInt(),
      toGo: (s['to_go'] as num?)?.toInt(),
      yardline100: (s['yardline_100'] as num?)?.toInt(),
      summary: liveSummaryPointer('${f['forecast_id']}', revision),
      summarySha256: '${f['prediction_digest']}',
      forecastDigest: '${f['prediction_digest']}',
      editionRevision: revision + 1,
      sourceKind: 'tensorlens_marginal',
      engine: 'tensorlens',
      provisional: f['production_qualified'] != true,
      updatedAt: DateTime.tryParse('${s['observed_at']}')?.toUtc(),
    );
  }
}

/// A live forecast's summary (`QuantlayLiveSummaryV1` as the page reads it), from the backend: who wins now
/// (`api.forecast_summaries`), how that moved since kickoff (every live forecast of the game, at the state it was
/// computed for, after the pregame one), the lines now, the props at their pregame main lines now and their value so
/// far (`api.line_readouts`, `api.distributions`), and the state it read (`api.game_states`, `api.games`).
class BackendLiveSummaries {
  /// [datastore]: another client than the page's (tests).
  BackendLiveSummaries({this.datastore});
  final Future<SupabaseClient>? datastore;
  Future<SupabaseClient> get client => datastore ?? QuantlayDatastore.client();

  static const historyKept = 240;

  Future<LiveSummary?> summary(LiveGameState entry) async {
    final forecastId = liveSummaryForecast(entry.summary);
    if (forecastId == null) return null;
    final db = await client;
    final id = entry.gameId;
    final parts = await Future.wait([
      db.from('forecasts').select('forecast_id,prediction_digest,state_revision,model_revision,production_qualified,'
          'computed_at').eq('forecast_id', forecastId).limit(1),
      db.from('games').select('game_id,home_team_id,away_team_id,home_periods,away_periods').eq('game_id', id).limit(1),
      readAll(() => db.from('forecast_summaries').select('forecast_id,kind,current,state_revision,home_win,away_win,tie,'
          'home_points,away_points,total_points').eq('game_id', id).eq('horizon', 'full_game')
          .order('kind', ascending: true).order('state_revision', ascending: true)),
      readAll(() => db.from('game_states').select().eq('game_id', id).order('revision', ascending: true)),
    ]).timeout(const Duration(seconds: 20));
    if (parts[0].isEmpty || parts[1].isEmpty) return null;
    final forecast = parts[0].first, game = parts[1].first;
    final revision = (forecast['state_revision'] as num).toInt();
    final summaries = parts[2];
    final live = summaries.where((s) => s['forecast_id'] == forecastId).firstOrNull;
    final states = {for (final s in parts[3]) (s['revision'] as num).toInt(): s};
    final state = states[revision];
    if (live == null || state == null) return null;
    final pregame = summaries.where((s) => s['kind'] == 'pregame' && s['current'] == true).firstOrNull;
    final pregameId = pregame?['forecast_id'] as String?;
    final lines = await Future.wait([
      if (pregameId != null)
        readAll(() => db.from('line_readouts').select('market_id,player_id,target,line,main,comparator,settlement')
            .eq('forecast_id', pregameId).eq('subject_kind', 'player').eq('horizon', 'full_game').eq('main', true))
      else
        Future.value(const <Map<String, dynamic>>[]),
      readAll(() => db.from('line_readouts').select('market_id,line,yes,no')
          .eq('forecast_id', forecastId).eq('subject_kind', 'player').eq('horizon', 'full_game')),
      readAll(() => db.from('distributions').select('player_id,target,observed_value')
          .eq('forecast_id', forecastId).eq('subject_kind', 'player').eq('horizon', 'full_game')
          .not('observed_value', 'is', null)),
    ]);
    return build(
      gameId: id, game: game, forecast: forecast, live: live, pregame: pregame, state: state,
      history: [
        for (final s in summaries)
          if (s['kind'] == 'live')
            if (states[(s['state_revision'] as num).toInt()] case final at?) (summary: s, state: at),
      ],
      mainLines: lines[0], liveReadouts: lines[1], soFar: lines[2],
    );
  }

  /// The summary from its rows (tests build it the same way).
  static LiveSummary build({
    required String gameId,
    required Map<String, dynamic> game,
    required Map<String, dynamic> forecast,
    required Map<String, dynamic> live,
    required Map<String, dynamic>? pregame,
    required Map<String, dynamic> state,
    required List<({Map<String, dynamic> summary, Map<String, dynamic> state})> history,
    required List<Map<String, dynamic>> mainLines,
    required List<Map<String, dynamic>> liveReadouts,
    required List<Map<String, dynamic>> soFar,
  }) {
    int? per100(Object? chance) =>
        chance is Map && chance['point'] is num ? (100 * (chance['point'] as num)).round() : null;
    double? middle(Object? range) => range is Map && range['middle'] is num ? (range['middle'] as num).toDouble() : null;
    final revision = (forecast['state_revision'] as num).toInt();
    final points = <LiveHistoryPoint>[
      if (per100(pregame?['home_win']) case final home?) (stateRevision: 0, period: 0, clockSeconds: 900, home: home),
      for (final h in history)
        if (per100(h.summary['home_win']) case final home?)
          (stateRevision: (h.summary['state_revision'] as num).toInt(),
           period: (h.state['period'] as num?)?.toInt() ?? 0,
           clockSeconds: (h.state['seconds_remaining'] as num?)?.toInt(),
           home: home),
    ];
    final kept = points.length <= historyKept
        ? points
        : [points.first, ...points.sublist(points.length - historyKept + 1)];
    final previous = history.where((h) => (h.summary['state_revision'] as num).toInt() < revision).lastOrNull;
    final before = per100((previous?.summary ?? pregame)?['home_win']), now = per100(live['home_win']);
    final home = '${game['home_team_id']}';
    final readoutsAt = <String, Map<String, dynamic>>{
      for (final r in liveReadouts) '${r['market_id']}|${(r['line'] as num).toDouble()}': r,
    };
    final valueSoFar = <String, double>{
      for (final d in soFar) '${d['target']}:${d['player_id']}': (d['observed_value'] as num).toDouble(),
    };
    final props = <String, LiveProp>{};
    for (final m in mainLines) {
      if (m['comparator'] != 'over') continue;
      final line = (m['line'] as num).toDouble();
      final at = readoutsAt['${m['market_id']}|$line'];
      final key = '${m['target']}:${m['player_id']}';
      props['${speciesOf('${m['target']}')}:${m['player_id']}'] = (
        line: line,
        over: per100(at?['yes']),
        under: per100(at?['no']),
        soFar: valueSoFar[key],
      );
    }
    final homePeriods = [for (final v in game['home_periods'] as List? ?? const []) (v as num).toInt()];
    final awayPeriods = [for (final v in game['away_periods'] as List? ?? const []) (v as num).toInt()];
    final observed = LiveObservedState(
      gameId: gameId,
      revision: revision,
      phase: livePhaseOf(state['phase']),
      observedAt: DateTime.tryParse('${state['observed_at']}')?.toUtc(),
      period: (state['period'] as num?)?.toInt(),
      clockSeconds: (state['seconds_remaining'] as num?)?.toInt(),
      home: (state['home_score'] as num?)?.toInt(),
      away: (state['away_score'] as num?)?.toInt(),
      homeQuarters: homePeriods,
      awayQuarters: awayPeriods,
      possession: state['possession'] as String?,
      yardline100: (state['yardline_100'] as num?)?.toInt(),
      down: (state['down'] as num?)?.toInt(),
      toGo: (state['to_go'] as num?)?.toInt(),
      drive: state['drive_number'] == null
          ? null
          : (number: (state['drive_number'] as num).toInt(), plays: (state['drive_plays'] as num?)?.toInt(),
             yards: (state['drive_yards'] as num?)?.toInt()),
      lastPlay: state['last_play'] as String?,
      event: state['event'] as String?,
      source: 'ESPN',
    );
    return LiveSummary(
      gameId: gameId,
      stateRevision: revision,
      updatedAt: DateTime.tryParse('${forecast['computed_at']}')?.toUtc(),
      state: observed,
      engine: (name: 'tensorlens', version: forecast['model_revision'] as String?, paths: null, seconds: null,
        provisional: forecast['production_qualified'] != true),
      winHome: now,
      winAway: per100(live['away_win']),
      tie: per100(live['tie']),
      pregame: pregame == null ? null : (winHome: per100(pregame['home_win']), winAway: per100(pregame['away_win']),
        spreadTeam: null, spreadLine: null, total: middle(pregame['total_points'])),
      lines: (spreadTeam: null, spreadLine: null, total: middle(live['total_points']),
        homePoints: middle(live['home_points']), awayPoints: middle(live['away_points'])),
      props: Map.unmodifiable(props),
      history: List.unmodifiable(kept),
      since: (fromRevision: (previous?.summary['state_revision'] as num?)?.toInt(), event: state['event'] as String?,
        changes: [if (before != null && now != null && before != now) (label: '$home win', from: before, to: now)]),
      sourceKind: 'tensorlens_marginal',
      forecastDigest: '${forecast['prediction_digest']}',
    );
  }
}
