// Cut from lib/features/review/review_repository.dart on 2026-09-24 (stale-code quarantine).
// Symbols: reviewContext.
// Why stale: No caller.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/features/review/review_repository.dart lines 294-313 (reviewContext) ----
/// Explicit export context for a future conversational answer. Opening this
/// context never submits a message or starts a simulation.
String reviewContext(CompletedReview review, String measure) => jsonEncode({
  'object': 'QuantlayReviewContextV1',
  'gameId': review.actual.gameId,
  'forecastId': review.receipt?.id,
  'forecastDigest': review.receipt?.digest,
  'actual': {
    'home': review.actual.home,
    'away': review.actual.away,
    'homeScore': review.actual.homeScore,
    'awayScore': review.actual.awayScore,
    'source': review.actual.source,
    'url': review.actual.url,
    'updatedAt': review.actual.updatedAt.toIso8601String(),
    'revision': review.actual.revision,
  },
  'measure': measure,
  'matched': review.matched,
});
