// Cut from lib/theme/quantlay_matchup_shapes.dart on 2026-09-24 (stale-code quarantine).
// Symbols: QuantlayMatchupShapes.previewRadii.
// Why stale: No caller.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/theme/quantlay_matchup_shapes.dart lines 99-119 (QuantlayMatchupShapes.previewRadii) ----
  /// Hover/focus opens the quieter corners; selection strengthens the large
  /// corners. Both stay in the assigned family, with distinct settled forms.
  static BorderRadius previewRadii(
    BorderRadius resting,
    MatchupProminence prominence,
    double width,
  ) {
    final extra = math.min(
      width * .045,
      prominence == MatchupProminence.compact ? 5.0 : 14.0,
    );
    final least = math.min(resting.topLeft.x, resting.topRight.x);
    Radius preview(Radius corner) =>
        Radius.circular(corner.x <= least * 1.3 ? corner.x + extra : corner.x);
    return BorderRadius.only(
      topLeft: preview(resting.topLeft),
      topRight: preview(resting.topRight),
      bottomLeft: preview(resting.bottomLeft),
      bottomRight: preview(resting.bottomRight),
    );
  }
