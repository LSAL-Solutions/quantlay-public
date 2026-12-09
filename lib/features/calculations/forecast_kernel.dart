import 'forecast_columns.dart';
import 'forecast_population.dart';

import 'dart:convert';
import 'dart:typed_data';

/// Pure calculation code shared by the browser worker, native isolate and
/// fallback. No Flutter, DOM, rendering, simulation or network dependencies.
class ForecastKernel {
  final _datasets = <String, ForecastDataset>{};

  /// Keeps the [limit] most recent datasets. The page sends its limit with
  /// every registration, so both sides of the worker boundary evict alike.
  void _retain(String snapshot, ForecastDataset data, int limit) {
    _datasets.remove(snapshot);
    _datasets[snapshot] = data;
    while (_datasets.length > limit) {
      _datasets.remove(_datasets.keys.first);
    }
  }

  Map<String, dynamic> handle(Map<String, dynamic> request) {
    final snapshot = request['snapshot'] as String;
    final limit = request['retain'] as int? ?? 4;
    if (request['operation'] == 'decodePopulation') {
      final raw = request['bytes'];
      final rawColumns = request['columnsBytes'];
      final data = decodeForecastPopulation(
        // A byte view reaches the browser's native text decoder; a cast
        // wrapper would force a second full copy of the source first.
        raw is Uint8List ? raw : Uint8List.fromList((raw as List).cast<int>()),
        request['digest'] as String,
        request['expected'] as Map<String, dynamic>,
        columns: rawColumns == null
            ? null
            : rawColumns is Uint8List
            ? rawColumns
            : Uint8List.fromList((rawColumns as List).cast<int>()),
        columnsDigest: request['columnsDigest'] as String?,
      );
      _retain(
        '$snapshot:${data['sourceSha256']}',
        ForecastDataset(data['columns'] as ForecastColumns),
        limit,
      );
      return data;
    }
    if (request['operation'] == 'load') {
      _retain(
        snapshot,
        ForecastDataset(request['columns'] as ForecastColumns),
        limit,
      );
      return {'loaded': snapshot};
    }
    final data = _datasets.remove(snapshot);
    if (data == null) throw StateError('Forecast is not loaded: $snapshot');
    _datasets[snapshot] = data;
    if (request['operation'] == 'batch') {
      return {
        'results': [
          for (final r in request['requests'] as List)
            data.calculate(r as Map<String, dynamic>),
        ],
      };
    }
    return data.calculate(request['request'] as Map<String, dynamic>);
  }
}

class ForecastDataset {
  ForecastDataset(this.rows);

  /// The population's typed storage. Measure columns are served as views of
  /// it; derived columns are computed once into 32-bit storage.
  final ForecastColumns rows;
  final _columns = <String, List<int?>>{};
  final _results = <String, Map<String, dynamic>>{};
  int get length => rows.length;
  static String measureKey(Map<String, dynamic> d) =>
      jsonEncode([d['species'], d['entity'], d['period']]);
  static String queryKey(Map<String, dynamic> q, List<int>? cohort) =>
      jsonEncode([q, cohort]);
  void remember(Map<String, dynamic> result) {
    final key = result['key'] as String;
    _results.remove(key);
    _results[key] = result;
    while (_results.length > 64) {
      _results.remove(_results.keys.first);
    }
  }

  Map<String, dynamic>? cached(Map<String, dynamic> q, List<int>? cohort) =>
      _results[queryKey(q, cohort)];

  List<int?> column(Map<String, dynamic> d) =>
      _columns.putIfAbsent(measureKey(d), () {
        final species = d['species'], entity = d['entity'];
        ForecastColumn derived(int? Function(int row) value) =>
            ForecastColumn.generate(length, value);
        if (species == 'OVERTIME') {
          return derived((i) => rows.margin(i, 3) == 0 ? 1 : 0);
        }
        // Mirrors MarketPopulation.value: the same species, the same codes.
        const summed = {
          'PASS_RUSH_YARDS': ['PASS_YARDS', 'RUSH_YARDS'],
          'RUSH_RECEIVING_YARDS': ['RUSH_YARDS', 'RECEIVING_YARDS'],
          'PASS_RUSH_RECEIVING_YARDS': [
            'PASS_YARDS',
            'RUSH_YARDS',
            'RECEIVING_YARDS',
          ],
        };
        final parts = summed[species];
        if (parts != null) {
          final columns = [for (final s in parts) rows.measures['$s:$entity']];
          if (d['period'] != 'fullGame' || columns.any((c) => c == null)) {
            return derived((_) => null);
          }
          return derived((i) {
            var sum = 0;
            for (final c in columns) {
              final v = c![i];
              if (v == null) return null;
              sum += v;
            }
            return sum;
          });
        }
        if (!const {
          'TOTAL',
          'SPREAD',
          'MONEYLINE',
          'TEAM_TOTAL',
          'TOTAL_ODD',
          'BOTH_SCORE',
          'EXACT_SCORE',
          'HALF_FULL',
        }.contains(species)) {
          return rows.measures['$species:$entity'] ?? derived((_) => null);
        }
        if (species == 'HALF_FULL') {
          if (d['period'] != 'fullGame') return derived((_) => null);
          int state(int margin) => margin > 0
              ? 1
              : margin < 0
              ? 2
              : 0;
          return derived(
            (i) => state(rows.margin(i, 1)) * 10 + state(rows.margin(i, 4)),
          );
        }
        final (end, start) = switch (d['period']) {
          'fullGame' => (4, -1),
          'regulation' => (3, -1),
          'firstHalf' => (1, -1),
          'secondHalf' => (3, 1),
          'overtime' => (4, 3),
          'q1' => (0, -1),
          'q2' => (1, 0),
          'q3' => (2, 1),
          'throughQ3' => (2, -1),
          'q4' => (3, 2),
          _ => throw const FormatException('Unknown period.'),
        };
        return derived((i) {
          final margin =
              rows.margin(i, end) - (start < 0 ? 0 : rows.margin(i, start));
          final total =
              rows.total(i, end) - (start < 0 ? 0 : rows.total(i, start));
          final home = (total + margin) ~/ 2, away = (total - margin) ~/ 2;
          return switch (species) {
            'TOTAL' => total,
            'TEAM_TOTAL' => entity == 'H' ? home : away,
            'TOTAL_ODD' => total & 1,
            'BOTH_SCORE' => home > 0 && away > 0 ? 1 : 0,
            'EXACT_SCORE' => home * 1000 + away,
            _ => entity == 'H' ? margin : -margin,
          };
        });
      });

  // Outcome ordinals mirror MarketOutcome: win, loss, push, voided, unknown.
  static int outcome(Map<String, dynamic> d, int? value) {
    if (value == null) return 4;
    final line = d['line'] as num?;
    if ((d['settlement'] == 'pushAtLine' && value == line) ||
        (d['settlement'] == 'tiePush' && value == 0)) {
      return 2;
    }
    final win = switch (d['comparator']) {
      'over' => value > line!,
      'under' => value < line!,
      'atLeast' => value >= line!,
      'atMost' => value <= line!,
      'equals' => value == line!,
      'wins' => value > 0,
      _ => throw const FormatException('Unknown comparator.'),
    };
    return win ? 0 : 1;
  }

  Map<String, dynamic> calculate(Map<String, dynamic> request) {
    if (request['markets'] case final List markets) {
      // Count every contract against the same authoritative cohort, once.
      // Return compact counts; never send the dense dataset back to the UI.
      final selected = evaluate(request['query'] as Map<String, dynamic>, null);
      final cohort = unpack(selected['matching'] as String, length);
      return {
        'selected': cohort.length,
        'rows': [
          for (final raw in markets)
            _safeMarketReading(raw as Map<String, dynamic>, cohort),
        ],
      };
    }
    final q = request['query'] as Map<String, dynamic>;
    final cohort = (request['cohort'] as List?)?.cast<int>();
    final result = evaluate(q, cohort);
    final distributions = result['distributions'] as Map<String, dynamic>;
    for (final d
        in (request['measures'] as List? ?? const [])
            .cast<Map<String, dynamic>>()) {
      distributions.putIfAbsent(measureKey(d), () => distribution(result, d));
    }
    return result;
  }

  Map<String, dynamic> _safeMarketReading(
    Map<String, dynamic> definition,
    List<int> cohort,
  ) {
    try {
      return _marketReading(definition, cohort);
    } catch (_) {
      // An unavailable contract must not discard every other completed count.
      return {'error': 'This market could not be counted.'};
    }
  }

  Map<String, dynamic> _marketReading(
    Map<String, dynamic> d,
    List<int> cohort,
  ) {
    final values = column(d);
    var wins = 0, eligible = 0, pushes = 0;
    for (final i in cohort) {
      final result = outcome(d, values[i]);
      if (result == 0) wins++;
      if (result == 2) pushes++;
      if (result < 3) eligible++;
    }
    return {'count': wins, 'total': eligible, 'pushes': pushes};
  }

  Map<String, dynamic> evaluate(Map<String, dynamic> q, List<int>? cohort) {
    final key = queryKey(q, cohort);
    final hit = _results.remove(key);
    if (hit != null) {
      _results[key] = hit;
      return hit;
    }
    Uint8List? within;
    if (cohort != null) {
      within = Uint8List(length);
      for (final i in cohort) {
        if (i < 0 || i >= length) {
          throw const FormatException('Unknown cohort row.');
        }
        within[i] = 1;
      }
    }
    if (q['parent'] case final Map<String, dynamic> parent) {
      final selected = unpack(
        evaluate(parent, cohort)['matching'] as String,
        length,
      );
      within = Uint8List(length);
      for (final i in selected) {
        within[i] = 1;
      }
    }
    final clauses = (q['clauses'] as List).cast<Map<String, dynamic>>();
    final columns = [for (final d in clauses) column(d)];
    final eligible = Uint8List((length + 7) ~/ 8),
        matching = Uint8List((length + 7) ~/ 8);
    final settlements = List.filled(5, 0);
    final marginCounts = <int, int>{};
    for (var i = 0; i < length; i++) {
      if (within != null && within[i] == 0) continue;
      var missing = false, win = false, loss = false, push = false;
      var first = 0, second = 0;
      for (var j = 0; j < clauses.length; j++) {
        final o = outcome(clauses[j], columns[j][i]);
        if (j == 0) first = o;
        if (j == 1) second = o;
        missing |= o == 4;
        win |= o == 0;
        loss |= o == 1;
        push |= o == 2;
      }
      final o = missing
          ? 4
          : switch (q['join']) {
              'all' =>
                loss
                    ? 1
                    : push
                    ? 2
                    : 0,
              'any' =>
                win
                    ? 0
                    : push
                    ? 2
                    : 1,
              'without' =>
                push
                    ? 2
                    : first == 0 && second == 1
                    ? 0
                    : 1,
              _ => throw const FormatException('Unknown join.'),
            };
      settlements[o]++;
      if (o != 4 && o != 3) eligible[i >> 3] |= 1 << (i & 7);
      if (o == 0) {
        matching[i >> 3] |= 1 << (i & 7);
        marginCounts.update(rows.margin(i, 4), (n) => n + 1, ifAbsent: () => 1);
      }
    }
    final result = <String, dynamic>{
      'key': key,
      'eligible': base64Encode(eligible),
      'matching': base64Encode(matching),
      'settlements': settlements,
      'marginCounts': [
        for (final e in marginCounts.entries) [e.key, e.value],
      ],
      'distributions': <String, dynamic>{},
    };
    remember(result);
    return result;
  }

  Map<String, dynamic> distribution(
    Map<String, dynamic> result,
    Map<String, dynamic> d,
  ) {
    final values = column(d);
    int? low, high;
    for (final v in values) {
      if (v == null) continue;
      if (low == null || v < low) low = v;
      if (high == null || v > high) high = v;
    }
    if (low == null || high == null) return {'width': 1, 'bins': <List<int>>[]};
    final span = high - low;
    final width =
        const {'ANYTIME_TD', 'RECEPTIONS'}.contains(d['species']) || span <= 24
        ? 1
        : span <= 100
        ? 5
        : span <= 240
        ? 10
        : 25;
    final first = (low / width).floor() * width;
    final count = ((high - first) / width).floor() + 1;
    final all = List.filled(count, 0), matches = List.filled(count, 0);
    for (final i in unpack(result['eligible'] as String, length)) {
      if (values[i] case final int v) all[(v - first) ~/ width]++;
    }
    for (final i in unpack(result['matching'] as String, length)) {
      if (values[i] case final int v) matches[(v - first) ~/ width]++;
    }
    return {
      'width': width,
      'bins': [
        for (var i = 0; i < count; i++)
          [first + i * width, first + (i + 1) * width, all[i], matches[i]],
      ],
    };
  }

  static List<int> unpack(String encoded, int length) {
    final bytes = base64Decode(encoded);
    if (bytes.length != (length + 7) ~/ 8) {
      throw const FormatException('Incomplete population mask.');
    }
    return [
      for (var i = 0; i < length; i++)
        if ((bytes[i >> 3] & (1 << (i & 7))) != 0) i,
    ];
  }
}
