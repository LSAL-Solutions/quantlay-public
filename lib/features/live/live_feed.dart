import 'dart:async';


import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../explorer/explorer_bundle.dart';
import '../explorer/odds.dart';
import '../markets/market_contract.dart';
import 'forecast_run.dart';
import '../../backend/backend_live.dart';
import 'live_game.dart';
import 'live_forecast_repository.dart';
import 'live_summary_repository.dart';
import 'week_entry.dart';
import '../../model/game_clock.dart';
import '../../platform/boot_diagnostics.dart';

export 'week_entry.dart';

String _text(Map j, String key) {
  final value = j[key];
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('Missing feed $key.');
  }
  return value;
}

Uri _source(Map j) {
  final uri = Uri.parse(_text(j, 'url'));
  if (uri.scheme != 'https' || uri.host.isEmpty) {
    throw const FormatException('A feed source must be an HTTPS URL.');
  }
  return uri;
}

DateTime _time(Map j, String key) => DateTime.parse(_text(j, key)).toUtc();

/// A report is never a model input just because its publication predates a run.
class LiveReport {
  LiveReport.fromJson(Map j)
    : id = _text(j, 'id'),
      developmentId = _text(j, 'developmentId'),
      revision = j['revision'] as int,
      title = _text(j, 'title'),
      summary = _text(j, 'summary'),
      source = _text(j, 'source'),
      url = _source(j),
      publishedAt = _time(j, 'publishedAt'),
      ingestedAt = _time(j, 'ingestedAt'),
      eventAt = j['eventAt'] == null ? null : _time(j, 'eventAt'),
      gameId = j['gameId'] as String?,
      season = j['season'] as int?,
      sample = j['sample'] == true,
      retracted = j['retracted'] == true,
      corrected = j['corrected'] == true,
      forecastDigest = j['forecastDigest'] as String?,
      inputReceipt = j['inputReceipt'] as String?,
      association = j['association'] as String? ?? 'unresolved',
      kind = j['kind'] as String? ?? 'report',
      model = j['model'] is Map
          ? ReportModelContext.fromJson(j['model'] as Map)
          : null,
      teams = Set.unmodifiable({
        for (final code in (j['teams'] as List? ?? const []))
          (code as String).toUpperCase(),
      }) {
    if (revision < 1 ||
        (gameId != null && season == null) ||
        !{'exact', 'league', 'unresolved'}.contains(association) ||
        !kinds.contains(kind) ||
        teams.any((code) => !RegExp(r'^[A-Z]{2,3}$').hasMatch(code))) {
      throw const FormatException('Incomplete report context.');
    }
  }

  /// What a source says a report is. A feed that does not say leaves it
  /// 'report': a headline is never sorted into a subject on its wording.
  static const kinds = {
    'report',
    'availability',
    'conditions',
    'market',
    'forecast',
    'status',
  };
  final String id, developmentId, title, summary, source, association, kind;

  /// The teams a report is about, as league codes. A personnel report that
  /// names no team is not that team's availability, whatever game it cites.
  final Set<String> teams;
  final Uri url;
  final int revision;
  final int? season;
  final String? gameId, forecastDigest, inputReceipt;
  final DateTime publishedAt, ingestedAt;
  final DateTime? eventAt;
  final bool retracted, corrected, sample;
  final ReportModelContext? model;
  bool matches(GameIdentity b) =>
      association == 'exact' && gameId == b.member.gameId && season == b.season;
  String relationship(GameIdentity? b) => sample
      ? 'Illustrative report · not a forecast input'
      : b != null &&
            matches(b) &&
            forecastDigest == b.member.digest &&
            inputReceipt?.isNotEmpty == true
      ? 'In this forecast'
      : 'Report only';
}

enum GamePhase { pregame, live, finalScore, postponed }

/// One of the feed's `finals` ("2026_01_ARI_LAC": [20, 27, "Final"]) as the
/// score record every surface reads; a malformed line is left out, never the
/// whole feed with it.
LiveScore? _kept(Object? gameId, Object? row, Object? at) {
  if (gameId is! String || row is! List || row.length < 3) return null;
  final parts = gameId.split('_');
  if (parts.length != 4) return null;
  try {
    return LiveScore.fromJson({
      'gameId': gameId,
      'season': int.parse(parts[0]),
      'away': parts[2],
      'home': parts[3],
      'awayScore': row[0],
      'homeScore': row[1],
      'phase': GamePhase.finalScore.name,
      'status': row[2],
      'source': 'ESPN',
      'url': 'https://www.espn.com/nfl/scoreboard',
      'updatedAt': at,
    });
  } catch (_) {
    return null;
  }
}

class LiveScore {
  LiveScore.fromJson(Map j)
    : gameId = _text(j, 'gameId'),
      season = j['season'] as int,
      away = _text(j, 'away'),
      home = _text(j, 'home'),
      awayScore = j['awayScore'] as int?,
      homeScore = j['homeScore'] as int?,
      phase = GamePhase.values.byName(_text(j, 'phase')),
      status = _text(j, 'status'),
      source = _text(j, 'source'),
      url = _source(j),
      updatedAt = _time(j, 'updatedAt'),
      resultDetails = j['resultDetails'] is Map
          ? Map<String, dynamic>.unmodifiable(j['resultDetails'] as Map)
          : null,
      networks = List.unmodifiable([
        for (final n in j['networks'] as List? ?? const [])
          if (n is String && n.trim().isNotEmpty) n.trim(),
      ]) {
    if (away == home ||
        season < 1900 ||
        (awayScore != null && awayScore! < 0) ||
        (homeScore != null && homeScore! < 0) ||
        ({GamePhase.live, GamePhase.finalScore}.contains(phase) &&
            (awayScore == null || homeScore == null))) {
      throw const FormatException('Invalid score record.');
    }
  }
  final String gameId, away, home, status, source;
  final int season;
  final int? awayScore, homeScore;
  final GamePhase phase;
  final DateTime updatedAt;

  /// Sourced event and period metadata; never an authorization to compare.
  final Map<String, dynamic>? resultDetails;

  /// Where the game is on: its national broadcasts as ESPN's scoreboard
  /// lists them ("Prime Video"; "ESPN", "ABC"), read by the backend when
  /// the schedule cuts over. None until ESPN lists the game.
  final List<String> networks;
  final Uri url;
  String get tally => '${awayScore ?? '—'}:${homeScore ?? '—'}';
}

ExplorerPrice _price(Map j) {
  final d = j['definition'] as Map;
  return ExplorerPrice(
    gameId: _text(j, 'gameId'),
    question: ExplorerQuestion.values.byName(_text(j, 'question')),
    american: j['american'] as int,
    source: _text(j, 'source'),
    quotedAt: _time(j, 'quotedAt'),
    forecastDigest: _text(j, 'forecastDigest'),
    definition: ExplorerMarketDefinition(
      gameId: _text(d, 'gameId'),
      outcome: _text(d, 'outcome'),
      threshold: d['threshold'] as num,
      line: d['line'] as num?,
      period: _text(d, 'period'),
      includesOvertime: d['includesOvertime'] as bool,
      settlement: _text(d, 'settlement'),
      population: _text(d, 'population'),
    ),
  );
}

enum FeedHealth { unavailable, connecting, current, delayed, offline }

/// A pulled catalog the feed can serve: its revision and its time.
typedef MarketCatalogStamp = ({
  String revision,
  DateTime asOf,
  int? propsCount,
  String? propsForecastDigest,
  DateTime? propsCountValidUntil,
});

/// One app-owned, normalized feed. Provider credentials and entity resolution
/// belong to the backend. No timer or subscription is created during build.
/// Where the live feed's snapshot (`QuantlayLiveFeedV1`) comes from, how it hears that the snapshot may have changed
/// (a hint: the feed reads again) and each game's kickoff weather: the backend in the running site
/// (`BackendFeedSource`).
abstract interface class LiveFeedSource {
  Future<Map<String, dynamic>> snapshot();
  Future<Future<void> Function()> watch(VoidCallback changed, ValueChanged<bool> connected);
  Future<Map<String, dynamic>?> weather(String gameId);
}

class LiveFeedRepository extends ChangeNotifier {
  LiveFeedRepository({
    this.source,
    this.preview = false,
    http.Client? client,
    DateTime Function()? clock,
    this.liveForecasts,
    this._liveSummarySource,
  }) : _client = client ?? http.Client(),
       clock = clock ?? DateTime.now {
    liveForecasts?.addListener(_liveEditionsChanged);
  }
  /// The snapshot's source; none and the feed holds what it is given ([accept]: previews, tests).
  final LiveFeedSource? source;
  final bool preview;
  final http.Client _client;
  final DateTime Function() clock;
  final BackendLiveSummaries? _liveSummarySource;
  final LiveForecastRepository? liveForecasts;
  FeedHealth connection = FeedHealth.unavailable;
  DateTime? lastSuccess;
  Duration freshFor = const Duration(seconds: 120);
  List<LiveReport> visible = const [];
  final Map<String, LiveReport> _pending = {};
  List<LiveScore> scores = const [];

  /// Every final this season the feed has read, per game (its `finals`, an
  /// earlier week's scoreboard kept once its games are over). [scores] stays
  /// the live scoreboard; a game in both reads its live record (GameResult).
  Map<String, LiveScore> finals = const {};
  List<ExplorerPrice> prices = const [];
  List<MarketCatalog> marketCatalogs = const [];

  /// Each game the live pipeline follows, by game (the envelope's `live`
  /// map, LIVE_CONTRACT.md): its newest state revision, phase, clock, down
  /// and where its summary is. A malformed entry is left out, never the
  /// whole feed with it.
  Map<String, LiveGameState> live = const {};
  Map<String, LiveGameState> _feedLive = const {};

  /// The independent selected live forecast may exist before the feed has
  /// a summary pointer. Reading a game schedules only its small DB pointer.
  LiveGameState? liveFor(String gameId) {
    if (!preview) liveForecasts?.want(gameId);
    return live[gameId];
  }

  void _mergeLive() {
    live = Map.unmodifiable({
      ..._feedLive,
      for (final e in liveForecasts?.editions.entries ?? const <MapEntry<String, LiveGameState>>[])
        e.key: _selectedLive(e.value, _feedLive[e.key]),
    });
  }

  LiveGameState _selectedLive(LiveGameState selected, LiveGameState? observed) {
    final latest = observed != null && observed.stateRevision > selected.stateRevision
        ? observed : selected;
    return LiveGameState(gameId: selected.gameId, stateRevision: latest.stateRevision,
      phase: latest.phase, period: latest.period, clockSeconds: latest.clockSeconds,
      possession: latest.possession, down: latest.down, toGo: latest.toGo,
      yardline100: latest.yardline100, summary: selected.summary,
      summarySha256: selected.summarySha256, summaryBytes: selected.summaryBytes,
      forecastDigest: selected.forecastDigest, editionRevision: selected.editionRevision,
      sourceKind: selected.sourceKind, engine: selected.engine,
      provisional: selected.provisional, updatedAt: selected.updatedAt);
  }

  void _liveEditionsChanged() {
    if (_disposed) return;
    _mergeLive();
    for (final entry in liveForecasts?.editions.values ?? const <LiveGameState>[]) {
      if (liveSummaries.summaryFailed(entry)) liveSummaries.retry(entry);
    }
    notifyListeners();
  }

  /// The live files the feed's `live` entries point at, read on demand
  /// (summaries, live populations, quarter reports, the final state).
  late final LiveSummaryRepository liveSummaries = LiveSummaryRepository(
    client: _client,
    summaries: _liveSummarySource ?? (source == null ? null : BackendLiveSummaries()),
  );

  /// The pulled odds the feed holds, by game and revision; each catalog is
  /// fetched on request by [catalogFor], since a week of props runs to
  /// megabytes and the envelope is polled.
  Map<String, MarketCatalogStamp> _catalogIndex = const {};
  final _catalogCache = <String, MarketCatalog>{};
  bool hasCatalog(String gameId) => _catalogIndex.containsKey(gameId);

  /// The revision of [gameId]'s catalog the envelope names; null when the
  /// feed holds none.
  String? catalogRevision(String gameId) => _catalogIndex[gameId]?.revision;

  /// Exact visible-row count for this forecast, published with the small
  /// catalog stamp. Reading it never requests the catalog or population.
  int? propsCountFor(String gameId, {required String? forecastDigest}) {
    final stamp = _catalogIndex[gameId];
    if (forecastDigest == null ||
        stamp?.propsForecastDigest != forecastDigest) {
      return null;
    }
    if (stamp?.propsCountValidUntil case final until?) {
      if (!clock().toUtc().isBefore(until)) return null;
    }
    return stamp?.propsCount;
  }

  /// Lets go of every catalog held but [gameId]'s: a phone keeps the
  /// catalog of the game whose prices are on screen, and no other.
  void keepCatalogOf(String? gameId) {
    if (_catalogCache.keys.every((id) => id == gameId)) return;
    _catalogCache.removeWhere((id, _) => id != gameId);
    _reportHeld();
  }

  /// The catalogs this feed keeps decoded, as counts for the page's gauge.
  void _reportHeld() => BootHeld.report(
    'catalogs',
    _catalogCache.isEmpty
        ? null
        : [
            for (final c in _catalogCache.values)
              'catalog ${grouped(c.offers.length)}/${grouped(c.quotes.length)}',
          ].join(' · '),
  );

  /// The week the slate is on, as the feed read it from data (the week
  /// cutover); null until a feed that serves it answers.
  WeekEntry? week;

  /// Kickoff weather the feed has taken, one reading per published game by
  /// revision: taken once on the feed's clock for every visitor, fetched on
  /// request by [weatherFor] and cached by that revision.
  Map<String, String> _weatherIndex = const {};
  final _weatherCache = <String, (String, Map<String, dynamic>)>{};
  final _weatherRequests = <String, Future<Map<String, dynamic>?>>{};

  /// The revision of the feed's reading for [gameId]; a new one means the
  /// feed has taken the weather again.
  String? weatherRevision(String gameId) => _weatherIndex[gameId];

  /// The feed's kickoff-weather reading for [gameId], as the feed serves it
  /// (QuantlayKickoffWeatherV1, bound to the game); null when the feed has
  /// none or it cannot be read.
  Future<Map<String, dynamic>?> weatherFor(String gameId) {
    final revision = _weatherIndex[gameId];
    final from = source;
    if (revision == null || from == null || _disposed) {
      return Future.value(null);
    }
    final cached = _weatherCache[gameId];
    if (cached != null && cached.$1 == revision) return Future.value(cached.$2);
    return _weatherRequests[gameId] ??= () async {
      try {
        final reading = await from.weather(gameId);
        if (_disposed || reading == null || reading['gameId'] != gameId || _weatherIndex[gameId] != revision) {
          return null;
        }
        _weatherCache[gameId] = (revision, reading);
        return reading;
      } catch (_) {
        return null;
      } finally {
        _weatherRequests.remove(gameId);
      }
    }();
  }

  /// The catalog for [gameId] the feed holds at the revision its snapshot names; none when it holds none (the backend
  /// serves no catalogs: a game's book lines come with its reading).
  Future<MarketCatalog?> catalogFor(String gameId) {
    final stamp = _catalogIndex[gameId];
    final held = _catalogCache[gameId] ??
        marketCatalogs.where((c) => c.gameId == gameId).firstOrNull;
    return Future.value(stamp == null || held == null || held.revision != stamp.revision ? null : held);
  }

  List<ForecastRun> runs = const [];
  final Set<String> _watchedForecasts = {};
  final Set<String> _completedNotices = {};
  bool watches(GameIdentity b) => _watchedForecasts.contains(b.snapshotKey);
  void watch(GameIdentity b, bool enabled) {
    if (enabled) {
      _watchedForecasts.add(b.snapshotKey);
    } else {
      _watchedForecasts.remove(b.snapshotKey);
    }
    notifyListeners();
  }

  bool claimCompletionNotice(GameIdentity b, ForecastRun run) =>
      watches(b) &&
      run.phase == ForecastRunPhase.completed &&
      _completedNotices.add(run.id);
  ForecastRun? runFor(GameIdentity b) =>
      runs.where((r) => r.matches(b)).firstOrNull;
  int get pendingCount => _pending.length;
  String get newUpdatesLabel =>
      '$pendingCount new update${pendingCount == 1 ? '' : 's'}';
  Timer? _poll;
  bool _disposed = false, _fetching = false, _started = false, _paused = false;

  /// The last snapshot accepted, as sent: the same bytes again decode,
  /// sort and announce nothing. The scores keep their identity while their
  /// own rows are unchanged, so the schedule built on them is reused.
  String? _lastBody, _scoresKey, _finalsKey;
  bool? _lastHealthy;
  FeedHealth? _announcedHealth;
  static const _interval = Duration(seconds: 30);

  /// The source's own hints: while they are connected the feed reads again when told, and its snapshot stays
  /// current however long nothing changes; while they are not, it reads again every [_interval].
  bool _hinted = false;
  Future<void> Function()? _stopWatching;

  /// Stops reading while the page is hidden; [resumePolling] reads again at once.
  void pausePolling() {
    _paused = true;
    _poll?.cancel();
    _poll = null;
  }

  void resumePolling() {
    if (!_paused) return;
    _paused = false;
    if (source == null || _disposed || !_started) return;
    refresh();
    _updateFallback();
  }

  /// Reads on a timer only while the source's hints are not connected.
  void _updateFallback() {
    _poll?.cancel();
    _poll = null;
    if (!_disposed && !_paused && !_hinted && source != null && _started) {
      _poll = Timer.periodic(_interval, (_) => refresh());
    }
  }

  FeedHealth get health =>
      connection == FeedHealth.current && !_hinted &&
          (lastSuccess == null || clock().difference(lastSuccess!) > freshFor)
      ? FeedHealth.delayed
      : connection;
  bool scoreIsLive(LiveScore s) =>
      health == FeedHealth.current &&
      s.phase == GamePhase.live &&
      clock().difference(s.updatedAt) <= freshFor;
  String get statusLabel => preview
      ? 'Sample updates · Preview'
      : switch (health) {
          FeedHealth.unavailable => 'News unavailable',
          FeedHealth.connecting => 'Connecting updates',
          FeedHealth.current => 'Updates connected',
          FeedHealth.delayed => 'Updates delayed',
          FeedHealth.offline => 'Updates offline',
        };
  List<LiveReport> forGame(GameIdentity b) =>
      visible.where((s) => s.matches(b) && !s.retracted).toList();

  /// Reports about the two teams of [b]: this game's own reports, plus any
  /// report that names one of the sides. A league item about neither side
  /// never appears, and a kind is never inferred from a headline — a source
  /// says what its report is. This is the same feed as [forGame], read
  /// through a wider window than one game.
  List<LiveReport> forTeams(GameIdentity b) {
    final sides = {b.awayCode.toUpperCase(), b.homeCode.toUpperCase()};
    return visible
        .where(
          (s) =>
              !s.retracted &&
              (s.matches(b) || s.teams.intersection(sides).isNotEmpty),
        )
        .toList();
  }

  LiveReport latestRevision(LiveReport report) =>
      [...visible, ..._pending.values]
          .where((s) => s.id == report.id)
          .fold(report, (a, b) => b.revision > a.revision ? b : a);
  ExplorerPrice? matchingPrice(ExplorerBundle b, ExplorerQuestion q) =>
      prices.where((p) => p.matches(b, q)).firstOrNull;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    final from = source;
    if (from == null || _disposed) return;
    connection = FeedHealth.connecting;
    notifyListeners();
    await refresh();
    if (_disposed) return;
    try {
      final stop = await from.watch(
        () { if (!_disposed && !_paused) refresh(); },
        (connected) {
          if (_disposed) return;
          _hinted = connected;
          _updateFallback();
          notifyListeners();
        },
      );
      if (_disposed) {
        await stop();
      } else {
        _stopWatching = stop;
      }
    } catch (_) {
      _hinted = false;
    }
    _updateFallback();
  }

  Future<void> refresh() async {
    liveForecasts?.refreshDisconnected();
    final from = source;
    if (from == null || _fetching || _disposed) return;
    _fetching = true;
    try {
      final data = await from.snapshot().timeout(const Duration(seconds: 20));
      if (_disposed) return;
      final body = jsonEncode({...data, 'lastSuccessAt': null});
      if (body == _lastBody && _lastHealthy != null) {
        // The same snapshot again: only a change of health is announced.
        connection = _lastHealthy! ? FeedHealth.current : FeedHealth.delayed;
        final now = health;
        if (now != _announcedHealth) {
          _announcedHealth = now;
          notifyListeners();
        }
        return;
      }
      accept(data);
      _lastBody = body;
    } catch (_) {
      if (!_disposed) {
        connection = FeedHealth.offline;
        _announcedHealth = FeedHealth.offline;
        notifyListeners(); // Never relabel a failed attempt as successful content.
      }
    } finally {
      _fetching = false;
    }
  }

  /// The source sends a complete current snapshot. News arrivals wait for
  /// acknowledgement; score values update in place without reordering the strip.
  void accept(Map data) {
    if (data['object'] != 'QuantlayLiveFeedV1') {
      throw const FormatException('Unknown live feed contract.');
    }
    if (data['freshForSeconds'] is! int || data['healthy'] is! bool) {
      throw const FormatException('Missing feed freshness or health.');
    }
    final incomingFreshness = Duration(
      seconds: (data['freshForSeconds'] as int).clamp(30, 300),
    );
    final success = _time(data, 'lastSuccessAt');
    if (success.isAfter(clock().add(const Duration(minutes: 5)))) {
      throw const FormatException('Future content timestamp.');
    }
    if (lastSuccess != null && success.isBefore(lastSuccess!)) return;
    final reports = (data['reports'] as List)
        .map((j) => LiveReport.fromJson(j as Map))
        .toList();
    final incomingScores = (data['scores'] as List)
        .map((j) => LiveScore.fromJson(j as Map))
        .toList();
    final incomingPrices = (data['prices'] as List)
        .map((j) => _price(j as Map))
        .toList();
    final incomingRuns = (data['runs'] as List? ?? const [])
        .map((j) => ForecastRun.fromJson(j as Map))
        .toList();
    if (incomingRuns.any((r) => r.updatedAt.isAfter(success)) ||
        incomingRuns
                .map((r) => '${r.gameId}:${r.forecastDigest}')
                .toSet()
                .length !=
            incomingRuns.length) {
      throw const FormatException(
        'Inconsistent forecast run identity or time.',
      );
    }
    final catalogs = (data['marketCatalogs'] as List? ?? const [])
        .map((j) => MarketCatalog.fromJson(j as Map<String, dynamic>))
        .toList();
    final weather = <String, String>{
      for (final j in (data['weatherIndex'] as List? ?? const []))
        if (j is Map && j['gameId'] is String && j['revision'] is String)
          j['gameId'] as String: j['revision'] as String,
    };
    final index = <String, MarketCatalogStamp>{
      for (final j in (data['marketCatalogIndex'] as List? ?? const []))
        if (j is Map && j['gameId'] is String && j['revision'] is String)
          j['gameId'] as String: (
            revision: j['revision'] as String,
            asOf: _time(j, 'asOf'),
            propsCount:
                j['propsCount'] is int &&
                    j['propsCount'] >= 0 &&
                    j['propsForecastDigest'] is String &&
                    RegExp(r'^[a-f0-9]{64}$')
                        .hasMatch(j['propsForecastDigest']) &&
                    (j['propsCountValidUntil'] == null ||
                        (j['propsCountValidUntil'] is String &&
                            DateTime.tryParse(j['propsCountValidUntil']) !=
                                null))
                ? j['propsCount'] as int
                : null,
            propsForecastDigest: j['propsForecastDigest'] is String
                ? j['propsForecastDigest'] as String
                : null,
            propsCountValidUntil: j['propsCountValidUntil'] is String
                ? DateTime.tryParse(j['propsCountValidUntil'])?.toUtc()
                : null,
          ),
    };
    if (catalogs.map((c) => c.gameId).toSet().length != catalogs.length ||
        catalogs.any((c) => c.asOf.isAfter(success))) {
      throw const FormatException(
        'Inconsistent market catalog identity or timestamp.',
      );
    }
    if (incomingScores.map((s) => s.gameId).toSet().length !=
            incomingScores.length ||
        incomingScores.any((s) => s.updatedAt.isAfter(success)) ||
        reports.any((s) => s.ingestedAt.isAfter(success)) ||
        incomingPrices.any((p) => p.quotedAt!.isAfter(success))) {
      throw const FormatException('Inconsistent feed time or identity.');
    }
    final first = lastSuccess == null && visible.isEmpty;
    final current = [...visible];
    final sorted = [...reports]
      ..sort((a, b) => b.revision.compareTo(a.revision));
    final developments = <String>{};
    for (final report in sorted) {
      if (!developments.add(report.developmentId)) continue;
      final index = current.indexWhere(
        (s) => s.id == report.id || s.developmentId == report.developmentId,
      );
      final queued = _pending[report.developmentId];
      if (index >= 0) {
        if (report.revision > current[index].revision) current[index] = report;
      } else if (first) {
        current.add(report);
      } else if (queued == null || report.revision > queued.revision) {
        _pending[report.developmentId] = report;
      }
    }
    if (first) current.sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
    visible = List.unmodifiable(current);
    final scoresKey = jsonEncode(data['scores']);
    if (scoresKey != _scoresKey) {
      _scoresKey = scoresKey;
      final order = {for (final (i, s) in scores.indexed) s.gameId: i};
      incomingScores.sort(
        (a, b) => (order[a.gameId] ?? 9999).compareTo(order[b.gameId] ?? 9999),
      );
      scores = List.unmodifiable(incomingScores);
    }
    final finalsKey = jsonEncode(data['finals']);
    if (finalsKey != _finalsKey) {
      _finalsKey = finalsKey;
      finals = Map.unmodifiable({
        for (final e in (data['finals'] as Map? ?? const {}).entries)
          '${e.key}': ?_kept(e.key, e.value, data['lastSuccessAt']),
      });
    }
    incomingPrices.sort((a, b) => b.quotedAt!.compareTo(a.quotedAt!));
    prices = List.unmodifiable(incomingPrices);
    marketCatalogs = List.unmodifiable(catalogs);
    _catalogIndex = Map.unmodifiable(index);
    _weatherIndex = Map.unmodifiable(weather);
    _weatherCache.removeWhere((id, held) => weather[id] != held.$1);
    runs = List.unmodifiable(incomingRuns);
    _feedLive = Map.unmodifiable({
      if (data['live'] case final Map map)
        for (final e in map.entries)
          '${e.key}': ?LiveGameState.tryParse(e.key, e.value),
    });
    _mergeLive();
    week = WeekEntry.tryParse(data['week']);
    lastSuccess = success;
    freshFor = incomingFreshness;
    _lastHealthy = data['healthy'] == true;
    connection = _lastHealthy! ? FeedHealth.current : FeedHealth.delayed;
    _announcedHealth = health;
    notifyListeners();
  }

  void revealUpdates() {
    if (_pending.isEmpty) return;
    final next = [..._pending.values]
      ..sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
    visible = List.unmodifiable([...next, ...visible]);
    _pending.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _poll?.cancel();
    final stop = _stopWatching;
    if (stop != null) unawaited(stop().catchError((Object _) {}));
    liveSummaries.dispose();
    liveForecasts?.removeListener(_liveEditionsChanged);
    liveForecasts?.dispose();
    _client.close();
    BootHeld.report('catalogs', null);
    super.dispose();
  }
}

class QuantlayLiveScope extends InheritedNotifier<LiveFeedRepository> {
  const QuantlayLiveScope({
    super.key,
    required LiveFeedRepository repository,
    required super.child,
  }) : super(notifier: repository);
  static LiveFeedRepository? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<QuantlayLiveScope>()?.notifier;
}

/// A moment on the reader's clock: their own American zone, the nearest one
/// to it, or Eastern (see [GameClock.reader]), as every kickoff is told.
DateTime _onReaderClock(DateTime value) =>
    GameClock.inZone(value, GameClock.reader.name);

/// A time on the reader's clock: "4:58 PM".
String localClock(DateTime value) => GameClock.timeLabel(_onReaderClock(value));

/// The reader's zone, short: "ET".
String localZone(DateTime value) => GameClock.reader.label;

/// The reader's calendar date: "22 Sep 2026".
String localDate(DateTime value) {
  final t = _onReaderClock(value);
  return snapshotDate(DateTime.utc(t.year, t.month, t.day));
}

/// "4:58 PM ET".
String localStamp(DateTime value) => '${localClock(value)} ${localZone(value)}';

/// A source's moment, dated, on the reader's clock: "22 Sep 2026 · 4:58 PM
/// ET".
String feedTime(DateTime value) => readerStamp(value);
