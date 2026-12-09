import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/explorer/explorer_bundle.dart' show ScheduleGame;
import '../features/published_week/published_week.dart';
import '../platform/quantlay_datastore.dart';
import '../theme/quantlay_team_identity.dart';
import 'backend_readings.dart' show readAll;

/// The week the site shows, from the backend: the current week (`api.current_week`: the earliest with a game still
/// to settle, else the latest), its games with their venues (`api.games`), the teams' names (`api.teams`) and each
/// game's current pregame forecast (`api.forecasts`). It leads with the game in play, else the next kickoff, else
/// the last final. The week's Realtime topic (`week:<season>_<ww>`) says when a game or a forecast changed; the
/// controller then reads again, and a week that settled moves the subscription to the next.
class BackendWeekRepository implements PublishedWeekRepository {
  /// [datastore]: another client than the page's (tests); [now]: the moment (tests).
  BackendWeekRepository({this.datastore, DateTime Function()? now}) : now = now ?? DateTime.now;
  final Future<SupabaseClient>? datastore;
  final DateTime Function() now;
  Future<SupabaseClient> get client => datastore ?? QuantlayDatastore.client();

  Map<String, String>? _teams;
  String? _topic;
  RealtimeChannel? _channel;
  VoidCallback? _changed;
  ValueChanged<bool>? _connected;

  @override
  Future<PublishedWeek> load() async {
    final db = await client;
    final current = await db.from('current_week').select('season,week').limit(1).timeout(const Duration(seconds: 20));
    if (current.isEmpty) throw const FormatException('The backend names no week yet.');
    final season = (current.first['season'] as num).toInt(), week = (current.first['week'] as num).toInt();
    final key = '${season}_${week.toString().padLeft(2, '0')}';
    final results = await Future.wait([
      db.from('games')
          .select('game_id,season,week,kickoff_at,status,away_team_id,home_team_id,venue_name')
          .eq('season', season).eq('week', week).order('kickoff_at', ascending: true).order('game_id', ascending: true),
      db.from('forecasts').select('game_id,prediction_digest')
          .eq('kind', 'pregame').eq('current', true).like('game_id', '${key}_%').order('game_id', ascending: true),
      if (_teams == null) db.from('teams').select('team_id,name') else Future.value(const <Map<String, dynamic>>[]),
    ]).timeout(const Duration(seconds: 20));
    _teams ??= {for (final t in results[2]) '${t['team_id']}': '${t['name']}'};
    final week_ = weekOf(season, week, results[0], results[1], _teams!, now().toUtc());
    _follow('week:$key');
    return week_;
  }

  /// The week as the page reads it ([PublishedWeek.of]), named by a digest of everything it shows.
  static PublishedWeek weekOf(int season, int week, List<Map<String, dynamic>> games,
      List<Map<String, dynamic>> forecasts, Map<String, String> teams, DateTime now) {
    if (games.isEmpty) throw const FormatException('The week has no games.');
    DateTime kickoff(Map<String, dynamic> g) => DateTime.parse('${g['kickoff_at']}').toUtc();
    final live = games.where((g) => g['status'] == 'in_progress').toList();
    final ahead = games.where((g) => g['status'] == 'scheduled' && !kickoff(g).isBefore(now)).toList();
    final done = games.where((g) => g['status'] == 'final').toList();
    final featured = live.firstOrNull ?? ahead.firstOrNull ?? done.lastOrNull ?? games.first;
    final data = <String, dynamic>{
      'object': 'QuantlayPublishedWeekV2',
      'season': season,
      'week': week,
      'issueAt': kickoff(games.first).toIso8601String(),
      'featured': featured['game_id'],
      'games': [
        for (final g in games)
          {
            'gameId': g['game_id'],
            'season': season,
            'week': week,
            'kickoff': kickoff(g).toIso8601String(),
            'home': {'code': g['home_team_id'], 'name': _name('${g['home_team_id']}', teams)},
            'away': {'code': g['away_team_id'], 'name': _name('${g['away_team_id']}', teams)},
            'stadium': g['venue_name'],
          },
      ],
    };
    final digest = sha256.convert(utf8.encode(jsonEncode([
      data,
      [for (final g in games) [g['game_id'], g['status']]],
      [for (final f in forecasts) [f['game_id'], f['prediction_digest']]],
    ]))).toString();
    return PublishedWeek.of(data, digest);
  }

  @override
  WeekWatch get watch => (changed, connected) async {
    _changed = changed;
    _connected = connected;
    if (_topic case final topic?) await _subscribe(topic);
    return () async {
      _changed = null;
      _connected = null;
      final channel = _channel;
      _channel = null;
      if (channel != null) await (await client).removeChannel(channel);
    };
  };

  /// Listens on [topic] from now on (the current week's), once someone is watching.
  void _follow(String topic) {
    if (_topic == topic) return;
    _topic = topic;
    if (_changed != null) unawaited(_subscribe(topic));
  }

  Future<void> _subscribe(String topic) async {
    final db = await client;
    final previous = _channel;
    if (previous != null) {
      _channel = null;
      await db.removeChannel(previous);
    }
    void hint(Object? _) => _changed?.call();
    final channel = db.channel(topic)
      ..onBroadcast(event: 'game', callback: hint)
      ..onBroadcast(event: 'forecast', callback: hint)
      ..subscribe((status, [_]) {
        final joined = status == RealtimeSubscribeStatus.subscribed;
        _connected?.call(joined);
        if (joined) _changed?.call();
      });
    _channel = channel;
  }
}

/// The season's games, as the season ticker and the book-line resolver read them ([ScheduleGame]): the current
/// week's season from the backend (`api.games`, `api.teams`).
class BackendSchedule {
  /// [datastore]: another client than the page's (tests).
  BackendSchedule({this.datastore});
  final Future<SupabaseClient>? datastore;
  Future<SupabaseClient> get client => datastore ?? QuantlayDatastore.client();

  Future<List<ScheduleGame>> season() async {
    final db = await client;
    final current = await db.from('current_week').select('season').limit(1).timeout(const Duration(seconds: 20));
    if (current.isEmpty) return const [];
    final season = (current.first['season'] as num).toInt();
    final parts = await Future.wait([
      readAll(() => db.from('games').select('game_id,season,week,kickoff_at,away_team_id,home_team_id,venue_name')
          .eq('season', season).order('kickoff_at', ascending: true).order('game_id', ascending: true)),
      db.from('teams').select('team_id,name'),
    ]).timeout(const Duration(seconds: 20));
    final names = {for (final t in parts[1]) '${t['team_id']}': '${t['name']}'};
    return [
      for (final g in parts[0])
        ScheduleGame.fromJson({
          'gameId': g['game_id'],
          'season': (g['season'] as num).toInt(),
          'week': (g['week'] as num).toInt(),
          'kickoff': '${g['kickoff_at']}',
          'home': {'code': g['home_team_id'], 'name': _name('${g['home_team_id']}', names)},
          'away': {'code': g['away_team_id'], 'name': _name('${g['away_team_id']}', names)},
          'stadium': g['venue_name'],
        }),
    ];
  }
}

/// A team as the app names it ([QuantlayTeams.nameOf]); the backend's name for a team the app doesn't know.
String _name(String code, Map<String, String> backend) => QuantlayTeams.nameOf(code) ?? backend[code] ?? code;
