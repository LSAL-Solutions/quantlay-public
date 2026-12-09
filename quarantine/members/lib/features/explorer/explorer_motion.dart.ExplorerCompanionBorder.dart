// Cut from lib/features/explorer/explorer_motion.dart on 2026-09-24 (stale-code quarantine).
// Symbols: ExplorerCompanionBorder.
// Why stale: No caller.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/features/explorer/explorer_motion.dart lines 134-207 (ExplorerCompanionBorder) ----
/// Rounded rectangle → soft four-lobed frame with the same cubic topology.
/// Decorative shape only: its area carries no quantitative meaning.
class ExplorerCompanionBorder extends OutlinedBorder {
  const ExplorerCompanionBorder({super.side, this.expression = 0});
  final double expression;
  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);
  @override
  ExplorerCompanionBorder copyWith({BorderSide? side}) =>
      ExplorerCompanionBorder(side: side ?? this.side, expression: expression);
  @override
  ShapeBorder scale(double t) =>
      ExplorerCompanionBorder(side: side.scale(t), expression: expression);
  Path path(Rect r) {
    final e = expression.clamp(0.0, 1.0), w = r.width, h = r.height;
    final x = r.left, y = r.top;
    final radius = 24.0, dip = 14 * e;
    return Path()
      ..moveTo(x + radius, y)
      ..cubicTo(x + w * .28, y, x + w * .36, y + dip, x + w * .5, y + dip)
      ..cubicTo(x + w * .64, y + dip, x + w * .72, y, x + w - radius, y)
      ..quadraticBezierTo(r.right, y, r.right, y + radius)
      ..cubicTo(
        r.right,
        y + h * .28,
        r.right - dip,
        y + h * .36,
        r.right - dip,
        y + h * .5,
      )
      ..cubicTo(
        r.right - dip,
        y + h * .64,
        r.right,
        y + h * .72,
        r.right,
        r.bottom - radius,
      )
      ..quadraticBezierTo(r.right, r.bottom, r.right - radius, r.bottom)
      ..cubicTo(
        x + w * .72,
        r.bottom,
        x + w * .64,
        r.bottom - dip,
        x + w * .5,
        r.bottom - dip,
      )
      ..cubicTo(
        x + w * .36,
        r.bottom - dip,
        x + w * .28,
        r.bottom,
        x + radius,
        r.bottom,
      )
      ..quadraticBezierTo(x, r.bottom, x, r.bottom - radius)
      ..cubicTo(x, y + h * .72, x + dip, y + h * .64, x + dip, y + h * .5)
      ..cubicTo(x + dip, y + h * .36, x, y + h * .28, x, y + radius)
      ..quadraticBezierTo(x, y, x + radius, y)
      ..close();
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => path(rect);
  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      path(rect.deflate(side.width));
  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style != BorderStyle.none) {
      canvas.drawPath(path(rect.deflate(side.width / 2)), side.toPaint());
    }
  }
}
