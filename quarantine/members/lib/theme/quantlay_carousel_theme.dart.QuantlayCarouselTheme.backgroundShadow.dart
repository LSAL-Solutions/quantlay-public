// Cut from lib/theme/quantlay_carousel_theme.dart on 2026-09-24 (stale-code quarantine).
// Symbols: QuantlayCarouselTheme.backgroundShadow.
// Why stale: No caller.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/theme/quantlay_carousel_theme.dart lines 109-111 (QuantlayCarouselTheme.backgroundShadow) ----
  /// Interaction tone comes from the surface itself, never an accent hue.
  static Color backgroundShadow(Color background) =>
      Color.lerp(background, Colors.black, .16)!;
