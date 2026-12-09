import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/action.dart';
import 'explorer_bundle.dart';
import 'explorer_controller.dart';

class ExplorerCounts extends StatelessWidget {
  const ExplorerCounts({super.key, required this.controller});
  final ExplorerController controller;
  @override
  Widget build(BuildContext context) {
    final b = controller.bundle!, n = controller.fullCount;
    final all = !controller.hasFilter;
    final denominator = controller.market.hasApplied
        ? controller.market.result!.denominator
        : b.populationCount;
    final label =
        '${grouped(n)} of ${grouped(denominator)} retained paths ${all ? 'in this world' : 'match ${controller.questionLabel}'}';
    return Semantics(
      liveRegion: true,
      label: label,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(grouped(n), style: context.qlText.headlineLarge),
              Text(
                'of ${grouped(denominator)} retained paths',
                style: context.qlText.bodyMedium,
              ),
              if (!all)
                Text(
                  denominator == 0
                      ? 'Unavailable'
                      : '${(n / denominator * 100).toStringAsFixed(1)}%',
                  style: context.qlText.titleMedium?.copyWith(
                    color: context.qlColors.simulation,
                  ),
                ),
            ],
          ),
          Text(
            '${controller.matching.length} of ${b.paths.length} shown ${all ? '· stable display sample' : 'match this question'}',
            style: context.qlText.labelMedium?.copyWith(
              color: context.qlScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class PathControls extends StatelessWidget {
  const PathControls({
    super.key,
    required this.controller,
    required this.onOpen,
    this.showOpenAction = true,
    this.primaryOpenAction = false,
    this.enabled = true,
  });
  final ExplorerController controller;
  final VoidCallback onOpen;
  final bool showOpenAction, primaryOpenAction, enabled;
  @override
  Widget build(BuildContext context) {
    final has = enabled && controller.fullCount > 0;
    final selected = controller.selectedOrdinal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          runSpacing: 4,
          children: [
            IconButton(
              onPressed: has ? () => controller.nextPath(-1) : null,
              tooltip: 'Previous matching path',
              icon: const Icon(Icons.chevron_left),
            ),
            Text(
              selected == null
                  ? 'Choose a path'
                  : 'Path ${selected.toString().padLeft(4, '0')}',
              style: context.qlText.labelLarge,
            ),
            IconButton(
              onPressed: has ? controller.nextPath : null,
              tooltip: 'Next matching path',
              icon: const Icon(Icons.chevron_right),
            ),
            Semantics(
              toggled: selected != null && controller.pinnedOrdinal == selected,
              child: QAction(
                role: QActionRole.pin,
                onPressed: !enabled || selected == null ? null : controller.pin,
                selected:
                    selected != null && controller.pinnedOrdinal == selected,
                label: controller.pinnedOrdinal == selected && selected != null
                    ? 'Unpin path'
                    : 'Pin path',
                icon: controller.pinnedOrdinal == selected && selected != null
                    ? Icons.push_pin
                    : Icons.push_pin_outlined,
              ),
            ),
            if (showOpenAction && primaryOpenAction)
              QAction(
                role: QActionRole.primary,
                onPressed: has ? onOpen : null,
                label: 'Open one of these games',
              ),
            if (showOpenAction && !primaryOpenAction)
              TextButton(
                onPressed: has ? onOpen : null,
                child: const Text('Open one of these games'),
              ),
          ],
        ),
        if (showOpenAction)
          Text(
            'Opens the selected game’s quarter summary.',
            style: context.qlText.labelSmall?.copyWith(
              color: context.qlScheme.onSurfaceVariant,
            ),
          ),
        if (controller.pinnedOrdinal != null)
          Row(
            children: [
              Expanded(
                child: Text(
                  'Pinned path ${controller.pinnedOrdinal.toString().padLeft(4, '0')}${controller.isSelectable(controller.pinnedOrdinal) ? '' : ' · outside this read'}',
                  style: context.qlText.labelSmall,
                ),
              ),
              TextButton(
                onPressed: controller.clearPin,
                child: const Text('Clear pin'),
              ),
            ],
          ),
        if (controller.matching.isEmpty)
          Text(
            'No matching paths are in the display sample. The full-population count remains above.',
            style: context.qlText.bodySmall,
          ),
      ],
    );
  }
}
