import '../layout/spacing.dart';

import 'package:flutter/material.dart';

import '../theme.dart';
import 'population_label.dart';

export 'section_header.dart';
export 'action.dart';

class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Text(
    text,
    semanticsLabel: text,
    style: context.qlType.kicker,
  );
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.children,
    this.padding,
    this.border = true,
  });
  final List<Widget> children;
  final double? padding;
  final bool border;
  @override
  Widget build(BuildContext context) => Container(
    padding: padding == null
        ? context.qlSpacing.cardPadding
        : EdgeInsets.all(padding!),
    decoration: BoxDecoration(
      border: border
          ? Border.all(color: context.qlScheme.outlineVariant)
          : null,
    ),
    child: QColumn(
      crossAxisAlignment: CrossAxisAlignment.start,
      gap: QSpace.base,
      children: children,
    ),
  );
}

/// A small outlined badge in the theme's badge tokens: a fact about what it
/// sits beside (its plan, its version), never a control.
class QBadge extends StatelessWidget {
  const QBadge(this.label, {super.key, this.ink});
  final String label;
  final Color? ink;
  @override
  Widget build(BuildContext context) {
    final color = ink ?? context.qlScheme.onSurfaceVariant;
    // A wash of its ink, never an outline.
    return Container(
      padding: context.qlSpacing.badgePadding,
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(context.qlShapes.xs),
      ),
      child: Text(label, style: context.qlType.metadata.copyWith(color: color)),
    );
  }
}

class QChip extends StatelessWidget {
  const QChip(
    this.label, {
    super.key,
    required this.onTap,
    this.selected = false,
    this.count,
    this.total,
    this.readout,
    this.tooltip,
  }) : assert((count == null) == (total == null));
  final String label;
  final String? readout;
  final VoidCallback onTap;
  final bool selected;
  final int? count, total;

  /// Where the chip's line comes from, when it names one.
  final String? tooltip;
  @override
  Widget build(BuildContext context) => FilterChip(
    label: count == null
        ? Text(label)
        : QPopulationLabel(
            label: label,
            count: count!,
            total: total!,
            readout: readout,
          ),
    tooltip: tooltip,
    selected: selected,
    onSelected: (_) => onTap(),
  );
}

class ActionLink extends StatelessWidget {
  const ActionLink(this.label, {super.key, required this.onTap});
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    style: QuantlayComponentThemes.actionLink(context),
    child: QRow(
      mainAxisSize: MainAxisSize.min,
      gap: QSpace.tight,
      children: [
        Flexible(child: Text(label)),
        const Icon(Icons.north_east, size: 14),
      ],
    ),
  );
}
