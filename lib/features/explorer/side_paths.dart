import 'dart:math' as math;
import 'dart:ui';

import 'explorer_bundle.dart';
import 'trajectory_spec.dart';

/// A side describes the winner at the final checkpoint, not who leads in Q1.
/// Ties keep their own lane and never count as wins for either team.
enum PathSide { away, tie, home }

PathSide pathSide(ExplorerPath path) => switch (path.margin.last) {
  < 0 => PathSide.away,
  > 0 => PathSide.home,
  _ => PathSide.tie,
};

class SideCounts {
  const SideCounts(this.away, this.ties, this.home);
  factory SideCounts.saved(ExplorerBundle b) {
    final away = b.countFor(ExplorerQuestion.awayWin);
    final home = b.countFor(ExplorerQuestion.homeWin);
    return SideCounts(away, b.populationCount - away - home, home);
  }
  factory SideCounts.fromPaths(Iterable<ExplorerPath> paths) {
    var away = 0, ties = 0, home = 0;
    for (final path in paths) {
      switch (pathSide(path)) {
        case PathSide.away:
          away++;
        case PathSide.tie:
          ties++;
        case PathSide.home:
          home++;
      }
    }
    return SideCounts(away, ties, home);
  }
  final int away, ties, home;
  int get total => away + ties + home;
  String percent(int value) =>
      total == 0 ? '—' : '${(value * 100 / total).toStringAsFixed(1)}%';
}

/// Fold the Games page's actual checkpoint geometry into two halves. Away
/// winners enter from the left, home winners from the right; final scores meet
/// on the shared center axis. Values and quarter spacing are never generated.
List<Offset> sidePathPoints(
  ExplorerPath path,
  Rect field,
  (double, double) domain, {
  double? center,
}) {
  final middle = center ?? field.center.dx;
  final start = switch (pathSide(path)) {
    PathSide.away => field.left,
    PathSide.home => field.right,
    PathSide.tie => middle - math.min(8, field.width * .03),
  };
  final values = [0, ...path.margin];
  return [
    for (var i = 0; i < values.length; i++)
      Offset(
        start +
            (middle - start) *
                (trajectoryStations[i] - trajectoryStations.first) /
                (trajectoryStations.last - trajectoryStations.first),
        field.top +
            (domain.$2 - values[i]) /
                math.max(1, domain.$2 - domain.$1) *
                field.height,
      ),
  ];
}

/// A deterministic small view of this exact saved sample. Side selection is
/// based on final scores; changing a card's pose never changes these records.
List<ExplorerPath> sidePathPreview(ExplorerBundle bundle, {int perSide = 12}) =>
    [
      for (final side in PathSide.values)
        ..._spread(
          bundle.paths.where((p) => pathSide(p) == side).toList(),
          side == PathSide.tie ? 2 : perSide,
        ),
    ];

Iterable<ExplorerPath> _spread(List<ExplorerPath> paths, int limit) sync* {
  final count = math.min(limit, paths.length);
  for (var i = 0; i < count; i++) {
    yield paths[count == 1
        ? 0
        : (i * (paths.length - 1) / (count - 1)).round()];
  }
}
