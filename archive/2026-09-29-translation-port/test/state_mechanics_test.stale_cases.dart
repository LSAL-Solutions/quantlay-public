// state_mechanics_test.dart: lines 22-24 (fixtures in main() that only player() below read)
  late MarketPopulation population;
  late WorkspaceFacts facts;
  final assets = ExplorerTestAssets();
// state_mechanics_test.dart: lines 30-34 (their loads, in main()'s setUpAll, which stayed with its other lines)
    population = await MarketPopulationRepository(assets: assets).load(bundle);
    facts = (await WorkspaceFacts.load(
      HomepageRepository(assets: assets),
      bundle,
    ))!;
// state_mechanics_test.dart: lines 46-56 (helper in main(); only the cases below used it)
  PlayerAnalysisController player({
    MarketQuery? query,
    String id = '00-0034348',
    Future<MarketPopulation>? pending,
  }) => PlayerAnalysisController(
    facts: facts,
    player: WorkspacePlayer.fromSimulation(id, population.identities[id]),
    assets: assets,
    populationFuture: pending ?? Future.value(population),
    researchQuery: query,
  );
// state_mechanics_test.dart: lines 57-63 (helper in main(); only the cases below used it)
  Future<void> ready(PlayerAnalysisController c) async {
    for (var i = 0; i < 100 && c.loading; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(c.loading, false);
    expect(c.error, isNull);
  }
// state_mechanics_test.dart: lines 93-123
  test('player inherits exact page cohort, keeps tabs on reopen, and explicitly clears it', () async {
    final q = question(ExplorerQuestion.over),
        c = player(query: question(ExplorerQuestion.over));
    addTearDown(c.dispose);
    await ready(c);
    final r = c.result!;
    expect(r.denominator, 3370);
    expect(
      r.cohortIds,
      population.paths.where((p) => p.total.last > 42.5).map((p) => p.ordinal),
    );
    expect(
      MarketResult.evaluate(population, r.pathQuery!).matching,
      r.matchingIds,
    );
    c.changeTab('Readout');
    c.anchors['Readout'] = 235;
    await c.openFromResearch(q);
    expect(c.tab, 'Readout');
    expect(c.anchors['Readout'], 235);
    expect(c.evidence.tab, 'Readout');
    await c.clearResearch();
    expect(c.result!.denominator, 8192);
    await c.openFromResearch(
      q,
    ); // Reader's explicit opt-out survives reopening.
    expect(c.researchQuery, isNull);
    expect(c.result!.denominator, 8192);
    await c.openFromResearch(question(ExplorerQuestion.homeBySeven));
    expect(c.result!.denominator, 3363);
  });
// state_mechanics_test.dart: lines 125-144
  test(
    'editing a draft does not cancel an in-flight inherited cohort',
    () async {
      final c = player();
      addTearDown(c.dispose);
      await ready(c);
      final update = c.openFromResearch(question(ExplorerQuestion.over));
      c.edit();
      c.draftLine(45.5, MarketComparator.over);
      expect(c.canApply, false);
      await update;
      expect(c.updatingContext, false);
      expect(c.result!.denominator, 3370);
      expect(c.editing, true);
      expect(c.draftEvent!.definition.line, 45.5);
      await c.apply();
      expect(c.result!.event.definition.line, 45.5);
      expect(c.result!.denominator, 3370);
    },
  );
// state_mechanics_test.dart: lines 146-179 (asserts the live PlayerResult; its event comes from the archived PlayerAnalysisController)
  test(
    'OR and parent conditions are not flattened into AND in player analysis',
    () async {
      final c = player();
      addTearDown(c.dispose);
      await ready(c);
      final q = MarketQuery(
        snapshotKey: bundle.snapshotKey,
        revision: 1,
        join: MarketJoin.any,
        clauses: [
          question(ExplorerQuestion.homeBySeven).clauses.single,
          MarketClause(
            id: 'away',
            definition: MarketDefinition.forQuestion(
              bundle,
              ExplorerQuestion.awayWin,
            )!,
          ),
        ],
      );
      final r = PlayerResult(population, c.event!, const [], researchQuery: q);
      expect(
        r.cohortIds,
        population.paths
            .where((p) => p.margin.last >= 3 || p.margin.last < 0)
            .map((p) => p.ordinal),
      );
      expect(
        MarketResult.evaluate(population, r.pathQuery!).matching,
        r.matchingIds,
      );
    },
  );
// state_mechanics_test.dart: lines 181-203
  test('latest player context wins; late data for a previously open player stays local', () async {
    final first = player();
    await ready(first);
    final a = first.openFromResearch(question(ExplorerQuestion.over));
    final b = first.openFromResearch(question(ExplorerQuestion.homeBySeven));
    await Future.wait([a, b]);
    expect(first.result!.denominator, 3363);
    final pending = Completer<MarketPopulation>(),
        second = player(id: '00-0030506');
    final old = player(pending: pending.future),
        brief = GameBriefController()..bind(bundle.snapshotKey);
    brief.showPlayer(old);
    brief.showPlayer(second);
    var notifications = 0;
    brief.addListener(() => notifications++);
    pending.complete(population);
    await ready(old);
    await ready(second);
    expect(brief.player, same(second));
    expect(notifications, 0);
    brief.dispose();
    first.dispose();
  });
// state_mechanics_test.dart: lines 205-224
  test('only recent player controllers are retained and hidden player changes do not rebuild the page', () async {
    final brief = GameBriefController()..bind(bundle.snapshotKey);
    addTearDown(brief.dispose);
    final states = <PlayerAnalysisController>[];
    for (final id in population.identities.keys.take(10)) {
      final c = player(id: id);
      states.add(c);
      brief.showPlayer(c);
    }
    expect(brief.players.length, GameBriefController.retainedPlayers);
    expect(states.first.disposed, true);
    var changes = 0;
    brief.addListener(() => changes++);
    states[8].inspect(1);
    expect(changes, 0);
    states.last.inspect(1);
    expect(changes, 1); // Escape gets a new local layer.
    states.last.inspect(2);
    expect(changes, 1); // Hover only updates the chart.
  });
