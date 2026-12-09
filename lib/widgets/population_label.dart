import 'package:flutter/material.dart';

import '../layout/spacing.dart';
import '../theme.dart';

/// Shared population typography for controls and factual statements. The
/// maximum footprint is reserved, so a count change does not move neighbours.
/// Page titles, matchup headers and prose keep their ordinary named roles.
class QPopulationText extends StatelessWidget {
  const QPopulationText({
    super.key,
    required this.label,
    required this.count,
    required this.total,
    this.role = QPopulationRole.control,
    this.ink,
  });
  final String label;
  final int count, total;
  final QPopulationRole role;
  final Color? ink;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final share = QuantlayPopulationType.share(count, total);
    final color = ink ?? DefaultTextStyle.of(context).style.color;
    TextStyle style(double? value) =>
        type.populationLabel(value, role: role).copyWith(color: color);
    if (share == null) return Text(label, style: style(null));
    final media = MediaQuery.of(context);
    final still = media.disableAnimations || media.accessibleNavigation;
    final text = still
        ? Text(label, style: style(share))
        : TweenAnimationBuilder<double>(
            tween: Tween(begin: share, end: share),
            duration: type.population.duration,
            curve: type.population.curve,
            builder: (context, value, _) => Text(label, style: style(value)),
          );
    return Stack(
      alignment: AlignmentDirectional.centerStart,
      children: [
        // RichText reserves geometry only; it is neither spoken nor painted.
        ExcludeSemantics(
          child: Opacity(
            opacity: 0,
            child: RichText(
              text: TextSpan(text: label, style: style(1)),
              textScaler: media.textScaler,
            ),
          ),
        ),
        Positioned.fill(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: text,
          ),
        ),
      ],
    );
  }
}

/// The number is always exact and beside its weighted label. The denominator
/// is exposed to assistive technology even in a compact control.
class QPopulationLabel extends StatelessWidget {
  const QPopulationLabel({
    super.key,
    required this.label,
    required this.count,
    required this.total,
    this.role = QPopulationRole.control,
    this.showTotal = false,
    this.readout,
    this.ink,
  });
  final String label;

  /// A bounded weighted read; never styled as an exact population count.
  final String? readout;
  final int count, total;
  final QPopulationRole role;
  final bool showTotal;
  final Color? ink;

  @override
  Widget build(BuildContext context) {
    final known = QuantlayPopulationType.share(count, total) != null;
    final color = ink ?? DefaultTextStyle.of(context).style.color;
    // A bounded read is a range, not a share: it goes unweighted, as missing
    // evidence does, never drawn as the whole population.
    final title = readout != null
        ? Text(
            label,
            style: context.qlType
                .populationLabel(null, role: role)
                .copyWith(color: color),
          )
        : QPopulationText(
            label: label,
            count: count,
            total: total,
            role: role,
            ink: color,
          );
    final value =
        readout ??
        (known
            ? '${_grouped(count)}${showTotal ? ' / ${_grouped(total)}' : ''}'
            : 'Not counted');
    final reserved =
        readout ??
        (known
            ? '${_grouped(total)}${showTotal ? ' / ${_grouped(total)}' : ''}'
            : value);
    final numberStyle = context.qlType.data.copyWith(color: color);
    final number = Stack(
      alignment: AlignmentDirectional.centerEnd,
      children: [
        ExcludeSemantics(
          child: Opacity(
            opacity: 0,
            child: RichText(
              text: TextSpan(text: reserved, style: numberStyle),
              textScaler: MediaQuery.textScalerOf(context),
            ),
          ),
        ),
        Positioned.fill(
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Text(value, style: numberStyle),
          ),
        ),
      ],
    );
    Widget row() => QRow(
      mainAxisSize: MainAxisSize.min,
      gap: QSpace.base,
      children: [
        Flexible(child: title),
        number,
      ],
    );
    return Semantics(
      label: readout != null
          ? '$label: $readout'
          : known
          ? '$label: ${_grouped(count)} of ${_grouped(total)}'
          : '$label: not counted',
      excludeSemantics: true,
      child: !showTotal
          ? row()
          : LayoutBuilder(
              builder: (context, bounds) {
                double width(String value, TextStyle style) {
                  final text = TextPainter(
                    text: TextSpan(text: value, style: style),
                    textDirection: Directionality.of(context),
                    textScaler: MediaQuery.textScalerOf(context),
                  )..layout();
                  final result = text.width;
                  text.dispose();
                  return result;
                }

                final wanted =
                    width(
                      label,
                      context.qlType.populationLabel(1, role: role),
                    ) +
                    width(reserved, numberStyle) +
                    context.qlSpacing.horizontal(QSpace.base);
                return wanted <= bounds.maxWidth
                    ? row()
                    : QColumn(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        gap: QSpace.tight,
                        children: [title, number],
                      );
              },
            ),
    );
  }
}

/// Determinate work uses the same share as a question. No elapsed-time tween
/// invents completions, and a finished label stops at the reported count.
class QPopulationProgress extends StatelessWidget {
  const QPopulationProgress({
    super.key,
    required this.completed,
    required this.total,
  });
  final int completed, total;

  @override
  Widget build(BuildContext context) {
    final share = QuantlayPopulationType.share(completed, total);
    return Semantics(
      label: share == null
          ? 'Run progress unavailable'
          : 'Run progress: $completed of $total games',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(context.qlShapes.sm),
        child: Stack(
          children: [
            if (share != null)
              Positioned.fill(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FractionallySizedBox(
                    widthFactor: share,
                    heightFactor: 1,
                    child: ColoredBox(
                      color: context.qlScheme.onSurface.withValues(alpha: .1),
                    ),
                  ),
                ),
              ),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: context.qlSpacing.selectorPadding,
                child: QPopulationLabel(
                  label: share == 1 ? 'Done' : 'Running',
                  count: completed,
                  total: total,
                  showTotal: true,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _grouped(int value) => value.toString().replaceAllMapped(
  RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
  (match) => '${match[1]},',
);
