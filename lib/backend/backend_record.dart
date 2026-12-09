import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/review/forecast_record.dart';
import '../features/review/placement.dart';
import '../platform/quantlay_datastore.dart';
import 'backend_readings.dart' show readAll;

/// The forecast record from the backend: the current season's games (`api.games`), each one's pregame forecast
/// (`api.forecasts`: verified when it was published before kickoff, after the fact otherwise) and, for calibration,
/// its full-game home-win chance (`api.forecast_summaries`) against how the game ended. Where a final landed in its
/// forecast is read from the forecast's margin quantiles (`api.distributions`, `home_margin`).
class BackendRecord {
  /// [datastore]: another client than the page's (tests).
  BackendRecord({this.datastore});
  final Future<SupabaseClient>? datastore;
  Future<SupabaseClient> get client => datastore ?? QuantlayDatastore.client();

  Future<ForecastRecord> record() async {
    final db = await client;
    final current = await db.from('current_week').select('season').limit(1).timeout(const Duration(seconds: 20));
    if (current.isEmpty) return ForecastRecord(saved: const [], settled: const []);
    final season = (current.first['season'] as num).toInt();
    final parts = await Future.wait([
      readAll(() => db.from('games')
          .select('game_id,week,kickoff_at,status,away_team_id,home_team_id,away_score,home_score')
          .eq('season', season).order('kickoff_at', ascending: true).order('game_id', ascending: true)),
      readAll(() => db.from('forecasts').select('game_id,prediction_digest,published_at')
          .eq('kind', 'pregame').eq('current', true).like('game_id', '${season}_%')
          .order('game_id', ascending: true)),
      readAll(() => db.from('forecast_summaries').select('game_id,home_win')
          .eq('kind', 'pregame').eq('current', true).eq('horizon', 'full_game').like('game_id', '${season}_%')
          .order('game_id', ascending: true)),
    ]).timeout(const Duration(seconds: 30));
    return recordOf(season, parts[0], parts[1], parts[2]);
  }

  /// The record from the season's rows: each game with a pregame forecast once, in kickoff order; the verified ones of
  /// final games settle with their home-win chance. A chance the forecast doesn't have calibrates nothing.
  static ForecastRecord recordOf(int season, List<Map<String, dynamic>> games, List<Map<String, dynamic>> forecasts,
      List<Map<String, dynamic>> summaries) {
    final byGame = {for (final f in forecasts) '${f['game_id']}': f};
    final homeWin = {
      for (final s in summaries)
        if ((s['home_win'] as Map?)?['point'] case final num point) '${s['game_id']}': point.toDouble(),
    };
    final saved = <SavedForecast>[];
    final settled = <SettledForecast>[];
    for (final g in games) {
      final id = '${g['game_id']}';
      final f = byGame[id];
      if (f == null) continue;
      final published = DateTime.parse('${f['published_at']}').toUtc();
      final kickoff = DateTime.parse('${g['kickoff_at']}').toUtc();
      final tier = published.isBefore(kickoff) ? ProvenanceTier.verified : ProvenanceTier.afterTheFact;
      saved.add((gameId: id, awayCode: '${g['away_team_id']}', homeCode: '${g['home_team_id']}', season: season,
          week: (g['week'] as num).toInt(), publishedAt: published, digest: '${f['prediction_digest']}', tier: tier));
      final home = g['home_score'], away = g['away_score'];
      if (tier == ProvenanceTier.verified && g['status'] == 'final' && home is num && away is num &&
          homeWin[id] != null) {
        settled.add((gameId: id, homeWin: homeWin[id]!, margin: home.toInt() - away.toInt()));
      }
    }
    return ForecastRecord(saved: List.unmodifiable(saved), settled: List.unmodifiable(settled));
  }

  /// Where [margin] (home minus away) landed in [gameId]'s pregame forecast; none without one.
  Future<Placement?> placement(String gameId, num margin) async {
    final db = await client;
    final rows = await db.from('distributions').select('q05,q25,q75,q95')
        .eq('game_id', gameId).eq('kind', 'pregame').eq('current', true)
        .eq('target', 'home_margin').eq('horizon', 'full_game').limit(1)
        .timeout(const Duration(seconds: 20));
    final bands = rows.isEmpty ? null : bandsOf(rows.single);
    return bands == null ? null : Placement.within(bands, margin);
  }

  /// A margin distribution's placement quantiles; none when one is missing.
  static MarginBands? bandsOf(Map<String, dynamic> row) {
    final q = [for (final k in const ['q05', 'q25', 'q75', 'q95']) (row[k] as num?)?.toDouble()];
    if (q.contains(null)) return null;
    return (q05: q[0]!, q25: q[1]!, q75: q[2]!, q95: q[3]!);
  }
}
