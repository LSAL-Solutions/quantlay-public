// Cut from lib/widgets/matchup_rail.dart on 2026-09-24 (stale-code quarantine).
// Symbols: measureRailText.
// Why stale: No caller.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/widgets/matchup_rail.dart lines 994-1011 (measureRailText) ----
/// The height a block of text needs at [width], for reserving a stable row.
double measureRailText(
  BuildContext context,
  String value,
  TextStyle style,
  double width, {
  int? maxLines,
}) {
  final painter = TextPainter(
    text: TextSpan(text: value, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: maxLines,
  )..layout(maxWidth: math.max(0, width));
  final height = painter.height;
  painter.dispose();
  return height;
}
