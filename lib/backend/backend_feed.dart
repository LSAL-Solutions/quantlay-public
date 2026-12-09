import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/live/live_feed.dart';
import '../features/venue/open_meteo.dart';
import '../features/venue/venue.dart';
import '../model/game_clock.dart';
import '../platform/quantlay_datastore.dart';
import '../theme/quantlay_team_identity.dart';
import 'backend_readings.dart' show readAll;

/// The live feed's snapshot (`QuantlayLiveFeedV1`), from the backend: the current week's games as scores and their
/// current states (`api.games`, `api.game_states_current`), the season's finals, the news (`api.news`), the week
/// entry and each game's newest weather reading (`api.weather_readings`). The week's topic (`week:<season>_<ww>`: a
/// game or a forecast changed), the news topic and the own topic of each game still to finish (`game:<id>`: a new
/// state or weather reading) say when to read again.
class BackendFeedSource implements LiveFeedSource {
  /// [datastore]: another client than the page's (tests); [now]: the moment (tests).
  BackendFeedSource({this.datastore, DateTime Function()? now}) : now = now ?? DateTime.now;
  final Future<SupabaseClient>? datastore;
  final DateTime Function() now;
  Future<SupabaseClient> get client => datastore ?? QuantlayDatastore.client();

  static const newsKept = 60;
  static const _scoreboard = 'https://www.espn.com/nfl/scoreboard';

  /// What the last snapshot said to listen to: the week's topic and those of its games in play.
  Set<String> _topics = const {};
  final _channels = <String, RealtimeChannel>{};
  VoidCallback? _changed;
  ValueChanged<bool>? _connected;

  @override
  Future<Map<String, dynamic>> snapshot() async {
    final db = await client;
    final current = await db.from('current_week').select('season,week').limit(1).timeout(const Duration(seconds: 20));
    if (current.isEmpty) throw const FormatException('The backend names no week yet.');
    final season = (current.first['season'] as num).toInt(), week = (current.first['week'] as num).toInt();
    final key = '${season}_${week.toString().padLeft(2, '0')}';
    final parts = await Future.wait([
      db.from('games').select('game_id,season,week,kickoff_at,status,away_team_id,home_team_id,away_score,'
          'home_score,overtime,finaled_at').eq('season', season).eq('week', week).order('kickoff_at', ascending: true).order('game_id', ascending: true),
      readAll(() => db.from('games').select('game_id,away_score,home_score,overtime,finaled_at')
          .eq('season', season).eq('status', 'final').order('game_id', ascending: true)),
      db.from('game_states_current').select().like('game_id', '${key}_%'),
      db.from('news').select().eq('retracted', false).order('published_at', ascending: false).limit(newsKept),
      db.from('forecasts').select('game_id').eq('kind', 'pregame').eq('current', true).like('game_id', '${key}_%'),
      db.from('weeks').select('season,week,state,games').eq('season', season).order('week', ascending: true),
      db.from('weather_readings').select('game_id,reading_id').like('game_id', '${key}_%'),
      // Where each game is on (api.games' networks, from ESPN at the cutover). Read on its own: a backend without
      // the column yet answers an error here, and the slate goes on without networks.
      db.from('games').select('game_id,networks').eq('season', season).eq('week', week).then<List<Map<String, dynamic>>>(
          (rows) => rows, onError: (Object _) => const <Map<String, dynamic>>[]),
    ]).timeout(const Duration(seconds: 20));
    final snapshot = envelope(
      season: season, week: week, games: parts[0], finals: parts[1], states: parts[2], news: parts[3],
      saved: {for (final f in parts[4]) '${f['game_id']}'}, weeks: parts[5], weather: parts[6],
      networks: {for (final g in parts[7]) '${g['game_id']}': [for (final n in g['networks'] as List? ?? const []) '$n']},
      now: now().toUtc());
    _follow({
      'week:$key', 'news',
      for (final g in parts[0]) if (g['status'] == 'scheduled' || g['status'] == 'in_progress') 'game:${g['game_id']}',
    });
    return snapshot;
  }

  /// The snapshot as the feed reads it (`QuantlayLiveFeedV1`).
  static Map<String, dynamic> envelope({
    required int season,
    required int week,
    required List<Map<String, dynamic>> games,
    required List<Map<String, dynamic>> finals,
    required List<Map<String, dynamic>> states,
    required List<Map<String, dynamic>> news,
    required Set<String> saved,
    required List<Map<String, dynamic>> weeks,
    List<Map<String, dynamic>> weather = const [],
    Map<String, List<String>> networks = const {},
    required DateTime now,
  }) {
    final at = now.toIso8601String();
    final byGame = {for (final s in states) '${s['game_id']}': s};
    String clock(Map<String, dynamic> s) {
      final seconds = (s['seconds_remaining'] as num?)?.toInt() ?? 0;
      final period = (s['period'] as num?)?.toInt() ?? 1;
      final label = period <= 4 ? 'Q$period' : (period == 5 ? 'OT' : 'OT${period - 4}');
      return s['phase'] == 'halftime' ? 'Halftime' : '$label ${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    }
    final scores = [
      for (final g in games)
        {
          'gameId': g['game_id'],
          'season': season,
          'away': g['away_team_id'],
          'home': g['home_team_id'],
          'awayScore': (g['away_score'] as num?)?.toInt(),
          'homeScore': (g['home_score'] as num?)?.toInt(),
          'phase': switch (g['status']) {
            'in_progress' => 'live',
            'final' => 'finalScore',
            'postponed' || 'cancelled' => 'postponed',
            _ => 'pregame',
          },
          'status': switch (g['status']) {
            'in_progress' => byGame[g['game_id']] == null ? 'In progress' : clock(byGame[g['game_id']]!),
            'final' => g['overtime'] == true ? 'Final/OT' : 'Final',
            'postponed' => 'Postponed',
            'cancelled' => 'Canceled',
            _ => 'Scheduled',
          },
          'source': 'ESPN',
          'url': _scoreboard,
          'updatedAt': at,
          'networks': networks['${g['game_id']}'] ?? const <String>[],
        },
    ];
    final live = <String, Map<String, dynamic>>{};
    for (final g in games) {
      final s = byGame[g['game_id']];
      if (g['status'] != 'in_progress' || s == null) continue;
      live['${g['game_id']}'] = {
        'stateRevision': (s['revision'] as num).toInt(),
        'phase': switch (s['phase']) { 'halftime' => 'halftime', 'final' => 'final', _ => 'live' },
        'period': s['period'],
        'clockSeconds': s['seconds_remaining'],
        'possession': s['possession'],
        'down': s['down'],
        'toGo': s['to_go'],
        'yardline100': s['yardline_100'],
        'updatedAt': s['observed_at'],
        'sourceKind': 'tensorlens_marginal',
        'engine': 'tensorlens',
      };
    }
    return {
      'object': 'QuantlayLiveFeedV1',
      'lastSuccessAt': at,
      'freshForSeconds': 300,
      'healthy': true,
      'reports': [for (final n in news) ?_report(n)],
      'scores': scores,
      'prices': const [],
      'runs': const [],
      'marketCatalogs': const [],
      'marketCatalogIndex': const [],
      'weatherIndex': [for (final w in weather) {'gameId': w['game_id'], 'revision': w['reading_id']}],
      'finals': {
        for (final f in finals)
          '${f['game_id']}': [
            (f['away_score'] as num).toInt(),
            (f['home_score'] as num).toInt(),
            f['overtime'] == true ? 'Final/OT' : 'Final',
          ],
      },
      'live': live,
      'week': weekEntry(season, week, games, saved, weeks, now),
    };
  }

  /// A news item as the feed's report: its development, revision and the teams it names.
  static Map<String, dynamic>? _report(Map<String, dynamic> n) {
    final url = Uri.tryParse('${n['url']}');
    if (url == null || url.scheme != 'https') return null;
    final game = n['game_id'] as String?;
    return {
      'id': n['news_id'],
      'developmentId': n['development_id'] ?? n['news_id'],
      'revision': (n['revision'] as num?)?.toInt() ?? 1,
      'title': n['title'],
      'summary': (n['summary'] as String?)?.isNotEmpty == true ? n['summary'] : n['title'],
      'source': n['publisher'] ?? 'ESPN',
      'url': url.toString(),
      'publishedAt': n['published_at'],
      'ingestedAt': n['ingested_at'] ?? n['published_at'],
      'eventAt': n['event_at'],
      'gameId': game,
      'season': game == null ? null : int.tryParse(game.substring(0, 4)),
      'retracted': n['retracted'] == true,
      'corrected': n['corrected'] == true,
      'association': switch (n['association']) { 'exact' || 'league' => n['association'], _ => 'unresolved' },
      'kind': LiveReport.kinds.contains(n['kind']) ? n['kind'] : 'report',
      'teams': [for (final t in n['teams'] as List? ?? const []) '$t'],
    };
  }

  /// The week's entry (`QuantlayWeekEntryV1`): its state from its games, each game's, and the slate's hero: the game
  /// in play, else tonight's or the next kickoff, else the one just settled.
  static Map<String, dynamic> weekEntry(int season, int week, List<Map<String, dynamic>> games, Set<String> saved,
      List<Map<String, dynamic>> weeks, DateTime now) {
    DateTime kickoff(Map<String, dynamic> g) => DateTime.parse('${g['kickoff_at']}').toUtc();
    final live = games.where((g) => g['status'] == 'in_progress').toList();
    final ahead = games.where((g) => g['status'] == 'scheduled').toList();
    final done = games.where((g) => g['status'] == 'final').toList()
      ..sort((a, b) => '${a['finaled_at']}'.compareTo('${b['finaled_at']}'));
    final settled = games.every((g) => g['status'] == 'final' || g['status'] == 'cancelled');
    final next = weeks.where((w) => (w['week'] as num).toInt() == week + 1).firstOrNull;
    final state = live.isNotEmpty || (done.isNotEmpty && !settled)
        ? 'in_play'
        : settled
        ? (next != null ? 'next_week_up' : 'settled')
        : 'ahead';
    bool tonight(Map<String, dynamic> g) {
      final k = kickoff(g);
      return k.isAfter(now) && k.difference(now) < const Duration(hours: 18);
    }
    final ({Map<String, dynamic> game, String label})? hero = live.isNotEmpty
        ? (game: live.first, label: 'in_play')
        : ahead.isNotEmpty
        ? (game: ahead.first, label: tonight(ahead.first) ? 'tonight' : 'next_up')
        : done.isNotEmpty
        ? (game: done.last, label: 'just_settled')
        : null;
    return {
      'object': 'QuantlayWeekEntryV1',
      'season': season,
      'week': week,
      'state': state,
      'finals': {'linked': done.length, 'of': games.length},
      if (state == 'next_week_up') 'next': {'season': season, 'week': week + 1, 'state': 'saved', 'saved': 0,
        'of': (next!['games'] as num).toInt()},
      if (week > 1) 'previous': {'season': season, 'week': week - 1},
      if (hero != null)
        'hero': {'label': hero.label, 'gameId': hero.game['game_id'], 'saved': saved.contains(hero.game['game_id']),
          'kickoff': kickoff(hero.game).toIso8601String()},
      'games': [
        for (final g in games)
          {
            'gameId': g['game_id'],
            'state': switch (g['status']) { 'in_progress' => 'in_play', 'final' => 'settled', _ => 'to_come' },
            'saved': saved.contains(g['game_id']),
            'final': g['status'] == 'final',
            'kickoff': kickoff(g).toIso8601String(),
          },
      ],
    };
  }

  /// A game's newest weather reading (`api.weather_readings`, `api.weather_hours`), taken once by the backend for every
  /// visitor; none until it has one.
  @override
  Future<Map<String, dynamic>?> weather(String gameId) async {
    final db = await client;
    final parts = await Future.wait([
      db.from('weather_readings').select().eq('game_id', gameId).limit(1),
      db.from('weather_hours').select().eq('game_id', gameId).order('hour_at', ascending: true),
      db.from('games').select('kickoff_at,venue_name,home_team_id').eq('game_id', gameId).limit(1),
    ]).timeout(const Duration(seconds: 20));
    if (parts[0].isEmpty || parts[2].isEmpty) return null;
    return kickoffReading(gameId, parts[0].single, parts[1], parts[2].single);
  }

  /// The backend's reading as the page reads one from Open-Meteo (`OpenMeteo.kickoffJson`, the same conversion): its
  /// hours, and its game day at the venue's own clock. None for a venue the app doesn't know or a reading without an
  /// hour at kickoff.
  static Map<String, dynamic>? kickoffReading(String gameId, Map<String, dynamic> reading,
      List<Map<String, dynamic>> hours, Map<String, dynamic> game) {
    final home = QuantlayTeams.nameOf('${game['home_team_id']}');
    final venue = home == null ? null : Venues.at(game['venue_name'] as String?, home);
    if (venue == null || hours.isEmpty) return null;
    final kickoff = DateTime.parse('${game['kickoff_at']}').toUtc();
    final zoned = GameClock.inZone(kickoff, venue.timeZone);
    final offset = zoned.timeZoneOffset;
    final local = kickoff.add(offset);
    int? seconds(Object? at) => at == null ? null : DateTime.parse('$at').millisecondsSinceEpoch ~/ 1000;
    List<Object?> column(String key) => [for (final h in hours) h[key]];
    final reply = {
      'utc_offset_seconds': offset.inSeconds,
      'timezone': venue.timeZone,
      'timezone_abbreviation': zoned.timeZoneName,
      'hourly': {
        'time': [for (final h in hours) seconds(h['hour_at'])],
        'temperature_2m': column('temperature_f'),
        'weather_code': column('weather_code'),
        'wind_speed_10m': column('wind_mph'),
        'wind_gusts_10m': column('gust_mph'),
        'wind_direction_10m': column('wind_direction_deg'),
        'is_day': [for (final h in hours) h['is_day'] == true ? 1 : 0],
        'precipitation': column('precipitation_mm'),
        'cloud_cover': column('cloud_cover_pct'),
        'relative_humidity_2m': column('humidity_pct'),
      },
      'daily': {
        'time': [DateTime.utc(local.year, local.month, local.day).subtract(offset).millisecondsSinceEpoch ~/ 1000],
        'temperature_2m_min': [reading['low_f']],
        'temperature_2m_max': [reading['high_f']],
        'weather_code': [reading['day_code']],
        'sunrise': [seconds(reading['sunrise_at'])],
        'sunset': [seconds(reading['sunset_at'])],
      },
    };
    try {
      return OpenMeteo.kickoffJson(reply, gameId: gameId, venue: venue, requested: Uri.parse(OpenMeteo.endpoint),
          kickoff: kickoff, retrievedAt: DateTime.parse('${reading['issued_at']}').toUtc());
    } on FormatException {
      return null;
    }
  }

  @override
  Future<Future<void> Function()> watch(VoidCallback changed, ValueChanged<bool> connected) async {
    _changed = changed;
    _connected = connected;
    await _subscribe(_topics);
    return () async {
      _changed = null;
      _connected = null;
      final db = await client;
      for (final channel in _channels.values.toList()) {
        await db.removeChannel(channel);
      }
      _channels.clear();
    };
  }

  /// Listens on [topics] from now on (the snapshot's), once someone is watching.
  void _follow(Set<String> topics) {
    if (setEquals(topics, _topics)) return;
    _topics = topics;
    if (_changed != null) unawaited(_subscribe(topics));
  }

  Future<void> _subscribe(Set<String> topics) async {
    final db = await client;
    for (final topic in _channels.keys.where((t) => !topics.contains(t)).toList()) {
      await db.removeChannel(_channels.remove(topic)!);
    }
    void hint(Object? _) => _changed?.call();
    for (final topic in topics.where((t) => !_channels.containsKey(t))) {
      final channel = db.channel(topic);
      if (topic == 'news') {
        channel.onBroadcast(event: 'news', callback: hint);
      } else if (topic.startsWith('week:')) {
        channel..onBroadcast(event: 'game', callback: hint)..onBroadcast(event: 'forecast', callback: hint);
      } else {
        channel
          ..onBroadcast(event: 'state', callback: hint)
          ..onBroadcast(event: 'game', callback: hint)
          ..onBroadcast(event: 'weather', callback: hint);
      }
      channel.subscribe((status, [_]) {
        if (topic.startsWith('week:')) _connected?.call(status == RealtimeSubscribeStatus.subscribed);
      });
      _channels[topic] = channel;
    }
  }
}
