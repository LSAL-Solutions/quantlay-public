import 'dart:math' as math;

/// Forecast-time coordinates shared by the sky, seam and stage controls.
/// Blend widths are fractions of the entire band, independent of pixel size.
class WeatherStageAxis {
  WeatherStageAxis(List<double> shares, {this.transitionWidth = .08})
    : boundaries = _boundaries(shares);

  final List<double> boundaries;
  final double transitionWidth;
  int get length => boundaries.length - 1;

  static List<double> _boundaries(List<double> shares) {
    final total = shares.fold(0.0, (sum, share) => sum + math.max(0, share));
    if (total <= 0) return const [0, 1];
    var x = 0.0;
    return [
      0,
      for (final share in shares)
        (x += math.max(0, share) / total).clamp(0.0, 1.0),
    ];
  }

  double center(int index) => (boundaries[index] + boundaries[index + 1]) / 2;

  /// Brief stages remain present; adjacent blend windows never overlap.
  double halfTransition(int boundary) => math.min(
    transitionWidth / 2,
    math.min(
      (boundaries[boundary] - boundaries[boundary - 1]) /
          (boundary == 1 ? 1 : 2),
      (boundaries[boundary + 1] - boundaries[boundary]) /
          (boundary == length - 1 ? 1 : 2),
    ),
  );

  T sample<T>(double x, List<T> values, T Function(T, T, double) blend) {
    assert(values.length == length);
    for (var i = 1; i < length; i++) {
      final half = halfTransition(i), boundary = boundaries[i];
      if (x < boundary - half) return values[i - 1];
      if (half > 0 && x <= boundary + half) {
        final t = ((x - boundary + half) / (2 * half)).clamp(0.0, 1.0);
        return blend(values[i - 1], values[i], t * t * (3 - 2 * t));
      }
    }
    return values.last;
  }

  /// Eight intervals make each eased transition smooth in a single mesh.
  List<double> get samples => [
    0,
    for (var i = 1; i < length; i++)
      for (var j = 0; j <= 8; j++)
        boundaries[i] + halfTransition(i) * (j / 4 - 1),
    1,
  ];
}
