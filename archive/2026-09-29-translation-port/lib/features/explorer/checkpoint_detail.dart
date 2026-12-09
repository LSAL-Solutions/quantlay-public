import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme.dart';
import 'explorer_bundle.dart';
import 'explorer_controller.dart';
import 'path_detail.dart';
import '../markets/market_contract.dart';

List<int> availableCheckpoints(ExplorerPath p) => [
  0,
  1,
  2,
  3,
  if (p.total[3] != p.total[4] || p.margin[3] != p.margin[4]) 4,
  5,
];
String checkpointName(int station, ExplorerPath path) => station == 0
    ? 'Start'
    : station == 5 && !path.overtime && !availableCheckpoints(path).contains(4)
    ? 'Final · regulation'
    : checkpointLabels[station - 1];

class CheckpointSummary {
  CheckpointSummary(this.bundle, this.path, this.station);
  final ExplorerBundle bundle;
  final ExplorerPath path;
  final int station;
  int get index => station - 1;
  int get previous =>
      availableCheckpoints(path).where((s) => s < station).lastOrNull ?? 0;
  int get home => station == 0 ? 0 : path.homeAt(index);
  int get away => station == 0 ? 0 : path.awayAt(index);
  int get homeAdded => home - (previous == 0 ? 0 : path.homeAt(previous - 1));
  int get awayAdded => away - (previous == 0 ? 0 : path.awayAt(previous - 1));
  String get identity => '${bundle.snapshotKey}|${path.ordinal}|$station';
  String get title =>
      'Path ${path.ordinal.toString().padLeft(4, '0')} · ${checkpointName(station, path)}';
  String get score => '${bundle.awayCode} $away–$home ${bundle.homeCode}';
  String get change => station == 0
      ? 'Kickoff · no points scored yet.'
      : '${previous == 0 ? 'In the first quarter' : 'Since ${checkpointName(previous, path)}'}: '
            '${bundle.awayCode} added $awayAdded; ${bundle.homeCode} added $homeAdded.';
}

class PathCheckpointControls extends StatefulWidget {
  const PathCheckpointControls({
    super.key,
    required this.controller,
    this.onOpenPath,
  });
  final ExplorerController controller;
  final VoidCallback? onOpenPath;
  @override
  State<PathCheckpointControls> createState() => _PathCheckpointControlsState();
}

class _PathCheckpointControlsState extends State<PathCheckpointControls> {
  final portal = OverlayPortalController();
  final anchor = GlobalKey();
  final link = LayerLink();
  ExplorerController get controller => widget.controller;
  VoidCallback? get onOpenPath => widget.onOpenPath;
  @override
  Widget build(BuildContext context) {
    final path = controller.selected;
    final usePopover =
        MediaQuery.sizeOf(context).width >= 1100 &&
        MediaQuery.textScalerOf(context).scale(16) < 24;
    final pinned = path != null && controller.selectedCheckpoint != null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (usePopover && pinned) {
        if (!portal.isShowing) portal.show();
      } else if (portal.isShowing) {
        portal.hide();
      }
    });
    if (path == null) {
      return controller.checkpointNotice == null
          ? const SizedBox.shrink()
          : Semantics(
              liveRegion: true,
              child: Text(
                controller.checkpointNotice!,
                style: context.qlText.bodySmall,
              ),
            );
    }
    final selected = controller.selectedCheckpoint;
    return Focus(
      onKeyEvent: (_, event) {
        if (selected != null &&
            event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          controller.closeCheckpoint();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: OverlayPortal(
        controller: portal,
        overlayChildBuilder: (context) {
          final box = anchor.currentContext?.findRenderObject() as RenderBox?;
          if (box == null ||
              controller.selectedCheckpoint == null ||
              controller.selected == null) {
            return const SizedBox.shrink();
          }
          final origin = box.localToGlobal(Offset.zero);
          final size = MediaQuery.sizeOf(context);
          final width = math.min(390.0, size.width - 32);
          final height = math.min(390.0, size.height - 160);
          final left = (origin.dx + box.size.width - width).clamp(
            16.0,
            size.width - width - 16,
          );
          final top = (origin.dy + box.size.height + 8).clamp(
            100.0,
            size.height - height - 16,
          );
          return Positioned(
            left: 0,
            top: 0,
            width: width,
            height: height,
            child: CompositedTransformFollower(
              link: link,
              showWhenUnlinked: false,
              offset: Offset(left - origin.dx, top - origin.dy),
              child: Focus(
                autofocus: true,
                child: Material(
                  elevation: 5,
                  color: QuantlayColors.quietOf(context.qlScheme),
                  clipBehavior: Clip.antiAlias,
                  borderRadius: BorderRadius.circular(context.qlShapes.md),
                  child: SingleChildScrollView(
                    key: const ValueKey('checkpoint-popover-scroll'),
                    child: CheckpointReadout(
                      controller: controller,
                      onOpenPath: onOpenPath,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        child: CompositedTransformTarget(
          link: link,
          child: Column(
            key: anchor,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Wrap(
                spacing: 4,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Path ${path.ordinal.toString().padLeft(4, '0')} · checkpoint',
                    style: context.qlText.labelMedium,
                  ),
                  for (final station in availableCheckpoints(path))
                    Tooltip(
                      message: CheckpointSummary(
                        controller.bundle!,
                        path,
                        station,
                      ).score,
                      child: Semantics(
                        selected: selected == station,
                        child: TextButton(
                          onPressed: () => controller.checkpoint(station),
                          child: Text(checkpointName(station, path)),
                        ),
                      ),
                    ),
                ],
              ),
              if (!usePopover &&
                  selected != null &&
                  availableCheckpoints(path).contains(selected))
                CheckpointReadout(
                  key: ValueKey(
                    '${controller.bundle!.snapshotKey}|${path.ordinal}|$selected',
                  ),
                  controller: controller,
                  onOpenPath: onOpenPath,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class CheckpointReadout extends StatelessWidget {
  const CheckpointReadout({
    super.key,
    required this.controller,
    this.onOpenPath,
  });
  final ExplorerController controller;
  final VoidCallback? onOpenPath;
  @override
  Widget build(BuildContext context) {
    final p = controller.selected!, station = controller.selectedCheckpoint!;
    final detail = CheckpointSummary(controller.bundle!, p, station);
    final stations = availableCheckpoints(p), index = stations.indexOf(station);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Simulated checkpoint detail',
      child: Container(
        key: const ValueKey('checkpoint-detail'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: QuantlayColors.quietOf(context.qlScheme),
          borderRadius: BorderRadius.circular(QuantlaySurfaces.cardRadius),
          border: Border.all(color: context.qlScheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(detail.title, style: context.qlText.titleMedium),
                ),
                IconButton(
                  tooltip: 'Close checkpoint detail',
                  onPressed: controller.closeCheckpoint,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Text(detail.score, style: context.qlText.headlineSmall),
            Text(
              'Score margin · ${controller.bundle!.homeCode} − ${controller.bundle!.awayCode}: ${station == 0 ? 0 : p.margin[station - 1]}',
              style: context.qlText.labelMedium,
            ),
            Text(detail.change, style: context.qlText.bodyMedium),
            Text(
              'Simulated scores · play details unavailable. Score changes do not identify individual plays.',
              style: context.qlText.bodySmall,
            ),
            if (controller.market.applied?.clauses.any(
                  (c) => !{'G', 'H', 'A'}.contains(c.definition.entity),
                ) ??
                false)
              Text(
                'Player totals are stored at the final checkpoint only; intermediate player statistics are unavailable.',
                style: context.qlText.bodySmall,
              ),
            if (station == 5)
              for (final clause in controller.market.applied?.clauses ?? [])
                if (!{'G', 'H', 'A'}.contains(clause.definition.entity))
                  Text(
                    '${clause.definition.subject} · ${measureLabel(clause.definition.species)}: '
                    '${controller.market.population?.value(clause.definition, p.ordinal) ?? 'unavailable'} · final',
                    style: context.qlText.labelLarge,
                  ),
            if (station == 5 && p.overtime)
              Text(
                'Overtime added ${controller.bundle!.awayCode} ${p.awayAt(4) - p.awayAt(3)} and ${controller.bundle!.homeCode} ${p.homeAt(4) - p.homeAt(3)} points.',
                style: context.qlText.bodySmall,
              ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                TextButton.icon(
                  onPressed: index > 0
                      ? () => controller.checkpoint(stations[index - 1])
                      : null,
                  icon: const Icon(Icons.chevron_left),
                  label: const Text('Previous'),
                ),
                TextButton.icon(
                  onPressed: index < stations.length - 1
                      ? () => controller.checkpoint(stations[index + 1])
                      : null,
                  icon: const Icon(Icons.chevron_right),
                  label: const Text('Next'),
                ),
                TextButton(
                  onPressed:
                      onOpenPath ??
                      () => showPathDetail(
                        context,
                        controller.bundle!,
                        p.ordinal,
                        path: p,
                      ),
                  child: const Text('Open this simulated game'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
