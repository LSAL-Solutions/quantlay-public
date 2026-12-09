// Cut from lib/features/explorer/explorer_companions.dart on 2026-09-24 (stale-code quarantine).
// Symbols: frequencySentence.
// Why stale: No caller.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/features/explorer/explorer_companions.dart lines 29-36 (frequencySentence) ----
String frequencySentence(double chance) {
  final inTen = chance * 10;
  // Keep very small/large chances legible instead of rounding them to zero/ten.
  if (inTen < .5 || inTen > 9.5) {
    return 'That happens in ${(chance * 100).toStringAsFixed(1)}% of the simulated games.';
  }
  return 'That happens in about ${inTen.round()} of every 10 simulated games.';
}
