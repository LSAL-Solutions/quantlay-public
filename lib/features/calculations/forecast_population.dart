import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'forecast_columns.dart';

/// Admission checks run beside the dense data, before it enters the worker's
/// cache. The browser and the native fallback use exactly the same checks.
///
/// The rows come back as typed [ForecastColumns] under `columns`. The measure
/// descriptions, references and identities stay beside them as plain data.
///
/// A version-2 population is a small header (this document, without the
/// rows) beside one binary of typed columns ([columns], checked against
/// [columnsDigest]) in [ForecastColumns]' own storage order, so the worker
/// views the rows it fetched instead of parsing megabytes of JSON.
Map<String, dynamic> decodeForecastPopulation(
  List<int> bytes,
  String digest,
  Map<String, dynamic> expected, {
  List<int>? columns,
  String? columnsDigest,
}) {
  if (sha256.convert(bytes).toString() != digest) {
    throw const FormatException('Market population source check failed.');
  }
  final j = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
  final object = j['object'];
  if ((object != 'QuantlayMarketPopulationV1' &&
          object != 'QuantlayMarketPopulationV2') ||
      [
        'gameId',
        'forecastDigest',
        'worldRef',
        'populationRef',
        'generation',
        'sourceSha256',
        'N',
      ].any((key) => j[key] != expected[key]) ||
      j['probabilityLaw'] != 'EXACT_UNIFORM_RETAINED_SIMULATION' ||
      j['personnelScope'] != 'PUBLISHED_FIXED_PERSONNEL_CONDITIONAL' ||
      j['productBettingProbabilityAuthorized'] != false) {
    throw const FormatException(
      'Market data belongs to a different or unsupported forecast.',
    );
  }
  if (object == 'QuantlayMarketPopulationV2') {
    return _decodeColumns(j, expected, columns, columnsDigest);
  }
  final rows = j['scores'] as List, n = rows.length;
  const width = ForecastColumns.checkpoints;
  final margins = Int16List(n * width), totals = Int16List(n * width);
  final sample = expected['sample'] as List;
  final counts = [<int, int>{}, <int, int>{}];
  for (var row = 0; row < n; row++) {
    final scores = rows[row];
    if (scores is! List || scores.length != 10) {
      throw const FormatException('Missing full-population checkpoints.');
    }
    var lastHome = 0, lastAway = 0;
    for (var i = 0; i < width; i++) {
      final h = scores[i * 2], a = scores[i * 2 + 1];
      if (h is! int || a is! int || h < 0 || a < 0) {
        throw const FormatException('Missing full-population checkpoints.');
      }
      if (i > 0 && (h < lastHome || a < lastAway)) {
        throw const FormatException('Nonmonotone retained score.');
      }
      // Both sums stay inside a 16-bit checkpoint slot.
      if (h > 0x3fff || a > 0x3fff) {
        throw const FormatException('A retained score is out of range.');
      }
      lastHome = h;
      lastAway = a;
      margins[row * width + i] = h - a;
      totals[row * width + i] = h + a;
    }
    if (row < sample.length) {
      final shown = sample[row] as List;
      final m = shown[0] as List, t = shown[1] as List;
      var same = m.length == width && t.length == width;
      for (var i = 0; same && i < width; i++) {
        same =
            m[i] == margins[row * width + i] && t[i] == totals[row * width + i];
      }
      if (!same) {
        throw const FormatException(
          'Market and displayed paths do not share row identities.',
        );
      }
    }
    final last = row * width + width - 1;
    counts[0].update(margins[last], (c) => c + 1, ifAbsent: () => 1);
    counts[1].update(totals[last], (c) => c + 1, ifAbsent: () => 1);
  }
  if (n != expected['N']) {
    throw const FormatException('The full population is incomplete.');
  }
  final measures = <Map<String, dynamic>>[];
  final values = <(String, List<int?>)>[];
  final seen = <String>{};
  for (final raw in j['measures'] as List) {
    final m = raw as Map;
    final key = m['key'];
    if (key is! String ||
        key != '${m['species']}:${m['entity']}' ||
        !seen.add(key)) {
      throw const FormatException('Duplicate or invalid measurement identity.');
    }
    final column = m['values'];
    if (column is! List ||
        column.length != n ||
        column.any((v) => v != null && v is! int)) {
      throw const FormatException('The full population is incomplete.');
    }
    measures.add({
      for (final e in m.entries)
        if (e.key != 'values') e.key as String: e.value,
    });
    values.add((key, column.cast<int?>()));
  }
  final distributions = expected['distributions'] as List;
  for (var metric = 0; metric < 2; metric++) {
    final admitted = distributions[metric] as List;
    if (counts[metric].length != admitted.length ||
        admitted.any((m) => counts[metric][m[0]] != m[1])) {
      throw const FormatException(
        'Population outcomes disagree with admitted marginals.',
      );
    }
  }
  return {
    'columns': ForecastColumns.pack(
      length: n,
      margins: margins,
      totals: totals,
      measures: values,
    ),
    'measures': measures,
    'references': j['references'],
    'unsupported': j['unsupported'],
    'identities': j['identities'],
    'sourceSha256': j['populationSha256'],
  };
}

/// The binary layout a version-2 population's columns come in: margins and
/// totals as 16-bit checkpoints row by row, then every 16-bit measure column,
/// then, at a 4-byte boundary, every 32-bit one; little-endian; a null is
/// the storage type's minimum.
const forecastColumnsLayout = 'QuantlayForecastColumnsV1';

Map<String, dynamic> _decodeColumns(
  Map<String, dynamic> j,
  Map<String, dynamic> expected,
  List<int>? columns,
  String? columnsDigest,
) {
  final spec = j['columns'];
  if (spec is! Map ||
      spec['layout'] != forecastColumnsLayout ||
      columns == null ||
      columnsDigest == null ||
      spec['sha256'] != columnsDigest ||
      spec['bytes'] != columns.length) {
    throw const FormatException('The full population is incomplete.');
  }
  if (sha256.convert(columns).toString() != columnsDigest) {
    throw const FormatException('Market population source check failed.');
  }
  final n = spec['length'];
  if (n is! int || n != expected['N']) {
    throw const FormatException('The full population is incomplete.');
  }
  final keys = (spec['keys'] as List).cast<String>();
  final widths = (spec['widths'] as List).cast<int>();
  final measures = <Map<String, dynamic>>[];
  final seen = <String>{};
  final described = j['measures'] as List;
  if (described.length != keys.length || widths.length != keys.length) {
    throw const FormatException('The full population is incomplete.');
  }
  for (var i = 0; i < described.length; i++) {
    final m = described[i] as Map;
    final key = m['key'];
    if (key is! String ||
        key != '${m['species']}:${m['entity']}' ||
        key != keys[i] ||
        !seen.add(key) ||
        (widths[i] != 16 && widths[i] != 32)) {
      throw const FormatException('Duplicate or invalid measurement identity.');
    }
    measures.add({
      for (final e in m.entries)
        if (e.key != 'values') e.key as String: e.value,
    });
  }
  // The views need their alignment; a buffer handed over at an odd offset
  // (an asset bundle's slice) is copied once, straight.
  var data = columns is Uint8List ? columns : Uint8List.fromList(columns);
  if (data.offsetInBytes % 4 != 0) data = Uint8List.fromList(data);
  const width = ForecastColumns.checkpoints;
  final narrow = widths.where((w) => w == 16).length;
  final wide = widths.where((w) => w == 32).length;
  final scoresBytes = 2 * width * n;
  final values16Bytes = 2 * narrow * n;
  var at32 = 2 * scoresBytes + values16Bytes;
  at32 += (4 - at32 % 4) % 4;
  final total = at32 + 4 * wide * n;
  if (data.length != total) {
    throw const FormatException('The full population is incomplete.');
  }
  final base = data.offsetInBytes;
  final margins = Int16List.view(data.buffer, base, width * n);
  final totals = Int16List.view(data.buffer, base + scoresBytes, width * n);
  final values16 = Int16List.view(
    data.buffer,
    base + 2 * scoresBytes,
    narrow * n,
  );
  final values32 = Int32List.view(data.buffer, base + at32, wide * n);
  // The same admission as the JSON form: scores that are whole, non-negative,
  // non-decreasing and inside a checkpoint slot; the displayed rows; the
  // admitted marginals.
  final sample = expected['sample'] as List;
  final counts = [<int, int>{}, <int, int>{}];
  for (var row = 0; row < n; row++) {
    var lastHome = 0, lastAway = 0;
    for (var i = 0; i < width; i++) {
      final m = margins[row * width + i], t = totals[row * width + i];
      if ((t + m).isOdd || m.abs() > t) {
        throw const FormatException('Missing full-population checkpoints.');
      }
      final h = (t + m) ~/ 2, a = (t - m) ~/ 2;
      if (i > 0 && (h < lastHome || a < lastAway)) {
        throw const FormatException('Nonmonotone retained score.');
      }
      if (h > 0x3fff || a > 0x3fff) {
        throw const FormatException('A retained score is out of range.');
      }
      lastHome = h;
      lastAway = a;
    }
    if (row < sample.length) {
      final shown = sample[row] as List;
      final sm = shown[0] as List, st = shown[1] as List;
      var same = sm.length == width && st.length == width;
      for (var i = 0; same && i < width; i++) {
        same =
            sm[i] == margins[row * width + i] &&
            st[i] == totals[row * width + i];
      }
      if (!same) {
        throw const FormatException(
          'Market and displayed paths do not share row identities.',
        );
      }
    }
    final last = row * width + width - 1;
    counts[0].update(margins[last], (c) => c + 1, ifAbsent: () => 1);
    counts[1].update(totals[last], (c) => c + 1, ifAbsent: () => 1);
  }
  final distributions = expected['distributions'] as List;
  for (var metric = 0; metric < 2; metric++) {
    final admitted = distributions[metric] as List;
    if (counts[metric].length != admitted.length ||
        admitted.any((m) => counts[metric][m[0]] != m[1])) {
      throw const FormatException(
        'Population outcomes disagree with admitted marginals.',
      );
    }
  }
  return {
    'columns': ForecastColumns.fromShape(
      {'length': n, 'keys': keys, 'widths': widths},
      margins: margins,
      totals: totals,
      values16: values16,
      values32: values32,
    ),
    'measures': measures,
    'references': j['references'],
    'unsupported': j['unsupported'],
    'identities': j['identities'],
    'sourceSha256': j['populationSha256'],
  };
}
