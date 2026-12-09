// Cut from lib/widgets/matchup_scene.dart on 2026-09-24 (stale-code quarantine).
// Symbols: MatchupFieldFit.minReadableWidth.
// Why stale: No caller.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/widgets/matchup_scene.dart lines 321-367 (MatchupFieldFit.minReadableWidth) ----
  /// The smallest card width at which both teams' codes fit whole, with
  /// their AWAY / HOME labels, inside [family]'s contour over a band
  /// [mediaHeight] tall at the reader's text scale — the fit report a rail
  /// can size its readable slots from instead of a fixed floor. Pure
  /// geometry and text measurement; no widgets. Returns null when no width
  /// up to [ceiling] holds them, which a parent treats as "simpler
  /// presentation".
  static double? minReadableWidth(
    BuildContext context, {
    required MatchupContourFamily family,
    required double mediaHeight,
    required QuantlayTeamIdentity away,
    required QuantlayTeamIdentity home,
    double floor = 200,
    double ceiling = 480,
    double step = 4,
  }) {
    for (var width = floor; width <= ceiling; width += step) {
      final field = Size(width, mediaHeight);
      // The contour is evaluated for a card whose band is the field; the
      // caption below only makes the lower corners farther away.
      final contour = MatchupContour.readable(
        family,
        Size(width, mediaHeight * 1.8),
        mediaHeight: mediaHeight,
      );
      var holds = true;
      for (final (isHome, team) in [(false, away), (true, home)]) {
        final fit = solve(
          context,
          contour: contour,
          surface: Size(width, mediaHeight * 1.8),
          field: field,
          home: isHome,
          code: team.abbreviation,
          name: team.abbreviation,
          details: false,
        );
        if (!fit.fits || !fit.role) {
          holds = false;
          break;
        }
      }
      if (holds) return width;
    }
    return null;
  }
