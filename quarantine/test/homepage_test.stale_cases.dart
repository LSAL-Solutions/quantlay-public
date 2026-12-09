// Stale cases cut from test/homepage_test.dart on 2026-09-24 (stale-code quarantine).
// They need symbols from quarantined lib files: HomepagePreference (lib/features/homepage/homepage_preference.dart).
// Case sat inside main().
// Original line ranges (1-based, in the unedited file, which is kept whole at
// quarantine/test/homepage_test.orig.dart): 77-87.
// To restore: paste each block back at its line, or restore the .orig.dart file.
// This snippet is not a standalone library and is not analyzed.

// ---- test/homepage_test.dart lines 77-87 ----
  test('row visibility is independent of hero completion and is stable during the visit', () {
    final row = HomepagePreference(seen: false, persist: false);
    expect(row.returning, isFalse);
    row.markVisible();
    expect(row.returning, isFalse);
    row.showLatest();
    expect(row.returning, isTrue);
    row.exploreBasics();
    expect(row.returning, isFalse);
    row.dispose();
  });
