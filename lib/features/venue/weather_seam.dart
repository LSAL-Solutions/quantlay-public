import 'dart:math' as math;
import 'dart:ui';

import 'weather_stage_axis.dart';

/// A single forecast edge. Each pair is (time share, normalized severity).
/// Cubic transitions have their sole inflection at the shared stage boundary;
/// plateaus reach the measured depths, so clearance uses the actual trough.
class WeatherSeam {
  WeatherSeam({
    required this.stages,
    required double viewportWidth,
    bool indoor = false,
    double amplitudeLimit = 16,
  }) : amplitude = indoor
           ? 0
           : math.min(amplitudeFor(viewportWidth), amplitudeLimit.clamp(0, 16));

  final List<(double, double)> stages;
  final double amplitude;
  static double amplitudeFor(double width) => width < 480
      ? 0
      : width < 900
      ? 6
      : (6 + (width - 900) / 540 * 10).clamp(6.0, 16.0);
  double get troughDepth => stages.isEmpty
      ? 0
      : stages.map((s) => s.$2.clamp(0.0, 1.0) * amplitude).reduce(math.max);
  List<double> get boundaries =>
      WeatherStageAxis(stages.map((s) => s.$1).toList()).boundaries;

  /// The open path is the only definition of the scene/card boundary.
  Path edge(Size size) {
    final baseline = size.height - troughDepth;
    if (amplitude == 0 || stages.isEmpty) {
      return Path()
        ..moveTo(0, size.height)
        ..lineTo(size.width, size.height);
    }
    final stops = boundaries;
    double y(int i) => baseline + stages[i].$2.clamp(0.0, 1.0) * amplitude;
    final path = Path()..moveTo(0, y(0));
    for (var i = 1; i < stages.length; i++) {
      final half =
          math.min(stops[i] - stops[i - 1], stops[i + 1] - stops[i]) / 2;
      final from = (stops[i] - half) * size.width;
      final to = (stops[i] + half) * size.width;
      path
        ..lineTo(from, y(i - 1))
        ..cubicTo(
          from + (to - from) / 3,
          y(i - 1),
          to - (to - from) / 3,
          y(i),
          to,
          y(i),
        );
    }
    return path..lineTo(size.width, y(stages.length - 1));
  }

  Path cardFill(Size size, {double rise = 0}) =>
      edge(size).shift(Offset(0, -rise))
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();

  Path skyClip(Size size) => edge(size)
    ..lineTo(size.width, 0)
    ..lineTo(0, 0)
    ..close();
}
