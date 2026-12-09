// Stale cases cut from test/game_spine_test.dart on 2026-09-24 (stale-code quarantine).
// They need symbols from quarantined lib files: GameFinding (lib/features/explorer/game_finding.dart).
// Cases sat inside main(); they use the top-level helper loaded() that stays in the live file.
// Original line ranges (1-based, in the unedited file, which is kept whole at
// quarantine/test/game_spine_test.orig.dart): 86-259.
// To restore: paste each block back at its line, or restore the .orig.dart file.
// This snippet is not a standalone library and is not analyzed.

// ---- test/game_spine_test.dart lines 86-259 ----
  testWidgets('a rail click updates finding; attack view keeps that claim', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = await loaded();
    final analyst = WorkspaceAnalyst(c);
    await analyst.submit('Explain this matchup');
    addTearDown(analyst.dispose);
    addTearDown(c.dispose);
    final row = gameMarketRows(c).first;
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                GameFinding(controller: c),
                GameMarketRail(controller: c),
                AttackMatchupPanel(
                  facts: analyst.facts,
                  controller: c,
                  onExplore: (_) {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final target = find.byKey(
      ValueKey('market-row:${row.definition.identity}'),
    );
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(c.fullCount, row.count);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('game-finding-count')))
          .data,
      grouped(row.count),
    );
    final finding = tester
        .widget<Text>(find.byKey(const ValueKey('game-finding-sentence')))
        .data;
    expect(finding, isNot(contains('price')));
    expect(finding, contains('of every 100 games we ran'));
    final zones = find.text('Zones');
    await tester.ensureVisible(zones);
    await tester.tap(zones);
    await tester.pumpAndSettle();
    expect(c.fullCount, row.count);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('game-finding-sentence')))
          .data,
      finding,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('finding head removes one condition or clears the question', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = await loaded();
    addTearDown(c.dispose);
    c.clearFilters();
    final clauses = [
      MarketClause(
        id: 'margin',
        definition: MarketDefinition.forQuestion(
          c.bundle!,
          ExplorerQuestion.homeBySeven,
        ),
      ),
      MarketClause(
        id: 'total',
        definition: MarketDefinition.forQuestion(
          c.bundle!,
          ExplorerQuestion.over,
        ),
      ),
    ];
    void apply(MarketJoin join) {
      c.market.replaceQuery(
        MarketQuery(
          snapshotKey: c.bundle!.snapshotKey,
          revision: 1,
          clauses: clauses,
          join: join,
          displayLabel: 'Evening view',
        ),
      );
      expect(c.market.apply(), isTrue);
    }

    int? viewedCount;
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Center(
              child: SizedBox(
                width: 580,
                child: ListenableBuilder(
                  listenable: c,
                  builder: (context, _) => GameFinding(
                    controller: c,
                    actions: MarketFilterControls(
                      explorer: c,
                      onResults: () => viewedCount = c.fullCount,
                      onBuild: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    for (final join in MarketJoin.values) {
      apply(join);
      await tester.pumpAndSettle();
      final sentence = tester
          .widget<Text>(find.byKey(const ValueKey('game-finding-sentence')))
          .data!;
      expect(
        sentence,
        contains(switch (join) {
          MarketJoin.all => ' and ',
          MarketJoin.any => ' or ',
          MarketJoin.without => ' without games where ',
        }),
      );
      expect(sentence, isNot(contains('Evening view')));
      expect(find.byType(InputChip), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    }
    await tester.tap(find.byKey(const ValueKey('finding-view-matches')));
    expect(viewedCount, c.fullCount);
    await tester.tap(find.byKey(const ValueKey('finding-clear')));
    await tester.pumpAndSettle();
    expect(c.hasFilter, isFalse);
    expect(c.fullCount, c.bundle!.populationCount);
    expect(find.byType(InputChip), findsNothing);

    apply(MarketJoin.all);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('finding-question:margin')),
        matching: find.byIcon(Icons.close),
      ),
    );
    await tester.pumpAndSettle();
    expect(c.market.applied!.clauses.single.id, 'total');
    expect(c.fullCount, c.bundle!.countFor(ExplorerQuestion.over));
    expect(find.byType(InputChip), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

