import '../../widgets/surface.dart';
import '../loading/loading_surface.dart';
import '../walkthrough/reading_guide.dart';

import 'package:flutter/material.dart';

import '../../widgets/sticky_header.dart';

import '../../layout/compact_layout.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/meaningful_shapes.dart';
import '../../widgets/state_slot.dart';
import '../explorer/explorer_bundle.dart';
import '../explorer/trajectory_spec.dart';
import 'conditioned_view.dart';
import 'what_if_controller.dart';
import '../state/what_if_words.dart';

/// The persistent state of a What-if view. Conversations, attachments and
/// existing result readers keep their own surfaces outside this instrument.
class WhatIfWorkspace extends StatelessWidget {
  const WhatIfWorkspace({
    super.key,
    required this.controller,
    required this.onStart,
    required this.onSaved,
    required this.onSave,
    required this.onNew,
    required this.onEdit,
    required this.onPrepare,
  });
  final WhatIfController controller;
  final VoidCallback onStart, onSaved, onSave, onNew, onPrepare;
  final ValueChanged<WhatIfInputSlot> onEdit;

  @override
  Widget build(BuildContext context) {
    final c = controller, type = context.qlType;
    final layout = QuantlayWorkspaceTheme.of(context);
    return QSurface(
      key: const ValueKey('what-if-workspace'),
      role: QSurfaceRole.band,
      // The head row is the workspace's heading: it pins beneath the chrome
      // and collapses by the theme's mechanics while the rails are in view.
      child: QPinnedHeading(
        role: QSurfaceRole.band,
        gap: QSpace.base,
        heading: QWrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              gap: QSpace.base,
              children: [
                // Compact: the page's opening card already carries the
                // heading and the version badge.
                if (!QCompact.of(context))
                  QWrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    gap: QSpace.snug,
                    children: [
                      Text(WhatIfWords.heading, style: type.headline),
                      _VersionBadge(saved: c.draftSaved),
                    ],
                  ),
                QWrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  gap: QSpace.tight,
                  children: [
                    if (c.view.team != null)
                      QAction(
                        role: QActionRole.save,
                        onPressed: onSave,
                        label: WhatIfWords.saveView,
                      ),
                    // A destination, not a save: it opens the saved list.
                    OutlinedButton.icon(
                      onPressed: onSaved,
                      icon: const Icon(Icons.bookmark_border, size: 18),
                      label: const Text('Saved views'),
                    ),
                    if (c.view.team != null)
                      IconButton(
                        tooltip: 'New view',
                        onPressed: onNew,
                        icon: const Icon(Icons.add),
                      ),
                  ],
                ),
              ],
            ),
        child: QColumn(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          gap: QSpace.base,
          children: [
            LayoutBuilder(
              builder: (context, box) {
                final gap = context.qlSpacing.horizontal(QSpace.snug);
                final wide = layout.fitsColumns(
                  box.maxWidth,
                  gap,
                  MediaQuery.textScalerOf(context).scale(1),
                );
                // The theme's layered card: the rails on paper insets, the
                // baseline field recessed as the well between them.
                final rail = ReadingRegion(
                  topic: ReadingTopics.inputs,
                  overlayHelp: true,
                  child: QSurface(
                    role: QSurfaceRole.sheet,
                    // The rail carries the card padding with its pinned heading.
                    padding: EdgeInsets.zero,
                    child: _ModelRail(controller: c, onEdit: onEdit),
                  ),
                );
                final field = ReadingRegion(
                  topic: ReadingTopics.baseline,
                  overlayHelp: true,
                  child: _BaselineField(
                    controller: c,
                    onStart: onStart,
                    height: wide
                        ? layout.fieldHeight
                        : layout.compactFieldHeight,
                  ),
                );
                final run = ReadingRegion(
                  topic: ReadingTopics.run,
                  overlayHelp: true,
                  child: QSurface(
                    role: QSurfaceRole.sheet,
                    padding: EdgeInsets.zero,
                    child: _RunRail(
                      controller: c,
                      stretch: wide,
                      onStart: onStart,
                      onPrepare: onPrepare,
                    ),
                  ),
                );
                if (wide) {
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: gap,
                      children: [
                        SizedBox(width: layout.railWidth, child: rail),
                        Expanded(child: field),
                        SizedBox(width: layout.railWidth, child: run),
                      ],
                    ),
                  );
                }
                return QColumn(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  gap: QSpace.base,
                  children: [field, rail, run],
                );
              },
            ),
            const Divider(height: 1),
            QWrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              gap: QSpace.tight,
              children: [
                Text('PRESETS', style: type.kicker),
                for (final preset in WhatIfPreset.values)
                  ActionChip(
                    label: Text(preset.label),
                    onPressed: c.initialized ? () => c.usePreset(preset) : null,
                  ),
              ],
            ),
            Text(
              'Presets fill a proposed change for review. Nothing on this page starts a run.',
              style: type.caption,
            ),
          ],
        ),
      ),
    );
  }
}

class _VersionBadge extends StatelessWidget {
  const _VersionBadge({required this.saved});
  final bool saved;
  @override
  Widget build(BuildContext context) => QBadge(
    WhatIfWords.version(saved: saved),
    ink: context.qlColors.scenario,
  );
}

class _ModelRail extends StatelessWidget {
  const _ModelRail({required this.controller, required this.onEdit});
  final WhatIfController controller;
  final ValueChanged<WhatIfInputSlot> onEdit;
  @override
  Widget build(BuildContext context) {
    final c = controller, b = c.baseline, type = context.qlType;
    final changes = c.inputChangeCount;
    final looseNotes = (c.view.active?.assumptions ?? <String>[])
        .where(
          (n) => !WhatIfInputSlot.values.any((s) => n.startsWith(s.prefix)),
        )
        .length;
    final dataCount = c.datasets
        .where((d) => d.matchupId == c.view.activeId)
        .length;
    // The rail's label row pins and collapses as every card heading does.
    return QPinnedHeading(
      key: const ValueKey('what-if-model-rail'),
      role: QSurfaceRole.sheet,
      gap: QSpace.tight,
      heading: QWrap(
        alignment: WrapAlignment.spaceBetween,
        children: [
          Text('YOUR MODEL', style: type.kicker),
          Text(
            '$changes ${WhatIfWords.changes(changes)}',
            style: type.metadata,
          ),
        ],
      ),
      child: QColumn(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.tight,
      children: [
        for (final slot in WhatIfInputSlot.values)
          Builder(
            builder: (context) {
              final proposals = c.inputProposals(slot);
              final claims = slot == WhatIfInputSlot.claims;
              final proposed =
                  proposals.isNotEmpty ||
                  (claims && looseNotes + dataCount > 0);
              final detail =
                  proposals.firstOrNull ??
                  (claims && looseNotes + dataCount > 0
                      ? '${looseNotes + dataCount} notes and data proposals · not applied'
                      : claims
                      ? slot.description
                      : b == null
                      ? 'Choose a saved matchup'
                      : slot == WhatIfInputSlot.roster
                      ? 'Published personnel · ${b.dateLabel}'
                      : slot == WhatIfInputSlot.opponent
                      ? (c.view.active?.opponent == null
                            ? 'Saved opponent tendencies'
                            : '${c.view.active!.opponent} · saved forecast')
                      : slot.description);
              return QStateSlot(
                key: ValueKey('what-if-slot-${slot.name}'),
                title: slot.label,
                detail: detail,
                status: proposed
                    ? 'PROPOSED'
                    : claims
                    ? 'EMPTY'
                    : b == null
                    ? 'UNSET'
                    : 'INHERITED',
                open: proposed || claims || b == null,
                emphasized: proposed,
                onTap: c.initialized ? () => onEdit(slot) : null,
              );
            },
          ),
        const Divider(),
        Text('COMPARE AGAINST', style: type.kicker),
        Text(
          b == null
              ? 'BASELINE · NOT SELECTED'
              : 'BASELINE · ${b.dateLabel.toUpperCase()}',
          style: type.metadata,
        ),
        Text('MARKET · OPTIONAL', style: type.metadata),
        const Divider(),
        Text('VERSIONS', style: type.kicker),
        Text('BASELINE · READ ONLY', style: type.metadata),
        Text(
          'YOUR DRAFT · NOT RUN',
          style: type.metadata.copyWith(color: context.qlColors.scenario),
        ),
      ],
      ),
    );
  }
}

class _BaselineField extends StatelessWidget {
  const _BaselineField({
    required this.controller,
    required this.onStart,
    required this.height,
  });
  final WhatIfController controller;
  final VoidCallback onStart;
  final double height;
  @override
  Widget build(BuildContext context) {
    final c = controller, b = c.baseline, type = context.qlType;
    final noTeam = c.view.team == null, noMatchup = c.view.active == null;
    final spec = b == null
        ? null
        : TrajectorySpec(
            bundle: b,
            metric: ExplorerMetric.margin,
            indices: const [],
            palette: QuantlayRenderPalette.reference(context),
            all: true,
          );
    return QPlotFrame(
      key: const ValueKey('what-if-baseline-field'),
      shape: QPlotShape.rectangle,
      height: height,
      child: Stack(
        children: [
          if (c.baselineLoading)
            Positioned.fill(
              child: LoadingSurface(
                identity: 'what-if-baseline',
                label: 'Saved baseline',
                height: height,
                layout: SkeletonLayout.chart,
                onRetry: c.loadBaseline,
              ),
            ),
          if (spec != null)
            Positioned.fill(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: context.qlSpacing.horizontal(QSpace.roomy),
                  vertical: context.qlSpacing.vertical(QSpace.band),
                ),
                child: Semantics(
                  image: true,
                  label:
                      '${b!.title}. Read-only baseline: ${grouped(b.populationCount)} saved games, ${grouped(b.paths.length)} recorded paths drawn. No new simulation.',
                  child: RepaintBoundary(
                    child: CustomPaint(
                      key: ValueKey('what-if-baseline-${b.snapshotKey}'),
                      painter: TrajectoryPainter(spec),
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            top: context.qlSpacing.vertical(QSpace.base),
            left: context.qlSpacing.horizontal(QSpace.base),
            right: context.qlSpacing.horizontal(QSpace.base),
            child: QColumn(
              gap: QSpace.hair,
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (b == null && c.baselineLoading)
                  LoadingLine(label: 'The saved baseline', style: type.caption)
                else
                  Text(
                    b?.title ?? 'No saved baseline selected',
                    style: type.caption,
                  ),
                Text('BASELINE · READ ONLY', style: type.kicker),
              ],
            ),
          ),
          Padding(
            padding: context.qlSpacing.cardPadding.copyWith(
              top: 100,
              bottom: 72,
            ),
            child: SizedBox(
              width: double.infinity,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: height - 172),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 370),
                    child: CustomPaint(
                      foregroundPainter: QDashedOutline(
                        color: context.qlScheme.outlineVariant,
                        radius: context.qlShapes.md,
                      ),
                      child: Container(
                        padding: context.qlSpacing.cardPadding,
                        decoration: BoxDecoration(
                          color: QuantlayColors.paperOf(context.qlScheme)
                              .withValues(alpha: .94),
                          borderRadius: BorderRadius.circular(
                            context.qlShapes.md,
                          ),
                        ),
                        child: QColumn(
                          mainAxisSize: MainAxisSize.min,
                          gap: QSpace.tight,
                          children: [
                            Text(
                              'Only the baseline draws here',
                              style: type.finding,
                              textAlign: TextAlign.center,
                            ),
                            Text(
                              c.baselineError ??
                                  (noMatchup
                                      ? 'Choose your team and matchup, then change an input. The saved baseline stays in view.'
                                      : 'Your proposed inputs are ready to review. They do not change this baseline.'),
                              style: type.caption,
                              textAlign: TextAlign.center,
                            ),
                            if (c.baselineError != null)
                              TextButton(
                                onPressed: c.loadBaseline,
                                child: const Text('Retry baseline'),
                              )
                            // Compact: the page's opening card carries this action.
                            else if (noMatchup && !QCompact.of(context))
                              QAction(
                                role: QActionRole.primary,
                                icon: Icons.add,
                                onPressed: c.initialized ? onStart : null,
                                label: noTeam
                                    ? WhatIfWords.startWithTeam
                                    : WhatIfWords.chooseMatchup,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: context.qlSpacing.vertical(QSpace.base),
            left: context.qlSpacing.horizontal(QSpace.base),
            right: context.qlSpacing.horizontal(QSpace.base),
            child: Text(
              b == null
                  ? 'NOTHING RUN YET'
                  : '${grouped(b.populationCount)} SAVED GAMES · ${grouped(b.paths.length)} PATHS DRAWN',
              style: type.metadata,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}

class _RunRail extends StatelessWidget {
  const _RunRail({
    required this.controller,
    required this.stretch,
    required this.onStart,
    required this.onPrepare,
  });
  final WhatIfController controller;
  final bool stretch;
  final VoidCallback onStart, onPrepare;
  @override
  Widget build(BuildContext context) {
    final c = controller, type = context.qlType;
    return QPinnedHeading(
      key: const ValueKey('what-if-run-rail'),
      role: QSurfaceRole.sheet,
      gap: QSpace.tight,
      heading: Text('RUN', style: type.kicker),
      child: QColumn(
      mainAxisSize: stretch ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.tight,
      children: [
        QSurface(
          role: QSurfaceRole.well,
          padding: context.qlSpacing.controlPadding,
          child: QColumn(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            gap: QSpace.tight,
            children: [
              // The count runs to where it lands, by the theme's expression.
              Builder(
                builder: (context) {
                  final total = c.baseline?.populationCount;
                  if (total == null) {
                    return Text('0 / —', style: type.dataMedium);
                  }
                  final motion = context.qlExpression.motionOf(context, QExpression.density);
                  return TweenAnimationBuilder<int>(
                    tween: IntTween(begin: 0, end: total),
                    duration: motion.duration,
                    curve: motion.curve,
                    builder: (context, shown, _) => Text(
                      '0 / ${grouped(shown)}',
                      style: type.dataMedium,
                      semanticsLabel: '0 / ${grouped(total)}',
                    ),
                  );
                },
              ),
              Text('NOT RUN', style: type.metadata),
            ],
          ),
        ),
        const Divider(),
        Text('COMPARE AGAINST', style: type.kicker),
        OutlinedButton(
          onPressed: c.baseline == null
              ? null
              : c.view.active?.snapshot == null
              ? onStart
              : c.loading
              ? null
              : () => c.openSaved(baselineOnly: true),
          child: QRow(
            gap: QSpace.tight,
            children: [
              const Expanded(child: Text('Baseline forecast')),
              Text('DEFAULT', style: type.metadata),
            ],
          ),
        ),
        Tooltip(
          message: 'Market comparison becomes available with a completed run.',
          child: OutlinedButton(
            onPressed: null,
            child: QRow(
              gap: QSpace.tight,
              children: [
                const Expanded(child: Text('Market')),
                Text('OPTIONAL', style: type.metadata),
              ],
            ),
          ),
        ),
        if (c.view.active != null) ...[
          if (stretch) const Spacer() else const QGap(QSpace.base),
          TextButton(
            onPressed: onPrepare,
            child: const Text('Prepare run request'),
          ),
        ],
      ],
      ),
    );
  }
}
