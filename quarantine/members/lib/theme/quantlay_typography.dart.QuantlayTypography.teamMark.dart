// Cut from lib/theme/quantlay_typography.dart on 2026-09-24 (stale-code quarantine).
// Symbols: QuantlayTypography.teamMark.
// Why stale: No caller.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/theme/quantlay_typography.dart lines 85-95 (QuantlayTypography.teamMark) ----
  /// A team mark inside matchup imagery: large, tight, warm white in both
  /// themes, because it sits on the team's own dark field rather than on a
  /// themed surface. Scaled to its frame by the caller.
  static TextStyle teamMark(ThemeData theme) => const TextStyle(
    fontFamily: family,
    fontSize: 40,
    height: 1,
    fontWeight: FontWeight.w600,
    letterSpacing: .5,
    color: QuantlayColors.bone,
  );
