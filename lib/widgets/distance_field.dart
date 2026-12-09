import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Distance expressed from one origin. The caller supplies measured remaining
/// distance and its scale; the arcs are divisions of that scale, not events.
/// There is no local animation or clock, and unknown distance has no drawing.
class QDistanceField extends StatelessWidget {
  const QDistanceField({
    super.key,
    required this.remaining,
    required this.total,
    required this.label,
  });
  final double? remaining, total;
  final String label;
  @override
  Widget build(BuildContext context) {
    final known =
        remaining != null &&
        total != null &&
        remaining!.isFinite &&
        total!.isFinite &&
        total! > 0;
    return Semantics(
      label: label,
      child: IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: QDistanceFieldPainter(
              remaining: known ? (remaining! / total!).clamp(0.0, 1.0) : null,
              ink: context.qlScheme.onSurfaceVariant,
              state: QuantlaySurfaces.of(context).focus,
              direction: Directionality.of(context),
            ),
          ),
        ),
      ),
    );
  }
}

class QDistanceFieldPainter extends CustomPainter {
  const QDistanceFieldPainter({
    required this.remaining,
    required this.ink,
    required this.state,
    required this.direction,
  });
  final double? remaining;
  final Color ink, state;
  final TextDirection direction;
  @override
  void paint(Canvas canvas, Size size) {
    final distance = remaining;
    if (distance == null || size.isEmpty) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (direction == TextDirection.rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    final origin = Offset(4, size.height / 2);
    final extent = math.max(0.0, size.width - 8) * distance;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    if (extent >= 1) {
      for (var i = 1; i <= 5; i++) {
        final x = extent * i / 5;
        pen.color = ink.withValues(alpha: .54 - i * .065);
        canvas.drawPath(
          Path()
            ..moveTo(origin.dx + x * .78, 2)
            ..quadraticBezierTo(
              origin.dx + x * 1.2,
              origin.dy,
              origin.dx + x * .78,
              size.height - 2,
            ),
          pen,
        );
      }
    }
    canvas.drawCircle(origin, 2.5, Paint()..color = state);
    canvas.restore();
  }

  @override
  bool shouldRepaint(QDistanceFieldPainter old) =>
      remaining != old.remaining ||
      ink != old.ink ||
      state != old.state ||
      direction != old.direction;
}
