import 'package:flutter/material.dart';

/// One hero clock, one ease. Tracks overlap; none waits for another to finish.
/// Layout is always final. These values affect paint, never card dimensions.
@immutable
class QuantlayArrival {
  const QuantlayArrival(
    this.progress, {
    this.reduced = false,
    this.grid = false,
  });
  static const settled = QuantlayArrival(1);
  static const duration = Duration(milliseconds: 2600);
  static const reducedDuration = Duration(milliseconds: 200);
  static const curve = Curves.easeInOutCubic;
  final double progress;
  final bool reduced, grid;
  bool get complete => progress >= 1;
  Duration get clockDuration => reduced
      ? reducedDuration
      : grid
      ? const Duration(milliseconds: 1300)
      : duration;
  double track(double start, double length) => reduced
      ? curve.transform(progress.clamp(0.0, 1.0))
      : curve.transform(((progress * 2600 - start) / length).clamp(0.0, 1.0));
  double get sky => track(0, 900);
  double get identity => track(340, 640);
  double stage(int index) => track(650 + index * 60, 620);
  double get drift => track(840, 820);
  double get loops => grid || reduced ? 1 : track(1200, 1000);
  double get seam => reduced ? 1 : track(1700, 820);
  double get rise => reduced ? 0 : 4 * (1 - identity);
}
