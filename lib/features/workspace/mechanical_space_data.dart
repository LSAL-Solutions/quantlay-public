import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import '../explorer/explorer_bundle.dart';
import '../../platform/main_thread_decode.dart';

const mechanicalForces = [
  'restoring',
  'circulation',
  'damping',
  'gyroscopic',
  'memory_stencil',
  'native_source',
  'affine',
];

/// A field's own layout. A native field omits it and reads the native law's
/// eight response coordinates and seven forces; the trajectory model's field
/// names its six play-state coordinates and its terms, and its own words.
int mechanicalCoordinates(Map source) =>
    (source['coordinates'] as List?)?.length ?? 8;
List<String> mechanicalTerms(Map source) =>
    (source['forces'] as List?)?.cast<String>() ?? mechanicalForces;
int mechanicalStride(Map source) =>
    3 + 2 * mechanicalCoordinates(source) + mechanicalTerms(source).length;

Future<Map<String, dynamic>> loadMechanicalSpace(AssetBundle assets) async {
  final index = decodeJson(
    await assets.loadString('assets/model/mechanical_space_index.json'),
  ) as Map;
  if (index['object'] != 'QuantlayMechanicalSpaceIndexV1' ||
      index['path'] != 'mechanical_space.json') {
    throw const FormatException('Unknown mechanical field index.');
  }
  final data = await assets.load('assets/model/mechanical_space.json');
  final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  if (sha256.convert(bytes).toString() != index['sha256']) {
    throw const FormatException('Mechanical field source changed.');
  }
  return decodeJson(utf8.decode(bytes)) as Map<String, dynamic>;
}

/// A bounded read of the same world's original rows, not a fitted geometry.
///
/// The saved weeks bundled with the app carry their field in the app.
class MechanicalArchive {
  MechanicalArchive._(this.source, this.gameId, this.records);
  final Map<String, dynamic> source;
  final String gameId;
  final Float64List records;
  static const stride = 26;

  static Future<MechanicalArchive> load(
    AssetBundle assets,
    ExplorerMember member,
  ) async {
    final source = await loadMechanicalSpace(assets);
    final world = source['games'][member.gameId] as Map?;
    if (world == null ||
        world['worldRef'] != member.worldRef ||
        world['populationRef'] != member.populationRef) {
      throw const FormatException('The field belongs to another saved world.');
    }
    final ref = world['records'] as Map;
    if (ref['path'] != 'mechanical_rows_${member.gameId}.bin' ||
        ref['encoding'] != 'FLOAT64_LE' ||
        ref['stride'] != stride) {
      throw const FormatException('Unknown mechanical row encoding.');
    }
    final data = await assets.load('assets/model/${ref['path']}');
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    return admit(source, member.gameId, bytes);
  }

  /// Checks the rows against the world that names them and keeps them.
  static MechanicalArchive admit(
    Map<String, dynamic> source,
    String gameId,
    Uint8List bytes,
  ) {
    final world = source['games'][gameId] as Map;
    final ref = world['records'] as Map;
    final width = mechanicalStride(source), k = mechanicalCoordinates(source);
    if (sha256.convert(bytes).toString() != ref['sha256'] ||
        bytes.length != (ref['count'] as int) * width * 8) {
      throw const FormatException('The mechanical row source changed.');
    }
    final data = ByteData.sublistView(bytes);
    final records = Float64List(bytes.length ~/ 8);
    for (var i = 0; i < records.length; i++) {
      records[i] = data.getFloat64(i * 8, Endian.little);
      if (!records[i].isFinite) {
        throw const FormatException('Non-finite mechanical response.');
      }
    }
    var previous = -1;
    for (var i = 0; i < records.length; i += width) {
      final row = records[i], side = records[i + 1];
      if (row != row.roundToDouble() ||
          row <= previous ||
          row >= (world['populationSize'] as int) ||
          (side != 0 && side != 1) ||
          records[i + 2] <= 0 ||
          records.getRange(i + 3 + 2 * k, i + width).any((v) => v < 0)) {
        throw const FormatException('Invalid mechanical row identity.');
      }
      previous = row.toInt();
    }
    return MechanicalArchive._(source, gameId, records);
  }

  MechanicalSpaceData select(bool home, {Set<int>? ordinals}) {
    final world = source['games'][gameId] as Map;
    final full = world['sides'][home ? '0' : '1'] as Map?;
    final k = mechanicalCoordinates(source), terms = mechanicalTerms(source);
    final width = mechanicalStride(source);
    final chosen = <int>[];
    for (var i = 0; i < records.length; i += width) {
      if (records[i + 1] == (home ? 0 : 1) &&
          (ordinals == null || ordinals.contains(records[i].toInt()))) {
        chosen.add(i);
      }
    }
    final ref = List.filled(k, 0.0), now = List.filled(k, 0.0);
    final forces = List.filled(terms.length, 0.0);
    final meanRef = List.filled(k, 0.0), meanNow = List.filled(k, 0.0);
    final ids = ByteData(chosen.length * 8);
    final projectedRef = <Offset>[], projectedNow = <Offset>[];
    final projection = (source['projection']['matrix'] as List)
        .map(MechanicalSpaceData.doubles)
        .toList();
    var contrast = 0.0;
    for (var row = 0; row < chosen.length; row++) {
      final i = chosen[row];
      // Ordinals fit uint32; the upper four bytes are zero. This is the same
      // canonical little-endian int64 digest used by the source exporter.
      ids.setUint32(row * 8, records[i].toInt(), Endian.little);
      var rx = 0.0, ry = 0.0, nx = 0.0, ny = 0.0;
      for (var j = 0; j < k; j++) {
        final a = records[i + 3 + j], b = records[i + 3 + k + j];
        ref[j] += a * a;
        now[j] += b * b;
        meanRef[j] += a;
        meanNow[j] += b;
        contrast += (b - a) * (b - a);
        rx += projection[0][j] * a;
        ry += projection[1][j] * a;
        nx += projection[0][j] * b;
        ny += projection[1][j] * b;
      }
      projectedRef.add(Offset(rx, ry));
      projectedNow.add(Offset(nx, ny));
      for (var j = 0; j < terms.length; j++) {
        forces[j] += records[i + 3 + 2 * k + j];
      }
    }
    final n = chosen.length, divisor = math.max(1, n);
    final summary = <String, dynamic>{
      'count': n,
      'rowDigest': sha256.convert(ids.buffer.asUint8List()).toString(),
      'rmsReference': ref.map((v) => math.sqrt(v / divisor)).toList(),
      'rmsCurrent': now.map((v) => math.sqrt(v / divisor)).toList(),
      'meanReference': meanRef.map((v) => v / divisor).toList(),
      'meanCurrent': meanNow.map((v) => v / divisor).toList(),
      'contrastRms': math.sqrt(contrast / divisor),
      'forces': [
        for (var j = 0; j < terms.length; j++)
          {'name': terms[j], 'rms': math.sqrt(forces[j] / divisor)},
      ],
      // The coordinate window stays fixed when the question changes.
      'mesh': n < 10 || full?['mesh'] == null
          ? null
          : _mesh(projectedRef, projectedNow, full!['mesh'] as Map),
    };
    return MechanicalSpaceData(source, gameId, home, selectedSide: summary);
  }
}

/// Display interpolation only. The native force solve happens in all eight
/// coordinates before this projection; this is not a second physical model.
Map<String, dynamic>? _mesh(
  List<Offset> reference,
  List<Offset> current,
  Map frame,
) {
  final lower = MechanicalSpaceData.doubles(frame['lower']);
  final upper = MechanicalSpaceData.doubles(frame['upper']);
  final extent = Offset(upper[0] - lower[0], upper[1] - lower[1]);
  if (extent.dx <= 0 || extent.dy <= 0) return null;
  Offset normalized(Offset p) =>
      Offset((p.dx - lower[0]) / extent.dx, (p.dy - lower[1]) / extent.dy);
  final positions = reference.map(normalized).toList();
  final delta = [
    for (var i = 0; i < reference.length; i++)
      Offset(
        (current[i].dx - reference[i].dx) / extent.dx,
        (current[i].dy - reference[i].dy) / extent.dy,
      ),
  ];
  const columns = 25, rows = 13, bandwidth = .24;
  final displacement = <Offset>[];
  var maximum = 0.0;
  for (var y = 0; y < rows; y++) {
    for (var x = 0; x < columns; x++) {
      final p = Offset(x / (columns - 1), y / (rows - 1));
      var weight = 0.0, dx = 0.0, dy = 0.0;
      for (var i = 0; i < reference.length; i++) {
        final d = p - positions[i];
        final w = math.exp(-d.distanceSquared / (2 * bandwidth * bandwidth));
        weight += w;
        dx += w * delta[i].dx;
        dy += w * delta[i].dy;
      }
      if (weight < 1e-200) return null;
      final d = Offset(dx / weight, dy / weight);
      displacement.add(d);
      maximum = math.max(maximum, d.distance);
    }
  }
  List<Offset> warped(double gain) => [
    for (var y = 0; y < rows; y++)
      for (var x = 0; x < columns; x++)
        Offset(x / (columns - 1), y / (rows - 1)) +
            displacement[y * columns + x] * gain,
  ];
  double minimumJacobian(List<Offset> p) {
    var minimum = double.infinity;
    for (var y = 0; y < rows - 1; y++) {
      for (var x = 0; x < columns - 1; x++) {
        final i = y * columns + x;
        final bottom = (p[i + 1] - p[i]) * (columns - 1);
        final top = (p[i + columns + 1] - p[i + columns]) * (columns - 1);
        final left = (p[i + columns] - p[i]) * (rows - 1);
        final right = (p[i + columns + 1] - p[i + 1]) * (rows - 1);
        for (final h in [bottom, top]) {
          for (final v in [left, right]) {
            minimum = math.min(minimum, h.dx * v.dy - h.dy * v.dx);
          }
        }
      }
    }
    return minimum;
  }

  var gain = math.min(
    (frame['gain'] as num).toDouble(),
    .14 / math.max(maximum, 1e-12),
  );
  var points = warped(gain), jacobian = minimumJacobian(warped(gain));
  while (jacobian < .35) {
    gain *= .5;
    points = warped(gain);
    jacobian = minimumJacobian(points);
  }
  return {
    ...frame,
    'gain': gain,
    'minimumJacobian': jacobian,
    'points': [
      for (final p in points) [p.dx, p.dy],
    ],
  };
}

/// All four pictures use the same paired states and the same eight responses.
class MechanicalSpaceData {
  MechanicalSpaceData(
    Map<String, dynamic> source,
    String game,
    bool home, {
    Map<String, dynamic>? selectedSide,
  }) : world = Map<String, dynamic>.from(source['games'][game] as Map),
       projection = Map<String, dynamic>.from(source['projection'] as Map),
       release = source['releaseSha256'] as String,
       coordinates = [
         for (final c in (source['coordinates'] as List?) ??
             List.generate(8, (i) => 'a${i + 1}'))
           c as String,
       ],
       law = source['law'] is Map
           ? Map<String, dynamic>.from(source['law'] as Map)
           : null {
    // The native world's field, or the trajectory model's own (its world
    // reference is the trajectory forecast's, and it names its law).
    final ref = world['worldRef'] as String;
    if (source['object'] != 'QuantlayMechanicalSpaceV1' ||
        world['gameId'] != game ||
        !(ref.startsWith('mechanical-world:') ||
            (ref.startsWith('trajectory-world:') && law != null)) ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(release)) {
      throw const FormatException('Mechanical world identity mismatch.');
    }
    final value = selectedSide ?? world['sides'][home ? '0' : '1'];
    if (value == null) {
      throw const FormatException(
        'No supported interior sample for this side.',
      );
    }
    side = Map<String, dynamic>.from(value as Map);
    reference = doubles(side['rmsReference']);
    current = doubles(side['rmsCurrent']);
    if (reference.length != coordinates.length ||
        current.length != coordinates.length ||
        count < 0 ||
        [...reference, ...current].any((v) => !v.isFinite || v < 0)) {
      throw const FormatException('Incomplete mechanical response.');
    }
    final m = side['mesh'];
    if (m != null) {
      mesh = Map<String, dynamic>.from(m as Map);
      points = [
        for (final p in mesh!['points'] as List)
          Offset((p[0] as num).toDouble(), (p[1] as num).toDouble()),
      ];
      if (points.length != columns * rows ||
          columns < 2 ||
          rows < 2 ||
          points.any((p) => !p.dx.isFinite || !p.dy.isFinite) ||
          gain <= 0 ||
          gain > 1 ||
          (mesh!['minimumJacobian'] as num) <= 0) {
        throw const FormatException('Invalid mechanical display mesh.');
      }
    }
  }
  final Map<String, dynamic> world, projection;
  final String release;

  /// The coordinates' names: the native field's a1–a8, or the play state's.
  final List<String> coordinates;

  /// The field's own words (the trajectory model's), or null for the native
  /// law's.
  final Map<String, dynamic>? law;
  String? lawText(String key) => law?[key] as String?;
  late final Map<String, dynamic> side;
  late final List<double> reference, current;
  Map<String, dynamic>? mesh;
  List<Offset> points = const [];
  static List<double> doubles(dynamic values) => [
    for (final v in values as List) (v as num).toDouble(),
  ];
  int get count => side['count'] as int;
  int get columns => mesh?['columns'] as int? ?? 0;
  int get rows => mesh?['rows'] as int? ?? 0;
  double get gain => (mesh?['gain'] as num?)?.toDouble() ?? 0;
  int get dominant {
    var best = 0;
    for (var i = 1; i < coordinates.length; i++) {
      if (delta(i).abs() > delta(best).abs()) best = i;
    }
    return best;
  }

  double delta(int i) => current[i] - reference[i];
  String get finding => law == null
      ? 'The largest response change is on coordinate ${dominant + 1}: '
            '${mechanicalNumber(reference[dominant])} → ${mechanicalNumber(current[dominant])}.'
      : 'The largest change is in ${coordinates[dominant]}: '
            '${mechanicalNumber(reference[dominant])} → ${mechanicalNumber(current[dominant])}.';
}

String mechanicalNumber(num value) {
  final a = value.abs();
  return a >= 10000 || (a > 0 && a < .01)
      ? value.toStringAsExponential(1)
      : value.toStringAsFixed(a < 10 ? 2 : 1);
}
