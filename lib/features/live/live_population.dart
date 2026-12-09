import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../calculations/forecast_columns.dart';
import '../calculations/forecast_kernel.dart';
import '../calculations/forecast_population.dart' show forecastColumnsLayout;
import '../../platform/main_thread_decode.dart';

/// A live population (LIVE_CONTRACT.md): the reruns from one state, in the
/// site's QuantlayMarketPopulationV2 layout, a header (`<rev>.json`) beside
/// typed columns (`<rev>.bin`). Checkpoints already played equal the
/// observed score on every path; the measure columns hold final values (the
/// box so far plus the simulated rest). The app counts a pick, and a ticket
/// of picks on the same paths, with the population kernel the pregame
/// markets use ([ForecastDataset]); it never reconstructs a joint from
/// marginal counts.
class LivePopulation {
  LivePopulation._({
    required this.gameId,
    required this.stateRevision,
    required this.columns,
    required this.provisional,
    this.engine,
  });
  final String gameId;
  final int stateRevision;
  final ForecastColumns columns;
  final bool provisional;
  final String? engine;
  int get length => columns.length;

  /// The kernel over these paths; its answers are cached per query.
  late final ForecastDataset data = ForecastDataset(columns);

  /// This population's allocation, as counts for the boot trail.
  String get allocationLine {
    final bytes =
        columns.margins.lengthInBytes +
        columns.totals.lengthInBytes +
        columns.values16.lengthInBytes +
        columns.values32.lengthInBytes;
    return 'live population $gameId r$stateRevision: '
        '$length paths · ${columns.keys.length} measure columns · '
        '${(bytes / 1048576).toStringAsFixed(1)} MiB typed';
  }

  /// Checks [header] against the summary's digest and [binary] against the
  /// header's, then views the columns in place. The digests are taken in
  /// slices, each after the last has let a frame through, so a quarter
  /// break's 8,192 paths never hold the page.
  static Future<LivePopulation> decode({
    required List<int> header,
    required String headerSha256,
    required Uint8List binary,
    required String gameId,
    required int stateRevision,
  }) async {
    if (await sliceDigest(header) != headerSha256) {
      throw const FormatException('Live population source check failed.');
    }
    final j = decodeJson(
      utf8.decode(header),
      what: 'live population $gameId',
    ) as Map<String, dynamic>;
    final live = j['live'];
    if (j['object'] != 'QuantlayMarketPopulationV2' ||
        j['gameId'] != gameId ||
        live is! Map ||
        live['stateRevision'] != stateRevision ||
        j['productBettingProbabilityAuthorized'] == true) {
      throw const FormatException(
        'The live population belongs to another state or is unsupported.',
      );
    }
    final spec = j['columns'];
    if (spec is! Map ||
        spec['layout'] != forecastColumnsLayout ||
        spec['bytes'] != binary.length ||
        spec['sha256'] is! String) {
      throw const FormatException('The live population is incomplete.');
    }
    if (await sliceDigest(binary) != spec['sha256']) {
      throw const FormatException('Live population source check failed.');
    }
    final n = spec['length'];
    final keys = (spec['keys'] as List).cast<String>();
    final widths = (spec['widths'] as List).cast<int>();
    if (n is! int ||
        n <= 0 ||
        (j['N'] != null && j['N'] != n) ||
        keys.length != widths.length ||
        keys.toSet().length != keys.length ||
        widths.any((w) => w != 16 && w != 32)) {
      throw const FormatException('The live population is incomplete.');
    }
    var data = binary;
    if (data.offsetInBytes % 4 != 0) data = Uint8List.fromList(data);
    const width = ForecastColumns.checkpoints;
    final narrow = widths.where((w) => w == 16).length;
    final wide = widths.length - narrow;
    final scoresBytes = 2 * width * n;
    var at32 = 2 * scoresBytes + 2 * narrow * n;
    at32 += (4 - at32 % 4) % 4;
    if (data.length != at32 + 4 * wide * n) {
      throw const FormatException('The live population is incomplete.');
    }
    final base = data.offsetInBytes;
    final margins = Int16List.view(data.buffer, base, width * n);
    final totals = Int16List.view(data.buffer, base + scoresBytes, width * n);
    // The same admission as a pregame population's rows: scores that are
    // whole, not below nothing and never falling.
    for (var row = 0; row < n; row++) {
      var lastHome = 0, lastAway = 0;
      for (var i = 0; i < width; i++) {
        final m = margins[row * width + i], t = totals[row * width + i];
        if ((t + m).isOdd || m.abs() > t) {
          throw const FormatException('Missing live checkpoints.');
        }
        final h = (t + m) ~/ 2, a = (t - m) ~/ 2;
        if (h < lastHome || a < lastAway) {
          throw const FormatException('Nonmonotone live score.');
        }
        lastHome = h;
        lastAway = a;
      }
    }
    return LivePopulation._(
      gameId: gameId,
      stateRevision: stateRevision,
      provisional: live['provisional'] != false,
      engine: live['engine'] as String?,
      columns: ForecastColumns.fromShape(
        {'length': n, 'keys': keys, 'widths': widths},
        margins: margins,
        totals: totals,
        values16: Int16List.view(
          data.buffer,
          base + 2 * scoresBytes,
          narrow * n,
        ),
        values32: Int32List.view(data.buffer, base + at32, wide * n),
      ),
    );
  }

  /// The share of these paths, in 100, where every clause wins: a single
  /// leg's count, or a ticket's when the clauses are its legs. A push is no
  /// win (win-only); a path missing a measure is left out. Null when no
  /// path can settle it.
  int? per100(List<Map<String, dynamic>> clauses) => countPer100(data, clauses);
}

/// [clauses] joined (every one must win) on [data]'s paths, in 100.
int? countPer100(ForecastDataset data, List<Map<String, dynamic>> clauses) {
  if (clauses.isEmpty) return null;
  final result = data.evaluate({'join': 'all', 'clauses': clauses}, null);
  final s = (result['settlements'] as List).cast<int>();
  final settled = s[0] + s[1] + s[2];
  if (settled == 0) return null;
  return (100 * s[0] / settled).round();
}

/// The sha-256 of [bytes], taken 256 KB at a time with a turn of the event
/// loop between slices.
Future<String> sliceDigest(List<int> bytes) async {
  const step = 256 * 1024;
  final out = _DigestSink();
  final input = sha256.startChunkedConversion(out);
  for (var at = 0; at < bytes.length; at += step) {
    final end = math.min(at + step, bytes.length);
    input.add(
      bytes is Uint8List
          ? Uint8List.sublistView(bytes, at, end)
          : bytes.sublist(at, end),
    );
    if (end < bytes.length) await Future<void>.delayed(Duration.zero);
  }
  input.close();
  return out.value.toString();
}

class _DigestSink implements Sink<Digest> {
  Digest? _value;
  Digest get value => _value!;
  @override
  void add(Digest data) => _value = data;
  @override
  void close() {}
}
