// Cut from lib/theme/quantlay_typography.dart on 2026-09-24 (stale-code quarantine).
// Symbols: QuantlayTypography.editorialStatement, QuantlayTypography.mapMarker.
// Why stale: No caller.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/theme/quantlay_typography.dart lines 36-43 (QuantlayTypography.editorialStatement, QuantlayTypography.mapMarker) ----
  static TextStyle editorialStatement(ThemeData theme, double width) =>
      theme.extension<QuantlayTypeTokens>()?.displayLarge ??
      theme.textTheme.displayLarge!;

  static TextStyle mapMarker(ThemeData theme, double size) => theme
      .textTheme
      .labelMedium!
      .copyWith(fontSize: size, color: theme.colorScheme.onSurface);
