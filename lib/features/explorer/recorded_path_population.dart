import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'explorer_bundle.dart';

const recordedStations = [-11.0, -6.4, -1.8, 2.8, 7.4, 11.0];

/// An index of recorded whole-point outcomes, never interpolated line hits.
/// Cache against the retained path list so moving the pointer is a lookup.
class RecordedPathPopulation {
  RecordedPathPopulation._(this.paths, this.metric) {
    // The arrival frame needs only the bounds it draws. Station 0 is kickoff,
    // where every game stands at zero.
    final low = List<int>.filled(6, 0), high = List<int>.filled(6, 0);
    for (var n = 0; n < paths.length; n++) {
      final values = paths[n].values(metric);
      for (var station = 1; station < 6; station++) {
        final v = values[station - 1];
        if (n == 0 || v < low[station]) low[station] = v;
        if (n == 0 || v > high[station]) high[station] = v;
      }
    }
    bounds = [for (var i = 0; i < 6; i++) (low[i], high[i])];
  }

  static final _cache = Expando<Map<ExplorerMetric, RecordedPathPopulation>>();
  factory RecordedPathPopulation.of(
    List<ExplorerPath> paths,
    ExplorerMetric metric,
  ) {
    final byMetric = _cache[paths] ??= {};
    return byMetric[metric] ??= RecordedPathPopulation._(paths, metric);
  }
  final List<ExplorerPath> paths;
  final ExplorerMetric metric;

  /// Per station, how many recorded games landed on each value. The boundary
  /// painter hatches thin values from this on every paint: one small count
  /// per value, never the games themselves.
  late final List<Map<int, int>> tallies = _tally();
  List<Map<int, int>> _tally() {
    final tallies = [for (var station = 0; station < 6; station++) <int, int>{}];
    if (paths.isNotEmpty) tallies[0][0] = paths.length;
    for (final p in paths) {
      final values = p.values(metric);
      for (var station = 1; station < 6; station++) {
        tallies[station].update(
          values[station - 1],
          (n) => n + 1,
          ifAbsent: () => 1,
        );
      }
    }
    return tallies;
  }

  /// Per station, the recorded value and the ordinals that landed on it.
  /// Built on the first probe, a hover or a tap, never on arrival or paint.
  /// Each bucket is sized from [tallies] and filled in path order.
  late final List<Map<int, List<int>>> counts = _index();
  List<Map<int, List<int>>> _index() {
    final index = <Map<int, List<int>>>[
      for (final station in tallies)
        <int, List<int>>{
          for (final e in station.entries) e.key: Int32List(e.value),
        },
    ];
    final filled = [for (var station = 0; station < 6; station++) <int, int>{}];
    for (final p in paths) {
      final values = p.values(metric);
      for (var station = 0; station < 6; station++) {
        final v = station == 0 ? 0 : values[station - 1];
        final at = filled[station][v] ?? 0;
        index[station][v]![at] = p.ordinal;
        filled[station][v] = at + 1;
      }
    }
    return index;
  }

  late final List<(int, int)> bounds;
  (double, double) get domain {
    final low = bounds.map((b) => b.$1).reduce(math.min).toDouble();
    final high = bounds.map((b) => b.$2).reduce(math.max).toDouble();
    return low == high ? (low - 1, high + 1) : (low, high);
  }
}

class RecordedPathProbe {
  const RecordedPathProbe({
    required this.station,
    required this.value,
    required this.point,
    required this.recorded,
    required this.matching,
  });
  final int station, value;
  final Offset point;
  final List<int> recorded, matching;
  int get count => matching.length;
  bool get thin => recorded.isNotEmpty && recorded.length < 10;
  int? get ordinal => matching.firstOrNull;
  String get checkpoint =>
      station == 0 ? 'Start' : checkpointLabels[station - 1];
}

/// All renderers share this mapping. A mirrored hero supplies one lane per
/// winner; a trajectory chart supplies a single left-to-right lane.
class RecordedPathLane {
  const RecordedPathLane(
    this.population,
    this.rect,
    this.domain, {
    this.reversed = false,
    this.stations = recordedStations,
  });
  final RecordedPathPopulation population;
  final Rect rect;
  final (double, double) domain;
  final bool reversed;

  /// Where the six checkpoints sit on the lane's −11…11 axis: the recorded
  /// field's stations unless the chart draws its own.
  final List<double> stations;
  double x(int station) {
    final t = (stations[station] + 11) / 22;
    return reversed ? rect.right - t * rect.width : rect.left + t * rect.width;
  }

  double y(num value) =>
      rect.top + (domain.$2 - value) / (domain.$2 - domain.$1) * rect.height;
  Path get hull => Path()
    ..addPolygon([
      for (var i = 0; i < 6; i++) Offset(x(i), y(population.bounds[i].$2)),
      for (var i = 5; i >= 0; i--) Offset(x(i), y(population.bounds[i].$1)),
    ], true);
  RecordedPathProbe? probe(Offset pointer, Set<int>? matching) {
    if (pointer.dx < rect.left ||
        pointer.dx > rect.right ||
        pointer.dy < rect.top ||
        pointer.dy > rect.bottom) {
      return null;
    }
    var station = 0;
    for (var i = 1; i < 6; i++) {
      if ((pointer.dx - x(i)).abs() < (pointer.dx - x(station)).abs()) {
        station = i;
      }
    }
    final value =
        (domain.$2 -
                (pointer.dy - rect.top) / rect.height * (domain.$2 - domain.$1))
            .round();
    final recorded = population.counts[station][value] ?? const <int>[];
    return RecordedPathProbe(
      station: station,
      value: value,
      point: Offset(x(station), y(value)),
      recorded: recorded,
      matching: matching == null
          ? recorded
          : recorded.where(matching.contains).toList(),
    );
  }
}
