import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/explorer/explorer_repository.dart' show MarginalForecastSource;
import '../features/reading/game_reading.dart';
import '../features/reading/game_reading_repository.dart';
import '../platform/main_thread_decode.dart';
import '../platform/quantlay_datastore.dart';
import 'backend_insights.dart';
import 'backend_reading.dart';

/// Rows of a view, every page of them (the query names its order, ascending unless it says otherwise: postgrest's
/// own default is descending): PostgREST answers at most its `max-rows` (1,000) to a request, and a phone
/// decodes each page on its main thread (a page of narrow rows stays well within its 512 KB).
Future<List<Map<String, dynamic>>> readAll(
  PostgrestTransformBuilder<List<Map<String, dynamic>>> Function() query, {
  int? page,
}) async {
  page ??= MainThreadDecode.limited ? phonePage : 1000;
  final rows = <Map<String, dynamic>>[];
  for (var from = 0;; from += page) {
    final batch = await query().range(from, from + page - 1).timeout(const Duration(seconds: 20));
    rows.addAll(batch);
    if (batch.length < page) return rows;
  }
}

/// The rows a phone reads in one page: each page is one main-thread parse, and a page of 1,000 line readouts came to
/// 565 KB, past the phone's limit ([MainThreadDecode]); 400 keeps the widest rows near 230 KB.
const phonePage = 400;

/// [reads], one at a time on a phone (each parse lands before the next begins: the phone rule the old readers kept),
/// together elsewhere.
Future<List<T>> inTurn<T>(List<Future<T> Function()> reads) async {
  if (!MainThreadDecode.limited) return Future.wait([for (final read in reads) read()]);
  return [for (final read in reads) await read()];
}

/// The page's game readings from the backend: each game's current pregame forecast (`api.forecasts`), read first as
/// its summary (the game, both teams, the counts) and, when a page shows them, with its player rows. A final game's
/// reading carries how it landed (`api.outcomes`). A phone keeps two readings, a desktop six.
class BackendGameReadings implements GameReadingRepository {
  /// [datastore]: another client than the page's (tests).
  BackendGameReadings({this.datastore});
  final Future<SupabaseClient>? datastore;
  Future<SupabaseClient> get client => datastore ?? QuantlayDatastore.client();

  static int get _kept => MainThreadDecode.limited ? 2 : 6;
  static const _distributionColumns = 'forecast_id,subject_kind,player_id,target,task,horizon,status,training_support,'
      'q10,q25,q50,q75,q90,probability,dots';
  static const _playerLineColumns = 'forecast_id,market_id,subject_kind,player_id,target,horizon,comparator,settlement,'
      'line,main,books,books_of,yes,no,push';
  static const _playerColumns = 'player_id,team_id,name,position';
  static const _forecastColumns =
      'forecast_id,game_id,prediction_digest,model_revision,bundle_id,engine_revision,computed_at,forecast_time,'
      'calibrated,production_qualified';
  static const _gameColumns =
      'game_id,season,week,status,away_team_id,home_team_id,away_score,home_score,away_periods,home_periods,overtime';

  Future<Map<String, Map<String, dynamic>>>? _current;
  Future<Map<String, TargetShape>>? _targets;
  final _readings = <String, Future<GameReading>>{};
  final _props = <String, Future<GameReading>>{};
  Future<List<WeekLine>>? _lines;

  @override
  void invalidate() {
    _current = null;
    _readings.clear();
    _props.clear();
    _lines = null;
  }

  /// Each game's current pregame forecast, by game.
  Future<Map<String, Map<String, dynamic>>> _currentForecasts() {
    final held = _current;
    if (held != null) return held;
    final read = () async {
      final db = await client;
      final rows = await readAll(() => db.from('forecasts').select(_forecastColumns)
          .eq('kind', 'pregame').eq('current', true).order('game_id', ascending: true));
      return {for (final r in rows) '${r['game_id']}': r};
    }();
    _current = read;
    read.then<void>((_) {}, onError: (Object _) {
      if (identical(_current, read)) _current = null;
    });
    return read;
  }

  /// [gameId]'s current pregame forecast as the explorer names it (`ExplorerRepository.marginalSources`).
  Future<MarginalForecastSource?> marginalSource(String gameId) async {
    final forecast = (await _currentForecasts())[gameId];
    return forecast == null ? null : MarginalForecastSource('${forecast['prediction_digest']}', 'fullGame');
  }

  @override
  Future<Set<String>> published() async => (await _currentForecasts()).keys.toSet();

  @override
  Future<List<({String gameId, int week})>> rows() async => [
    for (final id in (await _currentForecasts()).keys) (gameId: id, week: int.parse(id.substring(5, 7))),
  ];

  @override
  Future<int?> propCount(String gameId, {String? forecastDigest}) async {
    final forecast = (await _currentForecasts())[gameId];
    if (forecast == null || forecastDigest == null || forecast['prediction_digest'] != forecastDigest) return null;
    // the players the books price: what the Props tab lists (owner 2026-10-14)
    final rows = await (await client).from('prop_counts').select('props,lined_props')
        .eq('forecast_id', forecast['forecast_id']).eq('horizon', 'full_game').limit(1)
        .timeout(const Duration(seconds: 20));
    return rows.isEmpty ? null : ((rows.first['lined_props'] ?? rows.first['props']) as num).toInt();
  }

  @override
  Future<GameReading> peek(String gameId) => _summary(gameId, null);

  @override
  Future<GameReading> load(String gameId, {String? forecastDigest, bool retry = false}) {
    final key = '$gameId|${forecastDigest ?? ''}';
    if (retry) {
      _current = null;
      _readings.remove(key);
    }
    final hit = _readings.remove(key);
    if (hit != null) return _readings[key] = hit;
    final read = _summary(gameId, forecastDigest, insights: true);
    _readings[key] = read;
    while (_readings.length > _kept) {
      _readings.remove(_readings.keys.first);
    }
    read.then<void>((_) {}, onError: (Object _) {
      if (identical(_readings[key], read)) _readings.remove(key);
    });
    return read;
  }

  /// The game's summary reading; with its analytical sections ([insights]) for the game page, not for a peek.
  Future<GameReading> _summary(String gameId, String? forecastDigest, {bool insights = false}) async {
    final forecast = (await _currentForecasts())[gameId];
    if (forecast == null) throw ReadingNotPublished(gameId);
    if (forecastDigest != null && forecast['prediction_digest'] != forecastDigest) throw ReadingNotCurrent(gameId);
    final db = await client;
    final forecastId = forecast['forecast_id'];
    final results = await Future.wait([
      db.from('games').select(_gameColumns).eq('game_id', gameId).limit(1),
      db.from('forecast_summaries').select().eq('forecast_id', forecastId).eq('horizon', 'full_game').limit(1),
      db.from('prop_counts').select('props,lined_props,players_with_lines')
          .eq('forecast_id', forecastId).eq('horizon', 'full_game').limit(1),
      db.from('forecast_board').select('books,lines,answered').eq('forecast_id', forecastId).limit(1),
      // The lean at each priced over/under main line (the stored count is the reading's own: 0 differences on
      // 2026_06_SEA_DEN): the week's strong calls without the rows.
      db.from('line_readouts').select('lean_per100').eq('forecast_id', forecastId).eq('horizon', 'full_game')
          .eq('subject_kind', 'player').eq('main', true).eq('comparator', 'over').eq('settlement', 'push_at_line')
          .not('lean_per100', 'is', null),
    ]).timeout(const Duration(seconds: 20));
    if (results[0].isEmpty || results[1].isEmpty) throw ReadingNotPublished(gameId);
    final game = results[0].first;
    final sections = insights ? await BackendInsights.read(db, '$forecastId') : BackendInsights.none;
    final featured = await _featured(db, '$forecastId', sections.featured);
    return BackendReading(game: game, forecast: forecast, summary: results[1].first,
        counts: results[2].firstOrNull, board: results[3].firstOrNull, insights: sections,
        leans: [for (final l in results[4]) (l['lean_per100'] as num).round()])
        .summaryReading(settlement: BackendReading.settlementOf(game, const []), featured: featured);
  }

  /// The props to watch ([ids], `<target>:<player>`) as player rows: their distributions, their lines and their
  /// players, read for those players alone (a few rows, where the Props tab's read is every row).
  Future<PlayerRows?> _featured(SupabaseClient db, String forecastId, List<String> ids) async {
    if (ids.isEmpty) return null;
    final players = {for (final id in ids) id.split(':').last}.toList();
    final targets = {for (final id in ids) id.split(':').first}.toList();
    bool watched(Map<String, dynamic> r) => ids.contains('${r['target']}:${r['player_id']}');
    final [distributions, readouts, named] = await inTurn([
      () => db.from('distributions').select(_distributionColumns).eq('forecast_id', forecastId)
          .eq('horizon', 'full_game').eq('subject_kind', 'player').inFilter('player_id', players)
          .inFilter('target', targets).timeout(const Duration(seconds: 20)),
      () => db.from('line_readouts').select(_playerLineColumns).eq('forecast_id', forecastId)
          .eq('horizon', 'full_game').eq('subject_kind', 'player').inFilter('player_id', players)
          .inFilter('target', targets).order('market_id', ascending: true).order('line', ascending: true)
          .timeout(const Duration(seconds: 20)),
      () => db.from('forecast_players').select(_playerColumns).eq('forecast_id', forecastId)
          .inFilter('player_id', players).timeout(const Duration(seconds: 20)),
    ]);
    return (distributions: distributions.where(watched).toList(), readouts: readouts.where(watched).toList(),
        players: named, targets: await _targetShapes());
  }

  Future<Map<String, TargetShape>> _targetShapes() {
    final held = _targets;
    if (held != null) return held;
    final read = () async {
      final rows = await (await client).from('targets').select('target,floor,lattice')
          .timeout(const Duration(seconds: 20));
      return {
        for (final r in rows)
          '${r['target']}': (floor: (r['floor'] as num?)?.toDouble(), lattice: (r['lattice'] as num).toDouble()),
      };
    }();
    _targets = read;
    read.then<void>((_) {}, onError: (Object _) {
      if (identical(_targets, read)) _targets = null;
    });
    return read;
  }

  @override
  Future<GameReading> loadProps(GameReading reading) {
    final ref = reading.propsRef;
    if (ref == null) return Future.value(reading);
    final key = '${reading.gameId}|${ref.key}';
    final existing = _props[key];
    if (existing != null) return existing;
    final future = () async {
      final db = await client;
      final forecastId = ref.key;
      final forecasts = await db.from('forecasts').select(_forecastColumns).eq('forecast_id', forecastId).limit(1);
      final games = await db.from('games').select(_gameColumns).eq('game_id', reading.gameId).limit(1);
      final summaries = await db.from('forecast_summaries').select()
          .eq('forecast_id', forecastId).eq('horizon', 'full_game').limit(1);
      if (forecasts.isEmpty || games.isEmpty || summaries.isEmpty) throw ReadingNotPublished(reading.gameId);
      final game = games.first;
      final sections = BackendInsights.read(db, forecastId, players: true);
      final parts = await inTurn([
        () => readAll(() => db.from('distributions').select(_distributionColumns)
            .eq('forecast_id', forecastId).eq('horizon', 'full_game').eq('subject_kind', 'player')
            .order('player_id', ascending: true).order('target', ascending: true)),
        () => readAll(() => db.from('line_readouts').select(_playerLineColumns)
            .eq('forecast_id', forecastId).eq('horizon', 'full_game').eq('subject_kind', 'player')
            .order('market_id', ascending: true).order('line', ascending: true)),
        // the game's and the teams' lines in every horizon: Game lines, Game props, Halves, Quarters
        () => readAll(() => db.from('line_readouts')
            .select('forecast_id,game_id,market_id,subject_kind,team_id,target,horizon,comparator,settlement,line,'
                'main,yes,no')
            .eq('forecast_id', forecastId).inFilter('subject_kind', ['game', 'team'])
            .order('market_id', ascending: true).order('line', ascending: true)),
        () => readAll(() => db.from('forecast_players').select(_playerColumns)
            .eq('forecast_id', forecastId).order('player_id', ascending: true)),
        if (game['status'] == 'final')
          () => readAll(() => db.from('outcomes').select('subject_kind,player_id,target,horizon,value,status,observed_at')
              .eq('game_id', reading.gameId).eq('subject_kind', 'player').eq('horizon', 'full_game')
              .order('player_id', ascending: true).order('target', ascending: true))
        else
          () => Future.value(const <Map<String, dynamic>>[]),
      ]);
      final full = BackendReading(game: game, forecast: forecasts.first, summary: summaries.first,
          insights: await sections).full(
        distributions: parts[0], readouts: parts[1], players: parts[3], targets: await _targetShapes(),
        marketReadouts: parts[2], settlement: BackendReading.settlementOf(game, parts[4]));
      if (full.forecastDigest != reading.forecastDigest) {
        throw const FormatException('Forecast props belong to another prediction.');
      }
      return full;
    }();
    _props[key] = future;
    while (_props.length > _kept) {
      _props.remove(_props.keys.first);
    }
    future.then<void>((_) {}, onError: (Object _) {
      if (identical(_props[key], future)) _props.remove(key);
    });
    return future;
  }

  @override
  Future<List<WeekLine>> weekLines() => _lines ??= () async {
    final ids = (await rows()).toList();
    if (ids.isEmpty) return const <WeekLine>[];
    final newest = ids.map((r) => r.gameId.substring(0, 7)).reduce((a, b) => a.compareTo(b) >= 0 ? a : b);
    final lines = <WeekLine>[];
    for (final row in ids) {
      if (!row.gameId.startsWith(newest)) continue;
      try {
        final r = await loadProps(await _summary(row.gameId, null));
        lines.addAll([for (final p in r.props) WeekLine(gameId: r.gameId, matchup: '${r.away} @ ${r.home}', prop: p)]);
      } catch (_) {
        // A game whose forecast cannot be read offers no lines.
      }
    }
    return lines;
  }();
}
