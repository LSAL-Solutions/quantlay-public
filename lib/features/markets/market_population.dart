import '../calculations/forecast_kernel.dart';
import '../../platform/boot_diagnostics.dart';
import '../../platform/performance_trace.dart';
import '../../platform/boot_trail.dart';

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../calculations/forecast_columns.dart';
import '../calculations/forecast_population.dart';
import '../calculations/forecast_calculator.dart';
import '../calculations/population_superseded.dart';
import '../loading/saved_asset_bundle.dart';
import '../loading/public_asset_address.dart';

import 'package:flutter/services.dart';

import '../explorer/explorer_bundle.dart';
import 'market_contract.dart';
import '../../platform/main_thread_decode.dart';

class MarketMeasure {
  MarketMeasure({
    required this.key,
    required this.species,
    required this.entity,
    required this.label,
    required List<int?> values,
    this.binary = false,
  }) : values = values is ForecastColumn ? values : List.unmodifiable(values);
  final String key, species, entity, label;
  final bool binary;
  final List<int?> values;
}

/// Shared global row ordinals, not a reconstructed joint from marginals.
class MarketPopulation {
  MarketPopulation({
    required this.bundle,
    required List<ExplorerPath> paths,
    required Map<String, MarketMeasure> measures,
    this.references = const [],
    this.unsupported = const [],
    this.identities = const {},
    required this.sourceSha256,
    ForecastColumns? columns,
  }) : paths = List.unmodifiable(paths),
       measures = Map.unmodifiable(measures),
       _columns = columns {
    if (paths.length != bundle.populationCount ||
        paths.indexed.any((v) => v.$1 != v.$2.ordinal) ||
        measures.values.any((m) => m.values.length != paths.length) ||
        (columns != null && columns.length != paths.length)) {
      throw const FormatException('The full population is incomplete.');
    }
  }
  final ExplorerBundle bundle;
  final List<ExplorerPath> paths;
  final Map<String, MarketMeasure> measures;
  final List<Map<String, dynamic>> references, unsupported;
  final Map<String, dynamic> identities;
  final String sourceSha256;
  String get calculationKey => '${bundle.snapshotKey}:$sourceSha256';
  final ForecastColumns? _columns;

  /// Typed storage for every row. The page's calculations read it and the
  /// worker receives a transferred copy of it, never a JSON encoding. A
  /// population assembled from models packs its storage on first use.
  late final ForecastColumns columns = _columns ?? _pack(paths, measures);
  late final ForecastDataset calculations = ForecastDataset(columns);

  /// This population's allocation as the counts the app already knows, for
  /// the boot trail: never a measurement. Typed bytes are exact, the sum of
  /// the packed columns' lengths, when the population arrived packed; one
  /// assembled from models is estimated as rows times columns times element
  /// bytes (2 for each checkpoint table, 4 for a measure) and says so. The
  /// wire bytes are named by whichever side read them: this one, or the
  /// worker, which carries the count back beside the rows; a worker built
  /// before it did leaves them unnamed.
  String allocationLine({int? wireBytes}) {
    final c = _columns;
    final typed = c != null
        ? c.margins.lengthInBytes +
              c.totals.lengthInBytes +
              c.values16.lengthInBytes +
              c.values32.lengthInBytes
        : paths.length *
              (2 * ForecastColumns.checkpoints * 2 + measures.length * 4);
    final wire = wireBytes == null
        ? 'wire read by worker'
        : '${grouped(wireBytes)} bytes wire';
    return 'population ${bundle.member.gameId}: '
        '${grouped(paths.length)} paths · '
        '${grouped(measures.length)} measure columns · $wire · '
        '${(typed / 1048576).toStringAsFixed(1)} MiB ${c != null ? 'typed' : 'est'}';
  }

  static ForecastColumns _pack(
    List<ExplorerPath> paths,
    Map<String, MarketMeasure> measures,
  ) {
    const width = ForecastColumns.checkpoints;
    final margins = Int16List(paths.length * width);
    final totals = Int16List(paths.length * width);
    for (final (row, path) in paths.indexed) {
      for (var k = 0; k < width; k++) {
        margins[row * width + k] = path.margin[k];
        totals[row * width + k] = path.total[k];
      }
    }
    return ForecastColumns.pack(
      length: paths.length,
      margins: margins,
      totals: totals,
      measures: [for (final e in measures.entries) (e.key, e.value.values)],
    );
  }

  late final Map<ExplorerMetric, (double, double)> domains = {
    for (final metric in ExplorerMetric.values) metric: _domain(metric),
  };
  (double, double) _domain(ExplorerMetric metric) {
    var low = 0, high = 0;
    for (final path in paths) {
      for (final value in path.values(metric)) {
        low = math.min(low, value);
        high = math.max(high, value);
      }
    }
    final padding = math.max(2, (high - low) * .07);
    return ((low - padding).floorToDouble(), (high + padding).ceilToDouble());
  }

  static Map<String, dynamic> expectations(ExplorerBundle b) => {
    'gameId': b.member.gameId,
    'forecastDigest': b.member.digest,
    'worldRef': b.member.worldRef,
    'populationRef': b.member.populationRef,
    'generation': b.member.generation,
    'sourceSha256': b.member.sourceSha256,
    'N': b.populationCount,
    'sample': [
      for (final p in b.paths) [p.margin, p.total],
    ],
    'distributions': [
      for (final metric in ExplorerMetric.values)
        [
          for (final m in b.distributions[metric]!) [m.value, m.count],
        ],
    ],
  };

  static MarketPopulation decode(
    List<int> bytes,
    String digest,
    ExplorerBundle b, {
    List<int>? columns,
    String? columnsDigest,
  }) => fromPrepared(
    decodeForecastPopulation(
      bytes,
      digest,
      expectations(b),
      columns: columns,
      columnsDigest: columnsDigest,
    ),
    b,
  );

  /// The worker has checked the digest, row identities and both marginals.
  /// Hydration creates UI models once over the typed storage it received:
  /// paths and measures are views of it, never another copy of the rows.
  static MarketPopulation fromPrepared(
    Map<String, dynamic> data,
    ExplorerBundle b,
  ) {
    final columns = data['columns'] as ForecastColumns;
    return _assemble(data, b, columns, [
      for (var i = 0; i < columns.length; i++) _row(columns, i),
    ]);
  }

  /// Builds the path models in short slices, so arrival never holds a frame.
  static Future<MarketPopulation> hydrate(
    Map<String, dynamic> data,
    ExplorerBundle b,
  ) async {
    final columns = data['columns'] as ForecastColumns;
    final paths = <ExplorerPath>[];
    final slice = Stopwatch()..start();
    var cpu = 0, longest = 0;
    for (var i = 0; i < columns.length; i++) {
      paths.add(_row(columns, i));
      if (i % 128 == 127 && slice.elapsedMicroseconds >= 8000) {
        final elapsed = slice.elapsedMicroseconds;
        cpu += elapsed;
        longest = math.max(longest, elapsed);
        slice.stop();
        await Future<void>.delayed(Duration.zero);
        slice.reset();
        slice.start();
      }
    }
    final value = _assemble(data, b, columns, paths);
    traceMeasured(
      'population.hydrateCPU',
      (cpu + slice.elapsedMicroseconds) / 1000,
      identity: b.snapshotKey,
    );
    traceMeasured(
      'population.longestHydrationSlice',
      math.max(longest, slice.elapsedMicroseconds) / 1000,
      identity: b.snapshotKey,
    );
    return value;
  }

  /// One population row as a path over the typed checkpoints.
  static ExplorerPath _row(ForecastColumns c, int row) {
    const width = ForecastColumns.checkpoints;
    final start = row * width;
    return ExplorerPath.view(
      row,
      Int16List.sublistView(c.margins, start, start + width),
      Int16List.sublistView(c.totals, start, start + width),
      c.margins[start + 3] == 0,
    );
  }

  static MarketPopulation _assemble(
    Map<String, dynamic> data,
    ExplorerBundle b,
    ForecastColumns columns,
    List<ExplorerPath> paths,
  ) => MarketPopulation(
    bundle: b,
    paths: paths,
    columns: columns,
    measures: {
      for (final m in (data['measures'] as List).cast<Map<String, dynamic>>())
        m['key'] as String: MarketMeasure(
          key: m['key'] as String,
          species: m['species'] as String,
          entity: m['entity'] as String,
          label: m['label'] as String,
          values:
              columns.measures[m['key']] ??
              (throw const FormatException(
                'The full population is incomplete.',
              )),
          binary: m['binary'] == true,
        ),
    },
    sourceSha256: data['sourceSha256'] as String,
    references: (data['references'] as List).cast<Map<String, dynamic>>(),
    unsupported: (data['unsupported'] as List).cast<Map<String, dynamic>>(),
    identities: data['identities'] as Map<String, dynamic>,
  );

  /// A definition's verdict holds for every path, so it is reached once per
  /// definition, not once per path of a pass over the population.
  final _verdicts = Expando<Object>('MarketPopulation.verdicts');
  static const _held = Object();
  String? unavailable(MarketDefinition d) {
    final verdict = _verdicts[d] ??= _unavailable(d) ?? _held;
    return verdict is String ? verdict : null;
  }

  String? _unavailable(MarketDefinition d) {
    if (d.gameId != bundle.member.gameId) {
      return 'This offer belongs to another game.';
    }
    if (d.comparator != MarketComparator.wins &&
        (d.line == null || !d.line!.isFinite)) {
      return 'Choose an exact threshold.';
    }
    if (d.family != familyOfSpecies(d.species, d.entity) ||
        (d.comparator == MarketComparator.wins) != (d.species == 'MONEYLINE')) {
      return 'This outcome definition is incompatible with its measure.';
    }
    if ((d.settlement == MarketSettlement.tiePush &&
            d.comparator != MarketComparator.wins) ||
        (d.settlement == MarketSettlement.pushAtLine &&
            !{
              MarketComparator.over,
              MarketComparator.under,
            }.contains(d.comparator))) {
      return 'These settlement boundaries are not supported.';
    }
    if (d.species == 'ANYTIME_TD' && d.rules != 'custom_question_v1') {
      return 'The saved scorer indicator does not verify sportsbook scorer and participation rules.';
    }
    if (!{
      'custom_question_v1',
      'score_threshold_v1',
      'fixed_personnel_threshold_v1',
    }.contains(d.rules)) {
      return 'This settlement definition is not supported.';
    }
    if (d.participation != 'fixed_personnel') {
      return 'Participation rules cannot be evaluated in this saved simulation.';
    }
    if (d.species == 'OVERTIME') {
      return d.entity == 'G' &&
              d.period == MarketPeriod.fullGame &&
              d.settlement == MarketSettlement.booleanQuestion
          ? null
          : 'Overtime is a full-game yes/no outcome.';
    }
    if (scoreSpecies.contains(d.species)) {
      final game = gameScoreSpecies.contains(d.species);
      if (game ? d.entity != 'G' : !{'H', 'A'}.contains(d.entity)) {
        return 'This team is not a participant in the saved game.';
      }
      if (d.species == 'HALF_FULL' && d.period != MarketPeriod.fullGame) {
        return 'Halftime and full time are a full-game outcome.';
      }
      return null;
    }
    if (d.period != MarketPeriod.fullGame) {
      return teamEntity(d.entity)
          ? 'This measure is retained only at the final checkpoint.'
          : 'Player statistics are retained only at the final checkpoint.';
    }
    final parts = summedSpecies[d.species];
    final held = parts == null
        ? measures.containsKey(d.measureKey)
        : parts.every((s) => measures.containsKey('$s:${d.entity}'));
    if (!held) {
      return '${measureLabel(d.species)} unavailable for ${d.subject} in this simulation.';
    }
    return null;
  }

  /// Species read from the retained score checkpoints rather than a measure.
  static const scoreSpecies = {
    'TOTAL',
    'SPREAD',
    'MONEYLINE',
    'TEAM_TOTAL',
    'TOTAL_ODD',
    'BOTH_SCORE',
    'EXACT_SCORE',
    'HALF_FULL',
  };
  static const gameScoreSpecies = {
    'TOTAL',
    'TOTAL_ODD',
    'BOTH_SCORE',
    'EXACT_SCORE',
    'HALF_FULL',
  };

  int? value(MarketDefinition d, int ordinal) {
    if (unavailable(d) != null) return null;
    if (d.species == 'OVERTIME') return paths[ordinal].overtime ? 1 : 0;
    final parts = summedSpecies[d.species];
    if (parts != null) {
      var sum = 0;
      for (final s in parts) {
        final v = measures['$s:${d.entity}']?.values[ordinal];
        if (v == null) return null;
        sum += v;
      }
      return sum;
    }
    if (!scoreSpecies.contains(d.species)) {
      return measures[d.measureKey]?.values[ordinal];
    }
    final p = paths[ordinal];
    if (d.species == 'HALF_FULL') return halfFullCode(p.margin[1], p.margin[4]);
    final (end, start) = switch (d.period) {
      MarketPeriod.fullGame => (4, -1),
      MarketPeriod.regulation => (3, -1),
      MarketPeriod.firstHalf => (1, -1),
      MarketPeriod.secondHalf => (3, 1),
      MarketPeriod.overtime => (4, 3),
      MarketPeriod.q1 => (0, -1),
      MarketPeriod.q2 => (1, 0),
      MarketPeriod.q3 => (2, 1),
      MarketPeriod.throughQ3 => (2, -1),
      MarketPeriod.q4 => (3, 2),
    };
    final h = p.homeAt(end) - (start < 0 ? 0 : p.homeAt(start));
    final a = p.awayAt(end) - (start < 0 ? 0 : p.awayAt(start));
    return switch (d.species) {
      'TOTAL' => h + a,
      'TEAM_TOTAL' => d.entity == 'H' ? h : a,
      'TOTAL_ODD' => (h + a) & 1,
      'BOTH_SCORE' => h > 0 && a > 0 ? 1 : 0,
      'EXACT_SCORE' => exactScoreCode(h, a),
      _ => d.entity == 'H' ? h - a : a - h,
    };
  }
}

class MarketPopulationRepository {
  MarketPopulationRepository({AssetBundle? assets})
    : assets = assets ?? SavedAssetBundle.of(rootBundle);
  final AssetBundle assets;
  static final _sources = Expando<_PopulationCache>();
  static final _caches = <_PopulationCache>{};
  _PopulationCache get _cache {
    final cache = _sources[assets] ??= _PopulationCache();
    _caches.add(cache);
    return cache;
  }

  /// Every dense population held by any source's cache.
  static Iterable<MarketPopulation> get retained => [
    for (final cache in _caches) ...cache.completed.values,
  ];
  Future<MarketPopulation> load(ExplorerBundle b) =>
      _cache.load(b.snapshotKey, (proceed) => _load(b, proceed));

  /// The page no longer shows a game: on a phone a read still in flight
  /// stops at its next step.
  void release() {
    if (compactMemoryBudget) _cache.wanted = null;
  }

  Future<MarketPopulation> _load(
    ExplorerBundle b,
    bool Function() proceed,
  ) async {
    final index = decodeJson(
      await assets.loadString('assets/markets/index.json'),
    ) as Map<String, dynamic>;
    if (index['object'] != 'QuantlayMarketPopulationIndexV1') {
      throw const FormatException('Unsupported population index.');
    }
    final entry = (index['games'] as List)
        .cast<Map<String, dynamic>>()
        .where(
          (g) =>
              g['gameId'] == b.member.gameId &&
              g['forecastDigest'] == b.member.digest,
        )
        .single;
    final path = entry['path'] as String;
    if (path != '${b.member.gameId}.json') {
      throw const FormatException('Invalid population path.');
    }
    // A version-2 population's columns: a binary beside the header, named
    // by the index row with its digest.
    final columnsRef = entry['columns'];
    final String? columnsPath, columnsDigest;
    if (columnsRef is Map) {
      columnsPath = columnsRef['path'] as String?;
      columnsDigest = columnsRef['sha256'] as String?;
      if (columnsPath != '${b.member.gameId}.bin' || columnsDigest == null) {
        throw const FormatException('Invalid population path.');
      }
    } else {
      columnsPath = columnsDigest = null;
    }
    final source = assets is SavedAssetBundle
        ? (assets as SavedAssetBundle).source
        : assets;
    String? address(String file) => source is PublicAssetAddress
        ? (source as PublicAssetAddress).publicAssetPath('assets/markets/$file')
        : identical(source, rootBundle)
        ? file
        : null;
    final workerAsset = address(path);
    final workerColumns = columnsPath == null ? null : address(columnsPath);
    // A phone's main thread never decodes a population (its decode limit
    // refuses one), so a failed worker read is asked again, of a fresh worker
    // when the last one stopped, before the page falls back.
    final attempts = MainThreadDecode.limited ? 3 : 1;
    for (var attempt = 1;
        attempt <= attempts &&
            kIsWeb &&
            backgroundCalculationsEnabled &&
            workerAsset != null &&
            (columnsPath == null || workerColumns != null) &&
            !ForecastCalculator.shared.unavailable;
        attempt++) {
      try {
        if (!proceed()) throw const PopulationSuperseded();
        bootTrail(
          'population ${b.member.gameId}: worker'
          '${attempt > 1 ? ' (attempt $attempt of $attempts)' : ''}',
        );
        final prepared = await SavedAssetBundle.reads.run(() {
          if (!proceed()) throw const PopulationSuperseded();
          return ForecastCalculator.shared.loadPopulation(
            b.snapshotKey,
            workerAsset,
            entry['sha256'] as String,
            MarketPopulation.expectations(b),
            proceed: proceed,
            columns: workerColumns == null
                ? null
                : (asset: workerColumns, digest: columnsDigest!),
          );
        });
        final population = await traceAsync<MarketPopulation>(
          'population.hydrate',
          () => MarketPopulation.hydrate(prepared, b),
          identity: b.snapshotKey,
          rows: b.populationCount,
        );
        bootTrail(
          population.allocationLine(wireBytes: prepared['bytes'] as int?),
        );
        return population;
      } on PopulationSuperseded {
        bootTrail('population ${b.member.gameId}: superseded');
        rethrow;
      } catch (error) {
        // A blocked worker or failed worker download still uses the exact
        // same local admission checks. It cannot admit a different run.
        bootTrail('population ${b.member.gameId}: worker failed: $error');
        if (attempt < attempts) {
          await Future<void>.delayed(Duration(seconds: attempt));
        }
      }
    }
    if (!proceed()) throw const PopulationSuperseded();
    bootTrail('population ${b.member.gameId}: main-thread decode');
    final bytes = await traceAsync(
      'population.read',
      () => assets.load('assets/markets/$path'),
      identity: b.snapshotKey,
    );
    final columnBytes = columnsPath == null
        ? null
        : await traceAsync(
            'population.readColumns',
            () => assets.load('assets/markets/$columnsPath'),
            identity: b.snapshotKey,
          );
    final wire = bytes.lengthInBytes + (columnBytes?.lengthInBytes ?? 0);
    // The source count goes down before the decode, where a phone is most
    // likely to die, so a kill there still leaves the size behind; a phone
    // refuses a population past its main-thread limit outright.
    bootTrail(
      'population ${b.member.gameId}: ${grouped(wire)} bytes, decoding',
    );
    MainThreadDecode.check(wire, 'population ${b.member.gameId}');
    final population = traceSync<MarketPopulation>(
      'population.decode',
      () => MarketPopulation.decode(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        entry['sha256'] as String,
        b,
        columns: columnBytes?.buffer.asUint8List(
          columnBytes.offsetInBytes,
          columnBytes.lengthInBytes,
        ),
        columnsDigest: columnsDigest,
      ),
      identity: b.snapshotKey,
      bytes: wire,
      rows: b.populationCount,
    );
    bootTrail(population.allocationLine(wireBytes: wire));
    return population;
  }
}

/// Coalesce requests across the week, game, builds and player sheets. Two
/// completed dense populations stay cached, one on a phone; active controllers
/// retain their own reference, so eviction cannot discard the current research
/// context.
class _PopulationCache {
  /// This cache's own segment of the page's gauge: a second source's cache
  /// reports beside it, never over it.
  late final holder = 'populations ${identityHashCode(this)}';
  final pending = <String, Future<MarketPopulation>>{};
  final completed = <String, MarketPopulation>{};

  /// The population asked for last. A phone holds one, so a read for
  /// another game still in flight stops at its next step; a desktop lets
  /// every read finish.
  String? wanted;
  Future<MarketPopulation> load(
    String key,
    Future<MarketPopulation> Function(bool Function() proceed) read,
  ) {
    wanted = key;
    final retained = completed.remove(key);
    if (retained != null) {
      completed[key] = retained;
      return Future.value(retained);
    }
    return pending.putIfAbsent(key, () async {
      try {
        final value = await read(() => !compactMemoryBudget || wanted == key);
        completed[key] = value;
        while (completed.length > (compactMemoryBudget ? 1 : 2)) {
          completed.remove(completed.keys.first);
        }
        // What stays retained, as counts for the page's gauge.
        BootHeld.report(
          holder,
          [
            for (final p in completed.values)
              'population ${grouped(p.paths.length)}x${grouped(p.measures.length)}',
          ].join(' · '),
        );
        return value;
      } finally {
        pending.remove(key);
      }
    });
  }
}
