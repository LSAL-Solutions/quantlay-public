import '../published_week/game_path_activity.dart';
import '../../layout/page_format.dart';
import '../../layout/adaptation.dart';
import '../../layout/visible_chart.dart';

import 'package:flutter/material.dart';

import '../../theme.dart';
import 'explorer_bundle.dart';
import 'explorer_controller.dart';
import 'trajectory_spec.dart';
import 'checkpoint_detail.dart';
import 'explorer_motion.dart';
import 'trajectory_surface.dart';

class TrajectoryView extends StatelessWidget {
  const TrajectoryView({
    super.key,
    required this.controller,
    this.active = true,
    this.onOpenPath,
    this.compact = false,
    this.focused = false,
  });
  final ExplorerController controller;
  final bool active, compact, focused;
  final VoidCallback? onOpenPath;
  @override
  Widget build(BuildContext context) {
    final b = controller.bundle!;
    final metric = controller.metric;
    final spec = TrajectorySpec(
      bundle: b,
      population: controller.market.population?.paths,
      eligible: controller.selectableSet,
      onCheckpoint: controller.checkpoint,
      fullDomain: controller.pathDelivery == null
          ? controller.market.population?.domains[controller.metric]
          : (
              controller.metric == ExplorerMetric.margin
                  ? -b.distributions[ExplorerMetric.total]!.last.value
                        .toDouble()
                  : 0.0,
              b.distributions[ExplorerMetric.total]!.last.value.toDouble(),
            ),
      metric: metric,
      indices: controller.matching,
      palette: QuantlayRenderPalette.of(context),
      all: !controller.hasFilter,
      selectedPath: controller.selected,
      pinnedPath: controller.pinnedOrdinal == null
          ? null
          : controller.pathFor(controller.pinnedOrdinal!),
      selected: controller.selectedOrdinal,
      pinned: controller.pinnedOrdinal,
      active: active && ModalRoute.of(context)?.isCurrent != false,
      highlightProgress: ExplorerMotion.maybeOf(context)?.expression ?? 1,
      revealProgress: ExplorerMotion.maybeOf(context)?.reveal ?? 1,
    );
    final domain = spec.domain;
    final layout = QuantlayPresentation.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final axisInset = 32.0 * scale;
    final height = focused
        ? (layout.height * .55).clamp(205.0, 520.0)
        : QuantlayPageFormat.of(context).plotHeight;
    return GamePathActivity(
      controller: controller,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text(
            controller.pathDelivery?.error ??
                '${grouped(controller.pathDelivery == null ? spec.recorded.paths.length : b.populationCount)} saved games · Run ${b.member.digest.substring(0, 8)} · Hatched: fewer than 10',
            style: context.qlType.caption,
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  metric == ExplorerMetric.margin
                      ? 'Score margin · ${b.homeCode} − ${b.awayCode}'
                      : 'Combined score · total points',
                  style: context.qlText.labelMedium,
                ),
              ),
              if (!focused)
                IconButton(
                  tooltip: 'Expand chart',
                  icon: const Icon(Icons.open_in_full, size: 20),
                  onPressed: () => Navigator.of(context).push<void>(
                    quantlayRoute<void>(
                      context,
                      builder: (context) => Scaffold(
                        appBar: AppBar(
                          title: Text('${b.awayCode} · ${b.homeCode} paths'),
                          actions: [
                            IconButton(
                              tooltip: 'Close chart',
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(Icons.close),
                            ),
                          ],
                          automaticallyImplyLeading: false,
                        ),
                        body: SafeArea(
                          top: false,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(16),
                            child: ListenableBuilder(
                              listenable: controller,
                              builder: (context, _) => TrajectoryView(
                                controller: controller,
                                focused: true,
                                onOpenPath: onOpenPath,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          Semantics(
            key: ValueKey(
              'trajectory-semantics:${MediaQuery.sizeOf(context).width}',
            ),
            container: true,
            image: true,
            label:
                '${grouped(b.paths.length)} retained paths at quarter checkpoints. ${controller.matching.length} shown paths match. Use the path controls below to select a path.',
            child: SizedBox(
              height: height + 12 + 24 * scale,
              child: LayoutBuilder(
                builder: (context, c) => Stack(
                  children: [
                    for (final value in [
                      domain.$2,
                      if (domain.$1 < 0 &&
                          domain.$2 > 0 &&
                          (-domain.$1) / (domain.$2 - domain.$1) > .12)
                        0.0,
                      domain.$1,
                    ])
                      Positioned(
                        left: 0,
                        top:
                            ((domain.$2 - value) /
                                        (domain.$2 - domain.$1) *
                                        height -
                                    7)
                                .clamp(0.0, height - 14),
                        child: Text(
                          value.round().toString(),
                          style: context.qlText.labelSmall?.copyWith(
                            color: context.qlScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    Positioned(
                      key: const ValueKey('trajectory-surface'),
                      left: axisInset,
                      right: 6,
                      top: 0,
                      height: height,
                      child: VisibleChart(
                        builder: (context) => TrajectorySurface(
                          key: ValueKey(b.snapshotKey),
                          spec: spec,
                          onPick: (i) {
                            controller.select(i, snapshotKey: b.snapshotKey);
                            onOpenPath?.call();
                          },
                        ),
                      ),
                    ),
                    if (controller.selected case final ExplorerPath selected)
                      for (final station in availableCheckpoints(selected))
                        Positioned(
                          left:
                              axisInset +
                              spec
                                  .points(
                                    selected.ordinal,
                                    Size(c.maxWidth - axisInset - 6, height),
                                  )[station]
                                  .dx -
                              24,
                          top:
                              spec
                                  .points(
                                    selected.ordinal,
                                    Size(c.maxWidth - axisInset - 6, height),
                                  )[station]
                                  .dy -
                              24,
                          width: 48,
                          height: 48,
                          child: Tooltip(
                            message:
                                '${checkpointName(station, selected)} · ${CheckpointSummary(b, selected, station).score}',
                            child: Semantics(
                              container: true,
                              label:
                                  'Inspect ${checkpointName(station, selected)} checkpoint',
                              button: true,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => controller.checkpoint(station),
                                child: Center(
                                  child: Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: context.qlScheme.surface,
                                      border: Border.all(
                                        color: context.qlColors.simulation,
                                        width: 2,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    for (final (i, label) in [
                      'Start',
                      ...checkpointLabels,
                    ].indexed)
                      if (c.maxWidth / scale >= 340 || [0, 2, 5].contains(i))
                        Positioned(
                          left:
                              axisInset +
                              (trajectoryStations[i] + 11.6) /
                                  23.2 *
                                  (c.maxWidth - axisInset - 6) -
                              24 * scale,
                          top: height + 8,
                          width: 48 * scale,
                          child: Text(
                            label,
                            textAlign: TextAlign.center,
                            style: context.qlText.labelSmall,
                          ),
                        ),
                  ],
                ),
              ),
            ),
          ),
          PathCheckpointControls(
            controller: controller,
            onOpenPath: onOpenPath,
          ),
          Text(
            'Quarter checkpoints · connections do not show individual plays',
            style: context.qlText.labelSmall?.copyWith(
              color: context.qlScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
