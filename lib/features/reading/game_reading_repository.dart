import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../platform/main_thread_decode.dart';
import 'game_reading.dart';

bool _sameJson(Object? a, Object? b) {
  if (a is Map && b is Map) {
    return a.length == b.length && a.keys.every((k) => b.containsKey(k) && _sameJson(a[k], b[k]));
  }
  if (a is List && b is List) {
    return a.length == b.length && List.generate(a.length, (i) => i).every((i) => _sameJson(a[i], b[i]));
  }
  return a == b;
}

/// No reading is published for this game yet: its screens wait.
class ReadingNotPublished implements Exception {
  const ReadingNotPublished(this.gameId);
  final String gameId;
  @override
  String toString() => 'No reading is published for $gameId yet.';
}

/// A reading is published, but beside another forecast than the one the
/// page shows: the page waits for the next reading rather than mixing runs.
class ReadingNotCurrent implements Exception {
  const ReadingNotCurrent(this.gameId);
  final String gameId;
  @override
  String toString() => 'The reading for $gameId belongs to another forecast.';
}

/// One published line of the week, as the week's finder lists it: its
/// game, the game's matchup and the prop.
@immutable
class WeekLine {
  const WeekLine({
    required this.gameId,
    required this.matchup,
    required this.prop,
  });
  final String gameId, matchup;
  final ReadingProp prop;
}

/// Where the page's game readings come from: the backend in the running site (`BackendGameReadings`), or a bundle
/// of saved readings for tests and offline fixtures ([BundledGameReadings]). A reading is the game's current pregame
/// forecast, read as its summary first; its player rows ([loadProps]) only when a page shows them.
abstract interface class GameReadingRepository {
  /// The bundled readings in [assets] (tests, offline fixtures).
  factory GameReadingRepository({required AssetBundle assets}) = BundledGameReadings;

  /// Drops what was read: the week moved on, or a forecast was published.
  void invalidate();

  /// A complete badge count without loading player rows; none unless the reading is of [forecastDigest].
  Future<int?> propCount(String gameId, {String? forecastDigest});

  /// Every line of the newest week's readings, for the week's finder.
  Future<List<WeekLine>> weekLines();

  /// [gameId]'s reading read for a moment and not kept.
  Future<GameReading> peek(String gameId);

  /// The reading for [gameId]. With [forecastDigest], a reading of another forecast is refused
  /// ([ReadingNotCurrent]); none published is [ReadingNotPublished].
  Future<GameReading> load(String gameId, {String? forecastDigest, bool retry = false});

  /// [reading] with its player rows.
  Future<GameReading> loadProps(GameReading reading);

  /// The games with a published reading.
  Future<Set<String>> published();

  /// Every game with a published reading and its week.
  Future<List<({String gameId, int week})>> rows();
}

/// Saved readings in a bundle (`assets/reading/index.json` → `assets/reading/<gameId>.json`), checked against the
/// index's digest: the tests' and offline fixtures' readings. A reading is small (about 160 KB for a full slate of
/// props with their alternate lines), so it parses on the main thread within the phone's 512 KB limit; a phone
/// keeps two, a desktop six.
class BundledGameReadings implements GameReadingRepository {
  BundledGameReadings({required this.assets});
  final AssetBundle assets;

  Future<Map<String, Map<String, dynamic>>>? _index;
  final _readings = <String, Future<GameReading>>{};
  final _props = <String, Future<GameReading>>{};

  static int get _kept => MainThreadDecode.limited ? 2 : 6;

  /// Drops what was read: the published week moved on.
  @override
  void invalidate() {
    _index = null;
    _readings.clear();
    _props.clear();
    _lines = null;
  }

  Future<List<WeekLine>>? _lines;

  /// A complete badge count from the small index, without loading player
  /// forecasts, book catalogs or saved populations. Identity is mandatory.
  @override
  Future<int?> propCount(String gameId, {String? forecastDigest}) async {
    final index = await (_index ??= _readIndex());
    final row = index[gameId];
    if (row == null || forecastDigest == null ||
        row['forecastDigest'] != forecastDigest) {
      return null;
    }
    final value = row['propsCount'];
    if (value == null) return null;
    if (value is! int || value < 0 || value > 100000) {
      throw const FormatException('Invalid forecast prop count.');
    }
    return value;
  }

  /// Every published line of the newest week, for the week's finder: read
  /// one game at a time and kept only as its props, never as readings (a
  /// phone keeps two), so opening the finder never pushes out the page's
  /// own game.
  @override
  Future<List<WeekLine>> weekLines() => _lines ??= () async {
    final ids = (await rows()).toList();
    if (ids.isEmpty) return const <WeekLine>[];
    final newest = ids.map((r) => r.gameId.substring(0, 7)).reduce(
      (a, b) => a.compareTo(b) >= 0 ? a : b,
    );
    final lines = <WeekLine>[];
    for (final row in ids) {
      if (!row.gameId.startsWith(newest)) continue;
      try {
        final r = await loadProps(await _load(row.gameId, null));
        lines.addAll([
          for (final p in r.props)
            WeekLine(gameId: r.gameId, matchup: '${r.away} @ ${r.home}', prop: p),
        ]);
      } catch (_) {
        // A game whose reading cannot be read offers no lines.
      }
    }
    return lines;
  }();

  /// [gameId]'s reading read for a moment and not kept, as the week's
  /// finder reads its lines: the week page takes a game's few figures from
  /// it and lets it go, so a phone's two kept readings stay the page's.
  @override
  Future<GameReading> peek(String gameId) => _load(gameId, null);

  /// The reading for [gameId]. With [forecastDigest], a reading built
  /// beside another forecast is refused ([ReadingNotCurrent]).
  @override
  Future<GameReading> load(
    String gameId, {
    String? forecastDigest,
    bool retry = false,
  }) {
    final key = '$gameId|${forecastDigest ?? ''}';
    if (retry) {
      _index = null;
      _readings.remove(key);
    }
    final hit = _readings.remove(key);
    if (hit != null) {
      // Most recently wanted last: the oldest is the one let go.
      _readings[key] = hit;
      return hit;
    }
    final read = _load(gameId, forecastDigest);
    _readings[key] = read;
    while (_readings.length > _kept) {
      _readings.remove(_readings.keys.first);
    }
    // A failed read is not kept: the next ask reads again.
    read.then<void>(
      (_) {},
      onError: (Object error) {
        if (identical(_readings[key], read)) _readings.remove(key);
      },
    );
    return read;
  }

  /// The full player rows are a separate bounded, immutable asset. Only an
  /// explicit Props/Players/finder request enters this path.
  @override
  Future<GameReading> loadProps(GameReading reading) {
    final ref = reading.propsRef;
    if (ref == null) return Future.value(reading);
    final file = ref.file;
    if (file == null) return Future.error(const FormatException('Bundled props name no saved file.'));
    final key = '${reading.gameId}|${ref.forecastDigest}|${ref.horizon}|${ref.key}';
    final existing = _props[key];
    if (existing != null) return existing;
    final future = () async {
      final data = await assets.load('assets/reading/${file.path}');
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      if (bytes.length != file.bytes || sha256.convert(bytes).toString() != file.sha256) {
        throw const FormatException('Forecast props source changed.');
      }
      final json = decodeJson(utf8.decode(bytes), what: 'Forecast props');
      final full = GameReading.decode(Map<String, dynamic>.from(json as Map), gameId: reading.gameId);
      if (!full.isMarginal || !full.propsLoaded || full.forecastDigest != ref.forecastDigest ||
          full.horizon != ref.horizon || full.propsCount != ref.propsCount ||
          full.props.length != ref.propsCount ||
          !_sameJson(full.forecastMetadata, reading.forecastMetadata)) {
        throw const FormatException('Forecast props belong to another prediction.');
      }
      return full;
    }();
    _props[key] = future;
    while (_props.length > _kept) { _props.remove(_props.keys.first); }
    future.then<void>((_) {}, onError: (Object _) {
      if (identical(_props[key], future)) _props.remove(key);
    });
    return future;
  }

  /// The games with a published reading: which games a page can feature
  /// before it reads one. Nothing published reads as none.
  @override
  Future<Set<String>> published() async {
    try {
      return (await (_index ??= _readIndex())).keys.toSet();
    } on FlutterError {
      _index = null;
      return const {};
    }
  }

  /// Every game with a published reading and its week: how a page reaches a
  /// game once its week has moved on.
  @override
  Future<List<({String gameId, int week})>> rows() async {
    try {
      final index = await (_index ??= _readIndex());
      return [
        for (final row in index.values)
          (gameId: '${row['gameId']}', week: (row['week'] as num).toInt()),
      ];
    } on FlutterError {
      _index = null;
      return const [];
    }
  }

  Future<Map<String, Map<String, dynamic>>> _readIndex() async {
    final source = await assets.loadString('assets/reading/index.json');
    final index = decodeJson(source, what: 'The reading index');
    if (index is! Map || index['object'] != 'QuantlayGameReadingIndexV1') {
      throw const FormatException('Unknown reading index.');
    }
    return {
      for (final row in index['games'] as List)
        '${(row as Map)['gameId']}': Map<String, dynamic>.from(row),
    };
  }

  Future<GameReading> _load(String gameId, String? forecastDigest) async {
    final Map<String, Map<String, dynamic>> index;
    try {
      index = await (_index ??= _readIndex());
    } on FlutterError {
      // The index is not in this build or this week: nothing is published.
      _index = null;
      throw ReadingNotPublished(gameId);
    }
    final row = index[gameId];
    if (row == null) throw ReadingNotPublished(gameId);
    if (row['path'] != '$gameId.json') {
      throw const FormatException('Unknown reading source.');
    }
    if (forecastDigest != null &&
        row['forecastDigest'] != null &&
        row['forecastDigest'] != forecastDigest) {
      throw ReadingNotCurrent(gameId);
    }
    final data = await assets.load('assets/reading/$gameId.json');
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    if ((row['bytes'] != null && row['bytes'] != bytes.length) ||
        sha256.convert(bytes).toString() != row['sha256']) {
      throw const FormatException('Reading source changed.');
    }
    final body = decodeJson(utf8.decode(bytes), what: 'A game reading');
    final reading = GameReading.decode(
      Map<String, dynamic>.from(body as Map),
      gameId: gameId,
    );
    if ((row['forecastDigest'] != null && row['forecastDigest'] != reading.forecastDigest) ||
        (forecastDigest != null && forecastDigest != reading.forecastDigest)) {
      throw ReadingNotCurrent(gameId);
    }
    if (row['propsCount'] != null && row['propsCount'] != reading.propsCount) {
      throw const FormatException('Forecast prop count changed.');
    }
    if (reading.isMarginal &&
        (row['object'] != GameReading.marginalObject ||
         row['sourceKind'] != 'tensorlens_marginal' ||
         row['horizon'] != reading.horizon)) {
      throw const FormatException('Marginal forecast source changed.');
    }
    if (!reading.isMarginal &&
        (row['object'] == GameReading.marginalObject ||
         row['sourceKind'] == 'tensorlens_marginal')) {
      throw const FormatException('Forecast kind changed.');
    }
    return reading;
  }
}
