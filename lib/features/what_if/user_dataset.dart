import 'dart:convert';

import 'package:crypto/crypto.dart';

/// A local file is evidence to propose, never an executable world update.
class UserDataset {
  UserDataset._(this.name, this.digest, this.columns, this.rows);
  static const maxBytes = 512 * 1024;
  static const maxRows = 2000;
  final String name, digest;
  final List<String> columns;
  final List<Map<String, String>> rows;
  factory UserDataset.parse(String name, String raw) {
    final bytes = utf8.encode(raw);
    if (bytes.isEmpty || bytes.length > maxBytes) {
      throw const FormatException('Use a CSV or JSON file up to 512 KB.');
    }
    final source = raw.replaceFirst('\uFEFF', '').trim();
    late List<String> columns;
    late List<Map<String, String>> rows;
    if (source.startsWith('[')) {
      final j = jsonDecode(source);
      if (j is! List ||
          j.isEmpty ||
          j.length > maxRows ||
          j.any((r) => r is! Map<String, dynamic>)) {
        throw const FormatException(
          'JSON must be a nonempty array of up to 2,000 flat records.',
        );
      }
      columns = j
          .expand((r) => (r as Map<String, dynamic>).keys)
          .toSet()
          .toList();
      rows = j
          .map((r) => {for (final key in columns) key: _cell(r[key])})
          .toList();
    } else {
      final records = _csv(source);
      if (records.length < 2 || records.length > maxRows + 1) {
        throw const FormatException(
          'CSV needs a header and 1–2,000 data rows.',
        );
      }
      columns = records.first.map((v) => v.trim()).toList();
      if (records.skip(1).any((r) => r.length != columns.length)) {
        throw const FormatException(
          'Every CSV row must have the same number of fields as the header.',
        );
      }
      rows = records
          .skip(1)
          .map(
            (r) => {for (var i = 0; i < columns.length; i++) columns[i]: r[i]},
          )
          .toList();
    }
    if (columns.isEmpty ||
        columns.length > 40 ||
        columns.any((c) => c.isEmpty || c.length > 100) ||
        columns.toSet().length != columns.length) {
      throw const FormatException(
        'Use 1–40 unique, named columns (up to 100 characters each).',
      );
    }
    return UserDataset._(
      name,
      sha256.convert(bytes).toString(),
      List.unmodifiable(columns),
      List.unmodifiable(rows.map((r) => Map<String, String>.unmodifiable(r))),
    );
  }
  static String _cell(dynamic v) {
    if (v is Map || v is List) {
      throw const FormatException('Flatten nested JSON fields before mapping.');
    }
    final s = v?.toString() ?? '';
    if (s.length > 4000) {
      throw const FormatException(
        'A field is too long (4,000 character limit).',
      );
    }
    return s;
  }

  static List<List<String>> _csv(String text) {
    final rows = <List<String>>[];
    var row = <String>[], field = StringBuffer();
    var quoted = false, closed = false;
    void cell() {
      row.add(_cell(field.toString()));
      field = StringBuffer();
      closed = false;
    }

    void record() {
      cell();
      rows.add(row);
      row = [];
    }

    for (var i = 0; i < text.length; i++) {
      final c = text[i];
      if (quoted) {
        if (c == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            field.write('"');
            i++;
          } else {
            quoted = false;
            closed = true;
          }
        } else {
          field.write(c);
        }
      } else if (c == '"' && field.isEmpty && !closed) {
        quoted = true;
      } else if (c == ',') {
        cell();
      } else if (c == '\n' || c == '\r') {
        if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
        record();
      } else {
        if (closed || c == '"') {
          throw const FormatException('Malformed quoted CSV field.');
        }
        field.write(c);
      }
    }
    if (quoted) {
      throw const FormatException('A quoted CSV field is not closed.');
    }
    if (field.isNotEmpty || row.isNotEmpty || closed) record();
    return rows;
  }
}

enum DataConcept {
  ignore,
  team,
  player,
  game,
  observedAt,
  availableAt,
  metric,
  value,
  unit,
  opponent,
  week,
  season,
}

extension DataConceptLabel on DataConcept {
  String get label => switch (this) {
    DataConcept.ignore => 'Leave unmapped',
    DataConcept.team => 'Team identity',
    DataConcept.player => 'Player identity',
    DataConcept.game => 'Game identity',
    DataConcept.observedAt => 'Observed at (ISO 8601)',
    DataConcept.availableAt => 'Available at (ISO 8601)',
    DataConcept.metric => 'Measurement name',
    DataConcept.value => 'Measurement value',
    DataConcept.unit => 'Unit',
    DataConcept.opponent => 'Opponent',
    DataConcept.week => 'Week',
    DataConcept.season => 'Season',
  };
}

class DataProposal {
  DataProposal({
    required this.id,
    required this.fileName,
    required this.digest,
    required this.rowCount,
    required this.columns,
    required this.mapping,
    required this.source,
    required this.context,
    required this.unit,
    required this.missingPolicy,
    required this.matchupId,
    required this.preview,
  });
  factory DataProposal.fromJson(Map<String, dynamic> j) => DataProposal(
    id: j['id'] as String,
    fileName: j['fileName'] as String,
    digest: j['digest'] as String,
    rowCount: j['rowCount'] as int,
    columns: List<String>.from(j['columns']),
    mapping: (j['mapping'] as Map<String, dynamic>).map(
      (k, v) => MapEntry(k, DataConcept.values.byName(v as String)),
    ),
    source: j['source'] as String,
    context: j['context'] as String,
    unit: j['unit'] as String,
    missingPolicy: j['missingPolicy'] as String,
    matchupId: j['matchupId'] as String,
    preview: (j['preview'] as List)
        .map((r) => Map<String, String>.from(r as Map))
        .toList(),
  );
  final String id,
      fileName,
      digest,
      source,
      context,
      unit,
      missingPolicy,
      matchupId;
  final int rowCount;
  final List<String> columns;
  final Map<String, DataConcept> mapping;
  final List<Map<String, String>> preview;
  Map<String, dynamic> toJson() => {
    'id': id,
    'fileName': fileName,
    'digest': digest,
    'rowCount': rowCount,
    'columns': columns,
    'mapping': mapping.map((k, v) => MapEntry(k, v.name)),
    'source': source,
    'context': context,
    'unit': unit,
    'missingPolicy': missingPolicy,
    'matchupId': matchupId,
    'preview': preview,
    'status': 'awaiting_harness_validation',
    'appliedToBaseline': false,
  };
  static List<String> validate(
    UserDataset data,
    Map<String, DataConcept> mapping, {
    required String source,
    required String context,
    required String unit,
  }) {
    final errors = <String>[];
    final concepts = mapping.values
        .where((v) => v != DataConcept.ignore)
        .toList();
    if (mapping.keys.any((k) => !data.columns.contains(k))) {
      errors.add('Mapping contains an unknown column.');
    }
    if (concepts.length != concepts.toSet().length) {
      errors.add('Map each world concept only once.');
    }
    if (!concepts.contains(DataConcept.team) &&
        !concepts.contains(DataConcept.player) &&
        !concepts.contains(DataConcept.game)) {
      errors.add('Map a team, player, or game identity.');
    }
    for (final concept in [
      DataConcept.metric,
      DataConcept.value,
      DataConcept.observedAt,
      DataConcept.availableAt,
    ]) {
      if (!concepts.contains(concept)) {
        errors.add('Map ${concept.label.toLowerCase()}.');
      }
    }
    if (!concepts.contains(DataConcept.unit) && unit.trim().isEmpty) {
      errors.add('Provide a unit or map its column.');
    }
    if (source.trim().isEmpty || context.trim().isEmpty) {
      errors.add('Add the source and what this data represents.');
    }
    for (final entry in mapping.entries) {
      final values = data.rows
          .map((r) => r[entry.key] ?? '')
          .where((s) => s.isNotEmpty);
      if (entry.value == DataConcept.value &&
          values.any((s) => !(double.tryParse(s)?.isFinite ?? false))) {
        errors.add('${entry.key} contains a nonnumeric measurement.');
      }
      if ((entry.value == DataConcept.observedAt ||
              entry.value == DataConcept.availableAt) &&
          values.any(
            (s) =>
                DateTime.tryParse(s) == null ||
                !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(s),
          )) {
        errors.add('${entry.key} needs ISO timestamps with a timezone.');
      }
    }
    return errors;
  }
}
