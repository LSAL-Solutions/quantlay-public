// Stale cases cut from test/research_build_test.dart on 2026-09-24 (stale-code quarantine).
// They need symbols from quarantined lib files: ResearchBuildTools (lib/features/builds/build_tools.dart).
// Cases sat inside main(); they use main()-local helpers controller(), row(), win, add() that stay in the live file.
// Original line ranges (1-based, in the unedited file, which is kept whole at
// quarantine/test/research_build_test.orig.dart): 306-337, 384-396.
// To restore: paste each block back at its line, or restore the .orig.dart file.
// This snippet is not a standalone library and is not analyzed.

// ---- test/research_build_test.dart lines 306-337 ----
  test('typed tools bind intended build and revision, with idempotent retries and undo', () {
    final c = controller()..create(name: 'First');
    final b = c.active!, tools = ResearchBuildTools(c, b);
    c.create(name: 'Second');
    final receipt = tools.mutate(
      requestId: 'request-1',
      operation: BuildOperation.add,
      clause: row('a', win),
    );
    expect(c.active!.name, 'Second');
    expect(c.find(b.id)!.clauses.length, 1);
    expect(
      tools.mutate(
        requestId: 'request-1',
        operation: BuildOperation.add,
        clause: row('a', win),
      ),
      same(receipt),
    );
    expect(
      () => tools.mutate(
        requestId: 'different',
        operation: BuildOperation.rename,
        name: 'Late',
      ),
      throwsA(isA<BuildConflict>()),
    );
    expect(c.undo(receipt), isTrue);
    expect(c.find(b.id)!.clauses, isEmpty);
    expect(c.find(b.id)!.revision, greaterThan(receipt.after.revision));
    c.dispose();
  });

// ---- test/research_build_test.dart lines 384-396 ----
  test(
    'account change clears private visible builds and rejects old tool context',
    () {
      final c = controller();
      c.bindOwner('account-a');
      c.create(name: 'Private');
      final tools = ResearchBuildTools(c, c.active!);
      c.bindOwner('guest');
      expect(c.builds, isEmpty);
      expect(() => tools.duplicate('retry'), throwsA(isA<BuildConflict>()));
      c.dispose();
    },
  );
