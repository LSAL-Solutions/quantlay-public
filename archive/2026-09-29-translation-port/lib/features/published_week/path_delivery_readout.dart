import 'package:flutter/material.dart';

import '../../widgets/running_readout.dart';
import '../shadow_run/shadow_run_state.dart';
import '../state/state_words.dart';
import 'game_path_delivery.dart';

/// The one reading of a game's paths for its card: the publisher's entry,
/// and, for a game with no published fan, the run working on it (the
/// queue's own file). A published fan is the forecast; a run never overrides
/// it. The run's statuses are the Trajectory rollout's own: converging,
/// then building against its planned paths, then every path saved.
({PathState state, int count, int? target}) pathReading(
  GamePathDelivery d,
  ShadowRunState? run,
) {
  final published = d.state;
  final queued = run?.statusOf(d.gameId);
  if (queued == null ||
      (published != PathState.converging &&
          published != PathState.unavailable)) {
    return (state: published, count: d.count, target: d.target);
  }
  final counts = run!.paths[d.gameId];
  return switch (queued) {
    ShadowGameStatus.converging => (
      state: PathState.converging,
      count: 0,
      target: counts?.$2,
    ),
    // The queue's saved paths against its plan; a writer that does not count
    // them leaves the game converging rather than showing a made-up number.
    ShadowGameStatus.building || ShadowGameStatus.ready =>
      counts == null
          ? (state: PathState.converging, count: 0, target: null)
          : (state: PathState.building, count: counts.$1, target: counts.$2),
  };
}

/// The existing card's transient progress slot, drawn from [pathReading] in
/// the words of [PathWords]. Ready has no badge or label, and nothing is
/// said before the publisher's entry is read.
///
/// Building is a running readout: the word breathes while paths land, beside
/// a counting numerator against the declared target, and holds still once
/// the count reaches it. Never a percentage, and never beside a skeleton on
/// the same block.
class PathDeliveryReadout extends StatelessWidget {
  const PathDeliveryReadout({super.key, required this.delivery, this.style});
  final GamePathDelivery delivery;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final d = delivery;
    final reading = pathReading(d, ShadowRunScope.maybeOf(context));
    return switch (reading.state) {
      PathState.loading || PathState.ready => const SizedBox.shrink(),
      PathState.error =>
        d.error == null ? const SizedBox.shrink() : Text(d.error!, style: style),
      PathState.converging => Text(PathWords.converging, style: style),
      PathState.unavailable => Text(PathWords.unavailable, style: style),
      PathState.building => RunningReadout(
        word: '${PathWords.buildingWord}  ',
        rest: [TextSpan(text: PathWords.count(reading.count, reading.target))],
        breathing: reading.target == null || reading.count < reading.target!,
        style: style,
      ),
    };
  }
}
