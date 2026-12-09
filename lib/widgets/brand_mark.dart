import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// The Q's ring at radius [r] about [c], leaned as the wordmark's letters
/// lean (the brand's lean field at the full cut; `leaned_ring` in
/// scripts/export_brand.py draws the same): the downstream side tilts with
/// the flow and drops, the upstream side holds. A point at angle a moves
/// r · .26 · (½ − sin a) · g along and r · 5/54 · g down, with
/// g = max(0, cos a)^1.5.
Path leanedRing(Offset c, double r, {int steps = 120}) {
  final path = Path();
  for (var i = 0; i < steps; i++) {
    final a = 2 * math.pi * i / steps;
    final g = math.pow(math.max(0.0, math.cos(a)), 1.5).toDouble();
    final x = c.dx + r * math.cos(a) + r * .26 * (.5 - math.sin(a)) * g;
    final y = c.dy + r * math.sin(a) + r * 5 / 54 * g;
    if (i == 0) {
      path.moveTo(x, y);
    } else {
      path.lineTo(x, y);
    }
  }
  return path..close();
}

/// Optical small-size version of the Q in the wordmark. This is identity art;
/// its origin and outgoing tail do not represent a live simulation.
class QuantlayApertureMark extends StatelessWidget {
  const QuantlayApertureMark({super.key, required this.extent});
  final double extent;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'Quantlay',
    child: SizedBox.square(
      dimension: extent,
      child: CustomPaint(
        painter: _AperturePainter(
          ink: context.qlNav.inactive,
          accent: context.qlScheme.primary,
          core: context.qlNav.selectedLabel,
        ),
      ),
    ),
  );
}

class _AperturePainter extends CustomPainter {
  const _AperturePainter({
    required this.ink,
    required this.accent,
    required this.core,
  });
  final Color ink, accent, core;

  /// The wordmark's Q alone (the app icon's geometry, without its tile):
  /// the ring, the origin and three paths fanning out of it with their
  /// curve. One straight tail read as a magnifier. Below 20 logical pixels
  /// the ring and the one full path gain weight and the fainter two leave.
  static final _paths = [
    (
      _fan(const Offset(56, 62), const Offset(74, 61), const Offset(96, 58)),
      4.6,
      .55,
    ),
    (
      _fan(const Offset(57, 67), const Offset(76, 71), const Offset(96, 70)),
      7.0,
      1.0,
    ),
    (
      _fan(const Offset(56, 72), const Offset(75, 81), const Offset(96, 83)),
      4.6,
      .55,
    ),
  ];

  /// The ring, leaned by the wordmark's field (owner 2026-09-29: "lean").
  static final _ring = leanedRing(const Offset(37, 43), 24);

  static Path _fan(Offset c1, Offset c2, Offset end) => Path()
    ..moveTo(37, 43)
    ..lineTo(44, 50)
    ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, end.dx, end.dy);

  @override
  void paint(Canvas canvas, Size size) {
    final small = size.shortestSide < 20;
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    canvas.drawPath(
      _ring,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = small ? 10.5 : 7.5
        ..color = ink,
    );
    for (final (path, width, alpha) in _paths) {
      if (small && alpha < 1) continue;
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = small ? width * 1.5 : width
          ..color = accent.withValues(alpha: accent.a * alpha),
      );
    }
    canvas.drawCircle(
      const Offset(37, 43),
      small ? 5.5 : 6.5,
      Paint()..color = core,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AperturePainter old) =>
      ink != old.ink || accent != old.accent || core != old.core;
}

/// Compact-header-only identity; one curve leaves the same origin as the mark.
class QuantlayCompactMark extends StatelessWidget {
  const QuantlayCompactMark({super.key});
  @override
  Widget build(BuildContext context) => SizedBox(width: 52, height: 36,
    child: CustomPaint(painter: _CompactMarkPainter(context.qlNav.inactive,
      context.qlScheme.primary, context.qlNav.selectedLabel)));
}
class _CompactMarkPainter extends CustomPainter {
  _CompactMarkPainter(this.ink, this.accent, this.core);
  final Color ink, accent, core;
  static final _ring = leanedRing(const Offset(17, 17), 14);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(_ring, Paint()..color=ink..style=PaintingStyle.stroke..strokeWidth=2);
    canvas.drawPath(Path()..moveTo(17, 17)..quadraticBezierTo(27, 32, 50, 31), Paint()..color=accent..style=PaintingStyle.stroke..strokeWidth=2..strokeCap=StrokeCap.round);
    canvas.drawCircle(const Offset(17, 17), 2.5, Paint()..color=core);
  }
  @override
  bool shouldRepaint(_CompactMarkPainter old) => old.ink!=ink || old.accent!=accent || old.core!=core;
}
