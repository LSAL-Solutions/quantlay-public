import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../layout/spacing.dart';
import '../theme.dart';

/// A named state with its source made explicit. Proposed and empty slots have
/// an open, dashed outline; inherited inputs stay on a quiet solid surface.
class QStateSlot extends StatelessWidget {
  const QStateSlot({
    super.key,
    required this.title,
    required this.detail,
    required this.status,
    this.open = false,
    this.emphasized = false,
    this.onTap,
  });
  final String title, detail, status;
  final bool open, emphasized;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final shape = context.qlShapes.control;
    final color = emphasized
        ? context.qlColors.scenario
        : context.qlScheme.onSurfaceVariant;
    return Semantics(
      button: onTap != null,
      onTap: onTap,
      label: '$title. $detail. $status',
      excludeSemantics: true,
      child: CustomPaint(
        foregroundPainter: open
            ? QDashedOutline(
                color: context.qlScheme.outlineVariant,
                radius: context.qlShapes.sm,
              )
            : null,
        child: Material(
          color: open ? Colors.transparent : QuantlayColors.quietOf(context.qlScheme),
          shape: open
              ? shape
              : shape.copyWith(
                  side: BorderSide(color: context.qlScheme.outlineVariant),
                ),
          child: InkWell(
            onTap: onTap,
            customBorder: shape,
            child: Padding(
              padding: context.qlSpacing.selectorPadding,
              child: QRow(
                gap: QSpace.tight,
                children: [
                  Expanded(
                    child: QColumn(
                      gap: QSpace.hair,
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: context.qlType.labelMultiline),
                        Text(
                          detail,
                          style: context.qlType.metadata,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Text(
                    status,
                    style: context.qlType.metadata.copyWith(color: color),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shared outline for an unfilled slot or an as-yet empty result.
class QDashedOutline extends CustomPainter {
  const QDashedOutline({required this.color, required this.radius});
  final Color color;
  final double radius;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(.5),
          Radius.circular(radius),
        ),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in path.computeMetrics()) {
      for (double d = 0; d < metric.length; d += 7) {
        canvas.drawPath(
          metric.extractPath(d, math.min(d + 4, metric.length)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(QDashedOutline old) =>
      color != old.color || radius != old.radius;
}
