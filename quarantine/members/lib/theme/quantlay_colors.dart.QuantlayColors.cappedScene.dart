// Cut from lib/theme/quantlay_colors.dart on 2026-09-24 (stale-code quarantine).
// Symbols: QuantlayColors.cappedScene.
// Why stale: No caller.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/theme/quantlay_colors.dart lines 43-51 (QuantlayColors.cappedScene) ----
  /// The scene keeps its weather hue, below the chroma of selected data.
  /// Scene pigments stay muted, but a scene has to keep enough of its own hue
  /// to be the hour it depicts: washing the colour out to gain separation is
  /// what makes every sky converge on the same grey. Separation is won by
  /// moving the value instead — see the scene's clamp.
  static Color cappedScene(Color color) {
    final hsl = HSLColor.fromColor(color);
    return hsl.withSaturation(hsl.saturation.clamp(0.0, .26)).toColor();
  }
