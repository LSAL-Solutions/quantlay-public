import 'dart:convert';

/// One bounded, immutable live readout document. References are relative to
/// this game's live folder, or name that exact folder on the same origin.
class LiveReadoutRef {
  const LiveReadoutRef({
    required this.path,
    required this.sha256,
    required this.bytes,
    required this.forecastDigest,
    required this.stateRevision,
    required this.rowsCount,
  });
  final String path, sha256, forecastDigest;
  final int bytes, stateRevision, rowsCount;
  static const maxBytes = 512 * 1024;

  static LiveReadoutRef decode(
    Map value, {
    required String gameId,
    required String forecastDigest,
    required int stateRevision,
  }) {
    final path = value['path'], sha = value['sha256'];
    final bytes = value['bytes'], rows = value['rowsCount'];
    if (path is! String ||
        sha is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(sha) ||
        bytes is! int ||
        bytes < 1 ||
        bytes > maxBytes ||
        rows is! int ||
        rows < 0 ||
        (value.containsKey('forecastDigest') &&
            value['forecastDigest'] != forecastDigest) ||
        (value.containsKey('stateRevision') &&
            value['stateRevision'] != stateRevision)) {
      throw const FormatException('Invalid live readout reference.');
    }
    final resolved = liveReadoutPath(path, gameId);
    if (!RegExp(
      '^(?:${RegExp.escape(forecastDigest)}-)?${RegExp.escape(stateRevision.toString())}\\.readouts(?:\\.[0-9]+)?\\.json\$',
    ).hasMatch(resolved.split('/').last)) {
      throw const FormatException(
        'Live readout reference names another state.',
      );
    }
    return LiveReadoutRef(
      path: resolved,
      sha256: sha,
      bytes: bytes,
      forecastDigest: forecastDigest,
      stateRevision: stateRevision,
      rowsCount: rows,
    );
  }
}

String liveReadoutPath(String path, String gameId) {
  final uri = Uri.tryParse(path);
  if (uri == null ||
      uri.hasScheme ||
      uri.hasAuthority ||
      uri.hasQuery ||
      uri.hasFragment ||
      path.contains('%') ||
      path.contains('\\')) {
    throw const FormatException('Invalid live readout path.');
  }
  final normalized = path.startsWith('/') ? path.substring(1) : path;
  final result = normalized.contains('/')
      ? normalized
      : 'live/$gameId/$normalized';
  if (!result.startsWith('live/$gameId/') ||
      result.split('/').length != 3 ||
      result.split('/').any((s) => s.isEmpty || s.startsWith('.')) ||
      !RegExp(r'^[A-Za-z0-9_./-]+$').hasMatch(result)) {
    throw const FormatException('Live readout path names another game.');
  }
  return result;
}

/// Canonical identity of an exact single market clause. No implied opposite
/// side, line interpolation, conditional clauses, or joint products occur here.
String? liveClauseKey(Map value) {
  const fields = {
    'species',
    'entity',
    'period',
    'line',
    'comparator',
    'settlement',
  };
  if (!value.keys.toSet().containsAll(fields) ||
      value.keys.any((key) => !fields.contains(key))) {
    return null;
  }
  for (final field in fields.where((f) => f != 'line')) {
    if (value[field] is! String || (value[field] as String).isEmpty) {
      return null;
    }
  }
  final line = value['line'];
  if (line is! num || !line.isFinite) return null;
  return jsonEncode([
    value['species'],
    value['entity'],
    value['period'],
    line.toDouble(),
    value['comparator'],
    value['settlement'],
  ]);
}

typedef LiveReadoutPage = ({String entity, String period, LiveReadoutRef ref});

List<LiveReadoutPage> decodeLiveReadoutIndex(
  Map json, {
  required String gameId,
  required LiveReadoutRef ref,
}) {
  _identity(json, 'QuantlayLiveReadoutIndexV1', gameId, ref);
  final pages = json['pages'];
  if (pages is! List) {
    throw const FormatException('Live readout index lacks pages.');
  }
  final result = <LiveReadoutPage>[], keys = <String>{};
  var count = 0;
  for (final page in pages) {
    if (page is! Map ||
        page['entity'] is! String ||
        page['period'] is! String ||
        (page['entity'] as String).isEmpty ||
        (page['period'] as String).isEmpty ||
        !keys.add(jsonEncode([page['entity'], page['period']]))) {
      throw const FormatException('Invalid or repeated live readout page.');
    }
    final pointer = LiveReadoutRef.decode(
      page,
      gameId: gameId,
      forecastDigest: ref.forecastDigest,
      stateRevision: ref.stateRevision,
    );
    if (pointer.path == ref.path) {
      throw const FormatException('A live index cannot be its own page.');
    }
    count += pointer.rowsCount;
    result.add((
      entity: page['entity'] as String,
      period: page['period'] as String,
      ref: pointer,
    ));
  }
  if (count != ref.rowsCount) {
    throw const FormatException('Live index count differs.');
  }
  return List.unmodifiable(result);
}

Map<String, int?> decodeLiveReadoutPage(
  Map json, {
  required String gameId,
  required LiveReadoutPage page,
}) {
  _identity(json, 'QuantlayLiveReadoutsV1', gameId, page.ref);
  final rows = json['rows'];
  if (rows is! List || rows.length != page.ref.rowsCount) {
    throw const FormatException('Live readout page count differs.');
  }
  final result = <String, int?>{};
  for (final row in rows) {
    if (row is! Map ||
        row['entity'] != page.entity ||
        row['period'] != page.period ||
        row['status'] is! String ||
        (row['status'] as String).isEmpty) {
      throw const FormatException('Invalid live readout row.');
    }
    final key = liveClauseKey({
      for (final field in [
        'species',
        'entity',
        'period',
        'line',
        'comparator',
        'settlement',
      ])
        field: row[field],
    });
    final value = row['value'];
    if (key == null ||
        result.containsKey(key) ||
        (value != null && (value is! int || value < 0 || value > 100))) {
      throw const FormatException('Invalid or repeated live readout count.');
    }
    result[key] = value as int?;
  }
  return Map.unmodifiable(result);
}

void _identity(Map json, String object, String gameId, LiveReadoutRef ref) {
  if (json['object'] != object ||
      json['gameId'] != gameId ||
      json['stateRevision'] != ref.stateRevision ||
      json['forecastDigest'] != ref.forecastDigest) {
    throw const FormatException(
      'Live readout document names another forecast.',
    );
  }
}
