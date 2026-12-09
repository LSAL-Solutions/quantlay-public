// Cut from lib/theme/quantlay_action_tokens.dart on 2026-09-24 (stale-code quarantine).
// Symbols: AskArchBorder.
// Why stale: Its own comment says no token uses it since the corner ruling; no caller names it.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/theme/quantlay_action_tokens.dart lines 118-161 (AskArchBorder) ----
/// The ask's former arch. No token uses it since the corner ruling; kept for
/// any caller that names it.
@immutable
class AskArchBorder extends OutlinedBorder {
  const AskArchBorder({super.side});

  Path _path(Rect rect) {
    final rise = rect.height * .35;
    return Path()
      ..moveTo(rect.left, rect.bottom)
      ..lineTo(rect.left, rect.top + rise)
      ..quadraticBezierTo(
        rect.center.dx,
        rect.top - rise,
        rect.right,
        rect.top + rise,
      )
      ..lineTo(rect.right, rect.bottom)
      ..close();
  }

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.strokeInset);
  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect);
  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      _path(rect.deflate(side.strokeInset));
  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style != BorderStyle.none) {
      canvas.drawPath(
        _path(rect.deflate(side.strokeInset / 2)),
        side.toPaint(),
      );
    }
  }

  @override
  AskArchBorder copyWith({BorderSide? side}) =>
      AskArchBorder(side: side ?? this.side);
  @override
  AskArchBorder scale(double t) => AskArchBorder(side: side.scale(t));
}
