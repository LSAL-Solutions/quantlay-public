import '../loading/saved_asset_bundle.dart';
import '../../platform/preferences_service.dart';
import '../../platform/performance_trace.dart';
import '../../platform/boot_trail.dart';

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

import '../calculations/forecast_calculator.dart' show compactMemoryBudget;
import '../reading/game_reading.dart' show GameReading;
import 'explorer_bundle.dart';
import 'score_distribution.dart';
import '../state/state_words.dart';
import '../../platform/main_thread_decode.dart';

/// The current reading's identity is separate from a saved trajectory digest.
/// A marginal forecast does not become a population by sharing a game ID.
class MarginalForecastSource {
  const MarginalForecastSource(this.predictionId, this.horizon);
  final String predictionId, horizon;
}

/// Where each game's current forecast is named: the backend's current pregame forecasts in the running site.
typedef MarginalSources = Future<MarginalForecastSource?> Function(String gameId);

/// The season's games: the backend's in the running site.
typedef ScheduleSource = Future<List<ScheduleGame>> Function();

class ExplorerRepository {
  ExplorerRepository({
    AssetBundle? assets,
    this.preferences = const LocalPreferencesService(),
    this.marginalSources,
    this.scheduleSource,
  }) : assets = assets ?? SavedAssetBundle.of(rootBundle);
  final AssetBundle assets;
  final PreferencesService preferences;

  /// Each game's current forecast from the backend; none, and the bundle's reading index names them (tests,
  /// offline fixtures).
  final MarginalSources? marginalSources;

  /// The season's games from the backend; none, and the bundle's schedule (tests, offline fixtures).
  final ScheduleSource? scheduleSource;

  /// All chart instances using this saved catalog share the reader's scale
  /// preference, including navigation between the week and game pages.
  final sharedScoreScale = ValueNotifier<bool>(false);
  late final mechanicalView = ValueNotifier<String>(
    preferences.read('quantlay.mechanical-view') ?? 'shape',
  );
  void setMechanicalView(String view) {
    mechanicalView.value = view;
    preferences.write('quantlay.mechanical-view', view);
  }

  int dataRevision = 0;
  void invalidatePublication() {
    dataRevision++;
    _catalog = null;
    _schedule = null;
    _forecastSources = null;
    _weekDomains.clear();
  }

  Future<Map<String, MarginalForecastSource>>? _forecastSources;

  /// Inspect the small reading index before fetching any old population.
  /// Only an absent packaged index means a legacy-only archive. A malformed
  /// or unreachable published index fails closed instead of mixing sources.
  Future<MarginalForecastSource?> marginalSource(String gameId) async {
    if (marginalSources case final sources?) return sources(gameId);
    final read = _forecastSources ??= _readForecastSources();
    try { return (await read)[gameId]; }
    catch (_) {
      if (identical(_forecastSources, read)) _forecastSources = null;
      rethrow;
    }
  }

  Future<Map<String, MarginalForecastSource>> _readForecastSources() async {
    final String source;
    try {
      source = await assets.loadString('assets/reading/index.json');
    } on FlutterError {
      return const {};
    }
    final index = decodeJson(source, what: 'The reading index');
    if (index is! Map || index['object'] != 'QuantlayGameReadingIndexV1' ||
        index['games'] is! List) {
      throw const FormatException('Unknown reading index.');
    }
    final result = <String, MarginalForecastSource>{};
    final seen = <String>{};
    for (final raw in index['games'] as List) {
      if (raw is! Map || raw['gameId'] is! String ||
          !seen.add(raw['gameId'] as String)) {
        throw const FormatException('Invalid reading identity.');
      }
      if (raw['object'] != 'QuantlayGameForecastV2' &&
          raw['sourceKind'] != 'tensorlens_marginal') {
        continue;
      }
      final id = raw['gameId'] as String;
      final digest = raw['forecastDigest'];
      final horizon = raw['horizon'];
      if (raw['object'] != 'QuantlayGameForecastV2' ||
          raw['sourceKind'] != 'tensorlens_marginal' ||
          digest is! String || !RegExp(r'^[a-f0-9]{64}$').hasMatch(digest) ||
          !GameReading.marginalHorizons.contains(horizon) ||
          raw['path'] != '$id.json') {
        throw const FormatException('Invalid marginal forecast source.');
      }
      result[id] = MarginalForecastSource(digest, horizon as String);
    }
    return Map.unmodifiable(result);
  }

  Future<List<ExplorerMember>>? _catalog;
  final _cache = <String, Future<ExplorerBundle>>{};
  Future<List<ExplorerMember>> catalog() => _catalog ??= _readCatalog();
  Future<List<ExplorerMember>> _readCatalog() async {
    final String source;
    try {
      source = await assets.loadString('assets/explorer/index.json');
    } catch (_) {
      // No saved populations in this build (the web answers a missing asset as a failed load): the season is its
      // schedule alone.
      return const [];
    }
    try {
      final j = decodeJson(source) as Map<String, dynamic>;
      if (j['object'] != 'QuantlayExplorerIndexV1') {
        throw const FormatException('Unknown game catalog.');
      }
      final members = (j['games'] as List)
          .map((v) => ExplorerMember.fromJson(v as Map<String, dynamic>))
          .toList();
      if (members.isEmpty ||
          members.map((m) => m.gameId).toSet().length != members.length) {
        throw const FormatException('The game catalog is incomplete.');
      }
      return List.unmodifiable(members);
    } catch (_) {
      _catalog = null;
      rethrow;
    }
  }

  Future<List<ScheduleGame>>? _schedule;

  /// The season's schedule from its canonical export, kept beside the
  /// catalog. A missing or malformed schedule is an empty season, never a
  /// refusal: the catalog alone still makes a calendar.
  Future<List<ScheduleGame>> schedule() => _schedule ??= _readSchedule();
  Future<List<ScheduleGame>> _readSchedule() async {
    if (scheduleSource case final source?) {
      try {
        final games = await source();
        GameLines.rememberKickoffs({for (final g in games) g.gameId: g.kickoff});
        return List.unmodifiable(games);
      } catch (_) {
        _schedule = null;
        return const [];
      }
    }
    try {
      // Read as bytes, not a string an asset cache would keep beside the
      // games decoded from it.
      final bytes = await assets.load('assets/explorer/schedule.json');
      final j = decodeJson(
        utf8.decode(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        ),
      ) as Map<String, dynamic>;
      if (j['object'] != 'QuantlayScheduleV1') return const [];
      final games = (j['games'] as List)
          .map((v) => ScheduleGame.fromJson(v as Map<String, dynamic>))
          .toList();
      if (games.map((g) => g.gameId).toSet().length != games.length) {
        return const [];
      }
      bootTrail(
        'schedule: ${grouped(bytes.lengthInBytes)} bytes -> '
        '${grouped(games.length)} games',
      );
      // The line resolver admits a book's line only from a quote taken
      // before its game's kickoff.
      GameLines.rememberKickoffs({for (final g in games) g.gameId: g.kickoff});
      return List.unmodifiable(games);
    } catch (_) {
      return const [];
    }
  }

  final _weekDomains = <String, Future<Map<ExplorerMetric, (int, int)>>>{};

  /// One fixed axis for the actual saved-week population. Loaded only when the
  /// reader asks to compare games, and cached with this repository's catalog.
  Future<Map<ExplorerMetric, (int, int)>> coreDomainsForWeek(ExplorerBundle b) {
    final key = '${b.season}:${b.week}';
    return _weekDomains.putIfAbsent(key, () async {
      try {
        final members = (await catalog()).where(
          (m) => m.season == b.season && m.week == b.week,
        );
        final games = await Future.wait(members.map((m) => load(m.gameId)));
        if (games.isEmpty) throw const FormatException('No saved week.');
        return {
          for (final metric in ExplorerMetric.values)
            metric: (
              games
                  .map(
                    (g) => ScoreDistribution(g.distributions[metric]!).coreLow!,
                  )
                  .reduce((a, b) => a < b ? a : b),
              games
                  .map(
                    (g) =>
                        ScoreDistribution(g.distributions[metric]!).coreHigh!,
                  )
                  .reduce((a, b) => a > b ? a : b),
            ),
        };
      } catch (_) {
        _weekDomains.remove(key);
        rethrow;
      }
    });
  }

  /// What [read] takes from [member]'s saved game, without keeping the game:
  /// the bundle this repository holds when it holds one, else one decoded
  /// for [read] and let go. A surface that reads every final's saved
  /// forecast for a few numbers never holds the week's saved games.
  Future<T> peek<T>(
    ExplorerMember member,
    T Function(ExplorerBundle) read,
  ) async {
    if (await marginalSource(member.gameId) != null) {
      throw const FormatException('The current forecast has no saved paths.');
    }
    final held = _cache[member.digest];
    if (held != null) return read(await held);
    final bytes = await assets.load('assets/explorer/${member.file}');
    return read(
      ExplorerBundle.decode(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        member,
      ),
    );
  }

  Future<ExplorerBundle> load(String gameId, {String? expectedDigest}) async {
    final current = await marginalSource(gameId);
    if (current != null &&
        (expectedDigest == null || expectedDigest == current.predictionId)) {
      throw const FormatException('The current forecast has no saved paths.');
    }
    // An explicitly requested archived digest remains independently readable.
    final members = await catalog();
    final available = members.where((m) => m.gameId == gameId);
    if (available.isEmpty) {
      // Neither saved nor published here: no paths, and none coming.
      throw const FormatException(PathWords.unavailable);
    }
    final member = available.single;
    if (expectedDigest != null && expectedDigest != member.digest) {
      throw const FormatException(
        'That saved version was not found. It has not been replaced with another run.',
      );
    }
    // The most recent read last, so a phone lets the oldest go first.
    final held = _cache.remove(member.digest);
    if (held != null) return _cache[member.digest] = held;
    final read = _cache[member.digest] = () async {
      try {
        final bytes = await traceAsync(
          'explorer.read',
          () => assets.load('assets/explorer/${member.file}'),
          identity: member.gameId,
        );
        return traceSync<ExplorerBundle>(
          'explorer.decode',
          () => ExplorerBundle.decode(
            bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
            member,
          ),
          identity: member.gameId,
          bytes: bytes.lengthInBytes,
        );
      } catch (_) {
        _cache.remove(member.digest);
        rethrow;
      }
    }();
    // A phone keeps the few saved games it read last; any other is held
    // only by a page that shows it ([compactMemoryBudget]).
    while (compactMemoryBudget && _cache.length > phoneKept) {
      _cache.remove(_cache.keys.first);
    }
    return read;
  }

  /// The saved games a phone keeps read beyond those a page holds.
  static const phoneKept = 4;
}
