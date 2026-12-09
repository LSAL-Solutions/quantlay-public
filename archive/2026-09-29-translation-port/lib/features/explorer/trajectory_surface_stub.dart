import 'package:flutter/material.dart';

import 'trajectory_spec.dart';

class TrajectorySurface extends StatelessWidget {
  const TrajectorySurface({
    super.key,
    required this.spec,
    required this.onPick,
    this.onHover,
  });
  final TrajectorySpec spec;
  final ValueChanged<int> onPick;
  final ValueChanged<int?>? onHover;
  @override
  Widget build(BuildContext context) =>
      TrajectoryFallback(spec: spec, onPick: onPick, onHover: onHover);
}
