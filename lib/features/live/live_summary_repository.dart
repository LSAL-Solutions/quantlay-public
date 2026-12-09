import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../calculations/forecast_calculator.dart' show compactMemoryBudget;
import '../explorer/explorer_bundle.dart' show grouped;
import '../../platform/boot_diagnostics.dart';
import '../../platform/boot_trail.dart';
import '../../platform/main_thread_decode.dart';
import '../../backend/backend_live.dart';
import 'live_game.dart';
import 'live_population.dart';
import 'live_readouts.dart';
import '../../platform/quantlay_config.dart';

typedef LiveBytes = Future<Uint8List> Function(String path, {required int maxBytes});

/// The live files a game page and the saved picks read, on demand, from the
/// site's `/live/` folder (LIVE_CONTRACT.md): each game's summary at the
/// feed's newest state revision, its live population when a pick or a
/// ticket must be counted on the paths, the Desk's quarter reports and the
/// final state's box score.
///
/// The phone-memory pattern: what is on screen is read, one population at a
/// time on a phone; summaries are small and a few are kept, a phone keeps
/// one population ([compactMemoryBudget]), a desktop two; the counts a
/// population gave are kept as numbers once it is let go; every JSON parse
/// goes through the phone's main-thread limit ([decodeJson]); every read is
/// a count on the boot trail. Nothing is requested during build: a `want…`
/// only schedules a read, and a read that lands notifies.
class LiveSummaryRepository extends ChangeNotifier {
  LiveSummaryRepository({http.Client? client, this.root, this.read, this.summaries})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  /// The backend's live summaries: a summary a live forecast's entry names ([liveSummaryForecast]) is built from its
  /// rows, never read as a file.
  final BackendLiveSummaries? summaries;
  final http.Client _client;
  final bool _ownsClient;
  final LiveBytes? read;

  /// The site the `/live/` paths resolve against; the page's own origin by
  /// default, where the phone lane, the dev server and production serve
  /// them.
  final Uri? root;
  bool _disposed = false;

  Uri _at(String path) => (root ?? QuantlayConfig.origin).resolve(path);

  static int get _summariesKept => compactMemoryBudget ? 4 : 8;
  static int get _populationsKept => compactMemoryBudget ? 1 : 2;

  // Summaries -----------------------------------------------------------

  final _summaries = <String, LiveSummary>{};
  final _summaryAsked = <String, String>{};
  final _summaryFailed = <String, String>{};
  final _summarySources = <String, String>{};

  /// The newest summary held for [gameId]: the feed's revision once it has
  /// been read, the one before it meanwhile, so the numbers never blank.
  LiveSummary? summaryOf(String gameId) => _summaries[gameId];

  /// The revision [entry]'s published summary is for: its own, from the
  /// file name, which trails the observed state between reruns.
  static int _summaryRev(LiveGameState entry) =>
      entry.summaryRevision ?? entry.stateRevision;

  /// Whether the summary [entry] points at could not be read.
  bool summaryFailed(LiveGameState entry) =>
      _summaryFailed[entry.gameId] == entry.summaryIdentity;

  /// A successful database rejoin may retry a transiently failed body once;
  /// rebuilds alone never start a request loop.
  void retry(LiveGameState entry) {
    if (!summaryFailed(entry)) return;
    _summaryAsked.remove(entry.gameId);
    _summaryFailed.remove(entry.gameId);
    want(entry);
  }

  /// Reads [entry]'s summary unless it is held or on its way. The feed's
  /// revision moving on (every 30 s poll) asks again.
  void want(LiveGameState entry) {
    final path = entry.summary;
    if (_disposed || path == null) return;
    final held = _summaries[entry.gameId];
    if (held != null && _summarySources[entry.gameId] == entry.summaryIdentity) {
      _summaries
        ..remove(entry.gameId)
        ..[entry.gameId] = held;
      return;
    }
    if (_summaryAsked[entry.gameId] == entry.summaryIdentity) return;
    _summaryAsked[entry.gameId] = entry.summaryIdentity;
    // Never during build: the read (and its notice) begins after the frame.
    scheduleMicrotask(() => unawaited(_readSummary(entry, path)));
  }

  Future<void> _readSummary(LiveGameState entry, String path) async {
    if (summaries != null && liveSummaryForecast(path) != null) return _buildSummary(entry, summaries!);
    final id = entry.gameId, rev = _summaryRev(entry);
    try {
      final limit = MainThreadDecode.budget(2 * 1024 * 1024);
      if (entry.summaryBytes != null && entry.summaryBytes! > limit) {
        throw MainThreadDecodeRefused('Live summary', entry.summaryBytes!);
      }
      final bytes = await _get(
        path,
        limit,
        'live summary $id r$rev',
      );
      if (_disposed || bytes == null) {
        if (bytes == null) _summaryFailed[id] = entry.summaryIdentity;
        return;
      }
      if ((entry.summaryBytes != null && bytes.length != entry.summaryBytes) ||
          (entry.summarySha256 != null && await sliceDigest(bytes) != entry.summarySha256)) {
        throw const FormatException('Live summary differs from its selected edition.');
      }
      final summary = LiveSummary.decode(
        decodeJson(utf8.decode(bytes), what: 'live summary $id') as Map,
        gameId: id,
        stateRevision: rev,
      );
      if ((entry.forecastDigest != null && summary.forecastDigest != entry.forecastDigest) ||
          (entry.sourceKind != null && summary.sourceKind != entry.sourceKind)) {
        throw const FormatException('Live summary names another selected forecast.');
      }
      bootTrail(
        'live summary $id r$rev: ${grouped(bytes.length)} bytes -> '
        '${grouped(summary.props.length)} props · '
        '${grouped(summary.history.length)} reruns · '
        '${summary.engine.name} ${summary.engine.paths ?? '?'} paths',
      );
      if (_summaryAsked[id] != entry.summaryIdentity) return;
      _summaries.remove(id);
      while (_summaries.length >= _summariesKept) {
        final oldest = _summaries.keys.first;
        _summaries.remove(oldest);
        _summarySources.remove(oldest);
      }
      _summaries[id] = summary;
      _summarySources[id] = entry.summaryIdentity;
      if (summary.isMarginal) {
        _finalAsked[id] = entry.summaryIdentity;
        if (summary.state.phase == LivePhase.finalScore) {
          _finalStates[id] = summary.state;
        } else {
          _finalStates.remove(id);
        }
      }
      _summaryFailed.remove(id);
      _reportHeld();
    } catch (error) {
      if (_summaryAsked[id] == entry.summaryIdentity) _summaryFailed[id] = entry.summaryIdentity;
      bootTrail('live summary $id r$rev: failed: $error');
    } finally {
      // A failed read is asked again on the next revision, never in a loop.
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _buildSummary(LiveGameState entry, BackendLiveSummaries from) async {
    final id = entry.gameId;
    try {
      final summary = await from.summary(entry);
      if (_disposed || summary == null) {
        if (summary == null) _summaryFailed[id] = entry.summaryIdentity;
        return;
      }
      if (summary.forecastDigest != entry.forecastDigest) {
        throw const FormatException('Live summary names another selected forecast.');
      }
      if (_summaryAsked[id] != entry.summaryIdentity) return;
      _summaries.remove(id);
      while (_summaries.length >= _summariesKept) {
        final oldest = _summaries.keys.first;
        _summaries.remove(oldest);
        _summarySources.remove(oldest);
      }
      _summaries[id] = summary;
      _summarySources[id] = entry.summaryIdentity;
      _finalAsked[id] = entry.summaryIdentity;
      if (summary.state.phase == LivePhase.finalScore) {
        _finalStates[id] = summary.state;
      } else {
        _finalStates.remove(id);
      }
      _summaryFailed.remove(id);
    } catch (error) {
      if (_summaryAsked[id] == entry.summaryIdentity) _summaryFailed[id] = entry.summaryIdentity;
      bootTrail('live summary $id: failed: $error');
    } finally {
      if (!_disposed) notifyListeners();
    }
  }

  // Populations and the counts they give ---------------------------------

  final _populations = <String, LivePopulation>{};
  final _populationReading = <String>{};
  final _populationFailed = <String>{};
  Future<void> _populationTail = Future.value();

  /// Counts already taken, kept as numbers once the paths are let go: the
  /// count in 100 per query (null: no path could settle it).
  final _counts = <String, int?>{};

  /// The queries asked of each state's paths, answered as soon as they come.
  final _queries = <String, Map<String, List<Map<String, dynamic>>>>{};

  static String _stateKey(LiveSummary s) =>
      '${s.gameId}|${s.stateRevision}|${s.forecastDigest ?? 'legacy'}';

  /// Whether [summary]'s paths could not be read.
  bool populationFailed(LiveSummary summary) =>
      _populationFailed.contains(_stateKey(summary));

  /// The share of [summary]'s live paths, in 100, on which every clause of
  /// [clauses] wins (a leg, or a ticket's legs together). Null while the
  /// paths are on their way, and when none can settle it; [counted] tells
  /// the two apart. Reads the paths once, one game at a time on a phone.
  int? count(LiveSummary summary, List<Map<String, dynamic>> clauses) {
    final state = _stateKey(summary);
    final key = '$state|${jsonEncode(clauses)}';
    if (_counts.containsKey(key)) return _counts[key];
    if (summary.isMarginal) {
      // Marginals never answer a joint ticket, nor borrow an archived
      // population merely because it names the same game.
      if (clauses.length != 1 || liveClauseKey(clauses.single) == null || summary.readouts == null) {
        return _remember(key, null);
      }
      (_queries[state] ??= {})[key] = clauses;
      _wantReadouts(summary);
      return null;
    }
    final held = _populations[state];
    if (held != null) return _remember(key, held.per100(clauses));
    (_queries[state] ??= {})[key] = clauses;
    wantPopulation(summary);
    return null;
  }

  /// [count], once the paths have answered (or could not be read): for a
  /// pick made now, which records its count at that moment. Null when no
  /// path can settle it, the paths cannot be read, or 20 s pass.
  Future<int?> countWhenRead(
    LiveSummary summary,
    List<Map<String, dynamic>> clauses,
  ) {
    final first = count(summary, clauses);
    if (counted(summary, clauses) || populationFailed(summary)) {
      return Future.value(first);
    }
    final done = Completer<int?>();
    void check() {
      if (done.isCompleted) return;
      if (counted(summary, clauses) || populationFailed(summary)) {
        removeListener(check);
        done.complete(count(summary, clauses));
      }
    }

    addListener(check);
    return done.future.timeout(
      const Duration(seconds: 20),
      onTimeout: () {
        removeListener(check);
        return null;
      },
    );
  }

  /// Whether [count] has an answer for these [clauses] on [summary]'s paths.
  bool counted(LiveSummary summary, List<Map<String, dynamic>> clauses) =>
      _counts.containsKey('${_stateKey(summary)}|${jsonEncode(clauses)}');

  int? _remember(String key, int? value) {
    _counts.remove(key);
    _counts[key] = value;
    while (_counts.length > 512) {
      _counts.remove(_counts.keys.first);
    }
    return value;
  }

  /// Reads [summary]'s live population unless it is held, on its way or
  /// could not be read.
  void wantPopulation(LiveSummary summary) {
    final state = _stateKey(summary);
    if (_disposed ||
        summary.isMarginal ||
        summary.populationPath == null ||
        summary.populationSha256 == null ||
        _populations.containsKey(state) ||
        _populationFailed.contains(state) ||
        !_populationReading.add(state)) {
      return;
    }
    // A phone reads one population at a time, each after the one before.
    final read = compactMemoryBudget
        ? _populationTail.then((_) => _readPopulation(summary))
        : Future<void>.microtask(() => _readPopulation(summary));
    _populationTail = read.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
  }

  // Exact marginal readouts: small index, then only the entity/period asked.
  final _readoutIndexes = <String, List<LiveReadoutPage>>{};
  final _readoutPages = <String, Map<String, int?>>{};
  final _readoutReading = <String>{};
  Future<void> _readoutTail = Future.value();

  void _wantReadouts(LiveSummary summary) {
    final state = _stateKey(summary);
    if (_disposed || !_readoutReading.add(state)) return;
    final task = compactMemoryBudget
        ? _readoutTail.then((_) => _readReadouts(summary))
        : Future<void>.microtask(() => _readReadouts(summary));
    _readoutTail = task.then<void>((_) {}, onError: (Object _, StackTrace _) {});
  }

  Future<Map> _readoutDocument(LiveReadoutRef ref) async {
    final bytes = await _get('/${ref.path}', LiveReadoutRef.maxBytes, 'live readouts');
    if (bytes == null || bytes.length != ref.bytes || await sliceDigest(bytes) != ref.sha256) {
      throw const FormatException('Live readout source check failed.');
    }
    final decoded = decodeJson(utf8.decode(bytes), what: 'live readouts');
    if (decoded is! Map) throw const FormatException('Invalid live readout document.');
    return decoded;
  }

  Future<void> _readReadouts(LiveSummary summary) async {
    final state = _stateKey(summary);
    try {
      if (_disposed) return;
      var pages = _readoutIndexes[state];
      if (pages == null) {
        pages = decodeLiveReadoutIndex(await _readoutDocument(summary.readouts!),
          gameId: summary.gameId, ref: summary.readouts!);
        if (_disposed) return;
        while (_readoutIndexes.length >= _summariesKept) {
          _readoutIndexes.remove(_readoutIndexes.keys.first);
        }
        _readoutIndexes[state] = pages;
      }
      // Queries added while the index/page is in flight are processed by
      // this same task. Only the requested small page is retained on phones.
      while (!_disposed && (_queries[state]?.isNotEmpty ?? false)) {
        final entry = _queries[state]!.entries.first;
        final clause = entry.value.single;
        final page = pages.where((p) => p.entity == clause['entity'] &&
            p.period == clause['period']).firstOrNull;
        int? value;
        if (page != null) {
          final pageKey = '${page.ref.path}|${page.ref.sha256}';
          var rows = _readoutPages.remove(pageKey);
          if (rows == null) {
            if (compactMemoryBudget) _readoutPages.clear();
            rows = decodeLiveReadoutPage(await _readoutDocument(page.ref),
              gameId: summary.gameId, page: page);
          }
          if (_disposed) return;
          while (_readoutPages.length >= _populationsKept) {
            _readoutPages.remove(_readoutPages.keys.first);
          }
          _readoutPages[pageKey] = rows;
          value = rows[liveClauseKey(clause)];
        }
        _remember(entry.key, value);
        _queries[state]!.remove(entry.key);
      }
    } catch (error) {
      for (final key in (_queries.remove(state) ?? const {}).keys) {
        _remember(key, null);
      }
      bootTrail('live readouts ${summary.gameId}: failed: $error');
    } finally {
      if (_queries[state]?.isEmpty ?? false) _queries.remove(state);
      _readoutReading.remove(state);
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _readPopulation(LiveSummary s) async {
    final state = _stateKey(s), id = s.gameId, rev = s.stateRevision;
    try {
      if (_disposed) return;
      // A newer state for the game has come since this was asked: its own
      // read follows, and this one is let go.
      if ((_summaries[id]?.stateRevision ?? rev) > rev) {
        _queries.remove(state);
        return;
      }
      if (compactMemoryBudget && _populations.isNotEmpty) {
        // A phone lets go of the population it holds before it reads the
        // next; its counts stay as numbers.
        _populations.clear();
        _reportHeld();
      }
      final folder = _folderOf(s);
      final headerPath = s.populationPath!.startsWith('/')
          ? s.populationPath!
          : '$folder${s.populationPath}';
      bootTrail('live population $id r$rev: fetch');
      final header = await _get(
        headerPath,
        MainThreadDecode.budget(4 * 1024 * 1024),
        'live population $id r$rev header',
      );
      if (_disposed || header == null) {
        _populationFailed.add(state);
        return;
      }
      // The header is checked against the summary before its word on where
      // the columns are is taken.
      if (await sliceDigest(header) != s.populationSha256) {
        throw const FormatException('Live population source check failed.');
      }
      final binaryName = _binaryName(header) ?? '$rev.bin';
      final binary = await _get(
        binaryName.startsWith('/') ? binaryName : '$folder$binaryName',
        compactMemoryBudget ? 8 * 1024 * 1024 : 64 * 1024 * 1024,
        'live population $id r$rev columns',
      );
      if (_disposed || binary == null) {
        _populationFailed.add(state);
        return;
      }
      bootTrail(
        'live population $id r$rev: '
        '${grouped(header.length + binary.length)} bytes, checking',
      );
      final population = await LivePopulation.decode(
        header: header,
        headerSha256: s.populationSha256!,
        binary: binary,
        gameId: id,
        stateRevision: rev,
      );
      if (_disposed) return;
      bootTrail(population.allocationLine);
      // Every count asked of these paths, taken now, kept as numbers.
      for (final e in (_queries.remove(state) ?? const {}).entries) {
        _remember(e.key, population.per100(e.value));
      }
      // A phone keeps the numbers and lets the paths go at once; a count
      // asked later (a new pick) reads them again.
      if (compactMemoryBudget) {
        bootTrail('live population $id r$rev: counted, let go');
        return;
      }
      _populations.remove(state);
      while (_populations.length >= _populationsKept) {
        _populations.remove(_populations.keys.first);
      }
      _populations[state] = population;
      _reportHeld();
    } catch (error) {
      _populationFailed.add(state);
      _queries.remove(state);
      bootTrail('live population $id r$rev: failed: $error');
    } finally {
      _populationReading.remove(state);
      if (!_disposed) notifyListeners();
    }
  }

  /// The header's own name for its columns (`columns.path`). A header is a
  /// few dozen kilobytes; the decoder parses it again beside the columns.
  String? _binaryName(Uint8List header) {
    try {
      final j = decodeJson(utf8.decode(header), what: 'live population header');
      final path = j is Map && j['columns'] is Map
          ? (j['columns'] as Map)['path']
          : null;
      return path is String && path.isNotEmpty ? path : null;
    } catch (_) {
      return null;
    }
  }

  String _folderOf(LiveSummary s) => _folders[s.gameId] ?? '/live/${s.gameId}/';

  /// Each game's folder, as the feed's entry names it (its summary's own
  /// folder), so a replay root reads its own files.
  final _folders = <String, String>{};

  /// Notes where [entry]'s files are; the feed's entry is the authority.
  void place(LiveGameState entry) => _folders[entry.gameId] = entry.folder;

  // Reports ---------------------------------------------------------------

  final _reports = <String, LiveQuarterReport>{};
  final _reportProbed = <String, int>{};
  final _reportAsked = <String>{};

  LiveQuarterReport? reportOf(String gameId, ReportVersion version) =>
      _reports['$gameId|${version.asOf}'];

  /// The Desk's reports [entry]'s game has reached and that are not held:
  /// each is read once per state revision until it is written.
  void wantReports(LiveGameState entry) {
    if (_disposed) return;
    place(entry);
    for (final v in ReportVersion.live) {
      if (!v.reachedBy(phase: entry.phase, period: entry.period)) continue;
      final key = '${entry.gameId}|${v.asOf}';
      if (_reports.containsKey(key) || _reportAsked.contains(key)) continue;
      if ((_reportProbed[key] ?? -1) >= entry.stateRevision) continue;
      _reportAsked.add(key);
      scheduleMicrotask(() => unawaited(_readReport(entry, v, key)));
    }
  }

  Future<void> _readReport(
    LiveGameState entry,
    ReportVersion v,
    String key,
  ) async {
    try {
      final bytes = await _get(
        '${entry.folder}reports/${v.asOf}.json',
        MainThreadDecode.budget(1024 * 1024),
        'live report ${entry.gameId} ${v.asOf}',
        quietMissing: true,
      );
      if (_disposed) return;
      if (bytes == null) {
        _reportProbed[key] = entry.stateRevision;
        return;
      }
      _reports[key] = LiveQuarterReport.decode(
        decodeJson(utf8.decode(bytes), what: 'live report') as Map,
        gameId: entry.gameId,
        asOf: v.asOf,
      );
      bootTrail(
        'live report ${entry.gameId} ${v.asOf}: ${grouped(bytes.length)} bytes',
      );
    } catch (error) {
      _reportProbed[key] = entry.stateRevision;
      bootTrail('live report ${entry.gameId} ${v.asOf}: failed: $error');
    } finally {
      _reportAsked.remove(key);
      if (!_disposed) notifyListeners();
    }
  }

  // The final state's box score ---------------------------------------------

  final _finalStates = <String, LiveObservedState>{};
  final _finalAsked = <String, String>{};

  /// The final state of [gameId] (its box score settles props the moment
  /// the game ends); null until it has been read.
  LiveObservedState? finalStateOf(String gameId) => _finalStates[gameId];

  /// Reads `state.json` once [entry] says the game is final.
  void wantFinalState(LiveGameState entry) {
    if (_disposed || !entry.over) return;
    if (entry.sourceKind == 'tensorlens_marginal') {
      _finalAsked[entry.gameId] = entry.summaryIdentity;
      final summary = _summaries[entry.gameId];
      if (summary?.forecastDigest == entry.forecastDigest &&
          summary?.state.phase == LivePhase.finalScore) {
        _finalStates[entry.gameId] = summary!.state;
      } else {
        _finalStates.remove(entry.gameId);
      }
      want(entry);
      return;
    }
    if (_finalStates.containsKey(entry.gameId)) {
      return;
    }
    if (_finalAsked[entry.gameId] == entry.summaryIdentity) return;
    _finalAsked[entry.gameId] = entry.summaryIdentity;
    scheduleMicrotask(
      () => unawaited(() async {
        try {
          final bytes = await _get(
            '${entry.folder}state.json',
            MainThreadDecode.budget(1024 * 1024),
            'live state ${entry.gameId}',
          );
          if (_disposed || bytes == null ||
              _finalAsked[entry.gameId] != entry.summaryIdentity) {
            return;
          }
          final state = LiveObservedState.decode(
            decodeJson(utf8.decode(bytes), what: 'live state') as Map,
            gameId: entry.gameId,
          );
          if (state.phase != LivePhase.finalScore) return;
          _finalStates[entry.gameId] = state;
          bootTrail(
            'live state ${entry.gameId} final: ${grouped(bytes.length)} bytes · '
            '${grouped(state.box.length)} players in the box',
          );
        } catch (error) {
          bootTrail('live state ${entry.gameId}: failed: $error');
        } finally {
          if (!_disposed) notifyListeners();
        }
      }()),
    );
  }

  // Reading ------------------------------------------------------------

  /// [path]'s bytes, at most [limit] of them; null when the file is not
  /// there or past the limit.
  Future<Uint8List?> _get(
    String path,
    int limit,
    String what, {
    bool quietMissing = false,
  }) async {
    final reader = read;
    if (reader != null) {
      final uri = Uri.tryParse(path);
      if (uri == null || uri.hasScheme || uri.hasAuthority || uri.hasQuery || uri.hasFragment) {
        throw const FormatException('Invalid live storage address.');
      }
      final normalized = path.startsWith('/') ? path.substring(1) : path;
      if (!normalized.startsWith('live/')) {
        throw const FormatException('Invalid live storage root.');
      }
      final bytes = await reader(normalized, maxBytes: limit);
      if (bytes.length > limit) throw MainThreadDecodeRefused(what, bytes.length);
      return bytes;
    }
    final response = await _client
        .get(_at(path))
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      if (!quietMissing || response.statusCode != 404) {
        bootTrail('$what: status ${response.statusCode}');
      }
      return null;
    }
    final bytes = response.bodyBytes;
    if (bytes.length > limit) {
      bootTrail(
        '$what: ${grouped(bytes.length)} bytes, past the decode limit, not read',
      );
      return null;
    }
    return bytes;
  }

  /// What this repository holds, as counts for the page's gauge.
  void _reportHeld() => BootHeld.report(
    'live',
    _summaries.isEmpty && _populations.isEmpty
        ? null
        : [
            'summaries ${_summaries.length}',
            for (final p in _populations.values)
              'population ${grouped(p.length)}x${grouped(p.columns.keys.length)}',
          ].join(' · '),
  );

  @override
  void dispose() {
    _disposed = true;
    _populations.clear();
    _readoutIndexes.clear();
    _readoutPages.clear();
    BootHeld.report('live', null);
    if (_ownsClient) _client.close();
    super.dispose();
  }
}
