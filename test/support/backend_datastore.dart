import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quantlay/platform/quantlay_datastore.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The backend's data API as the app reaches it, in this process: each `api` view's rows, answered as PostgREST
/// answers a select: its filters (`eq`, `neq`, `lt`, `lte`, `gt`, `gte`, `like`, `is`, `in`, `not.is`), its order and
/// its page (`offset`, `limit`). A test puts the rows; [requests] records what was asked.
class BackendStandIn {
  BackendStandIn([Map<String, List<Map<String, dynamic>>>? tables]) {
    tables?.forEach(put);
  }

  /// The rows exported from a local backend in `test/fixtures/backend/<name>.json` (week 5's real forecasts; the
  /// book lines are stand-ins).
  factory BackendStandIn.fixture(String name) {
    final data = jsonDecode(File('test/fixtures/backend/$name.json').readAsStringSync()) as Map<String, dynamic>;
    return BackendStandIn({
      for (final e in data.entries) e.key: [for (final r in e.value as List) Map<String, dynamic>.from(r as Map)],
    });
  }

  static const key = 'test-backend-key';
  final _tables = <String, List<Map<String, dynamic>>>{};
  final requests = <Uri>[];

  /// Every request answers with this status; anything but 200 is an outage.
  int status = 200;

  /// Runs before a request is answered: a test holds a view's answer back.
  Future<void> Function(http.Request request)? beforeAnswer;

  void put(String view, List<Map<String, dynamic>> rows) => _tables[view] = [...rows];
  List<Map<String, dynamic>> rows(String view) => _tables[view] ?? const [];

  late final SupabaseClient client = SupabaseClient('https://quantlay.example/backend', key,
      httpClient: MockClient(_answer), accessToken: () async => key,
      postgrestOptions: QuantlayDatastore.postgrestOptions, authOptions: QuantlayDatastore.authOptions);

  Future<SupabaseClient> get datastore => Future.value(client);

  Future<http.Response> _answer(http.Request request) async {
    requests.add(request.url);
    await beforeAnswer?.call(request);
    http.Response answer(String body, int code) => http.Response(body, code, request: request,
        headers: {'content-type': 'application/json; charset=utf-8'});
    if (status != 200) return answer('{"message": "unavailable"}', status);
    if (request.headers['Accept-Profile'] != 'api') {
      return answer('{"code": "PGRST106", "message": "Invalid schema"}', 406);
    }
    final segments = request.url.pathSegments;
    final at = segments.indexOf('v1');
    if (at < 0 || at + 1 >= segments.length) return answer('{"message": "not found"}', 404);
    final view = segments[at + 1];
    final query = request.url.queryParametersAll;
    var found = rows(view).where((row) => query.entries.every((e) => _reserved.contains(e.key) ||
        e.value.every((condition) => _matches(row[e.key], condition)))).toList();
    for (final order in (query['order'] ?? const <String>[]).expand((o) => o.split(',')).toList().reversed) {
      final [column, ...how] = order.split('.');
      final descending = how.contains('desc');
      found.sort((a, b) {
        final c = _compare(a[column], b[column]);
        return descending ? -c : c;
      });
    }
    final offset = int.tryParse(query['offset']?.first ?? '') ?? 0;
    final limit = int.tryParse(query['limit']?.first ?? '');
    found = found.skip(offset).take(limit ?? found.length).toList();
    return answer(jsonEncode(found), 200);
  }

  static const _reserved = {'select', 'order', 'offset', 'limit'};

  static int _compare(Object? a, Object? b) {
    if (a == null) return b == null ? 0 : 1;
    if (b == null) return -1;
    if (a is num && b is num) return a.compareTo(b);
    return '$a'.compareTo('$b');
  }

  static bool _matches(Object? value, String condition) {
    final negated = condition.startsWith('not.');
    final c = negated ? condition.substring(4) : condition;
    final dot = c.indexOf('.');
    final op = c.substring(0, dot), operand = c.substring(dot + 1);
    final result = switch (op) {
      'eq' => '$value' == operand || (value is bool && '$value' == operand),
      'neq' => '$value' != operand,
      'lt' => _compare(value, num.tryParse(operand) ?? operand) < 0,
      'lte' => _compare(value, num.tryParse(operand) ?? operand) <= 0,
      'gt' => _compare(value, num.tryParse(operand) ?? operand) > 0,
      'gte' => _compare(value, num.tryParse(operand) ?? operand) >= 0,
      'like' => RegExp('^${RegExp.escape(operand).replaceAll('%', '.*').replaceAll('_', '.')}\$').hasMatch('$value'),
      'is' => switch (operand) { 'null' => value == null, 'true' => value == true, 'false' => value == false, _ => false },
      'in' => operand.substring(1, operand.length - 1).split(',').map((v) => v.replaceAll('"', '')).contains('$value'),
      _ => throw UnsupportedError('filter $op'),
    };
    return negated ? !result : result;
  }
}
