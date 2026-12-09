import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/homepage/home_analysis.dart';
import 'package:quantlay/features/workspace/workspace_data.dart';
import 'package:quantlay/features/workspace/game_brief.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/markets/market_population.dart';
import 'package:quantlay/features/markets/market_controller.dart';
import 'package:quantlay/features/players/player_evidence.dart';
import 'package:quantlay/features/players/player_history_repository.dart';
import 'package:quantlay/features/players/player_market_dossier.dart';
import 'package:quantlay/features/players/player_controller.dart';
import 'package:quantlay/features/players/player_brief.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late WorkspaceFacts facts;
  late MarketPopulation population;
  late ExplorerTestAssets assets;
  // One game's recorded history at a time (assets/homepage/player_history/).
  late PlayerHistoryRepository history;
  setUpAll(() async {
    // The margin question asks at DraftKings' KC −2.5.
    rememberPulledLines();
    final repo = testExplorerRepository();
    assets = repo.assets as ExplorerTestAssets;
    history = PlayerHistoryRepository(PlayerHistoryService(assets));
    final b = await repo.load(leadGameId);
    facts = (await WorkspaceFacts.load(HomepageRepository(assets: assets), b))!;
    population = await MarketPopulationRepository(assets: assets).load(b);
  });
  tearDownAll(() => history.dispose());
  WorkspacePlayer getPlayer(String id) => [
    ...facts.home.players,
    ...facts.away.players,
  ].singleWhere((p) => p.id == id);
  Future<PlayerAnalysisController> controller([
    String id = '00-0034348',
  ]) async {
    final c = PlayerAnalysisController(
      facts: facts,
      player: getPlayer(id),
      assets: assets,
      populationFuture: Future.value(population),
    );
    for (
      var i = 0;
      i < 100 && (c.loading || c.history == null || c.marketsLoading);
      i++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    return c;
  }

  test(
    'returning from a player path handoff keeps the original denominator',
    () async {
      final c = await controller();
      addTearDown(c.dispose);
      final parent = MarketQuery(
        snapshotKey: facts.bundle.snapshotKey,
        revision: 1,
        clauses: [
          MarketClause(
            id: 'game',
            definition: MarketDefinition.forQuestion(
              facts.bundle as ExplorerBundle,
              ExplorerQuestion.homeBySeven,
            )!,
          ),
        ],
      );
      await c.openFromResearch(parent);
      final before = c.result!;
      final paths = before.pathQuery!;
      c.rememberPathHandoff(paths);
      await c.openFromResearch(paths);
      expect(c.researchQuery?.contentKey, parent.contentKey);
      expect(c.analysisError, isNull);
      expect(c.result!.denominator, before.denominator);
      await c.openFromResearch(null);
      expect(
        c.researchQuery,
        isNull,
        reason: 'A new page selection still wins',
      );
    },
  );

  test('published player-conditioned views retain populations, source predicates and traded lineage', () async {
    final h = (await PlayerHistory.load(
      history,
      facts,
      getPlayer('00-0034348'),
    ))!;
    expect(h.source['generation'], 'conditioned_exhibits_g4');
    expect(
      h.view('TRAILING', 'ZONE')!.predicate,
      'score_differential<0 (posteam view)',
    );
    expect(
      h.view('TRAILING', 'ZONE')!.receipt,
      contains('/away/lattice/TRAILING/routeCoverage/receivers/'),
    );
    expect(h.view('TRAILING_H2', 'ZONE'), isNull);
    expect(h.cell('ALL', 'MAN')!['tgt'], 48);
    expect(h.cell('ALL', 'MAN')!['completions'], 25);
    expect(h.cell('TRAILING', 'ZONE')!['tgt'], 46);
    expect(h.cell('TRAILING', 'ZONE')!['completions'], 31);
    expect(h.cell('TRAILING', 'ZONE')!['yQ'], [6.0, 6.5, 12.0, 21.5, 31.0]);
    final walker = (await PlayerHistory.load(
      history,
      facts,
      getPlayer('00-0038134'),
    ))!;
    expect(walker.lineage['prior']['teams'], ['SEA']);
    expect(walker.lineage['current']['team'], 'KC');
    expect(walker.lineage['boundary']['deltaF'], 0);
  });
  test('market dossier retains the published Quantlay probabilities, independent of page conditions', () async {
    final c = await controller();
    addTearDown(c.dispose);
    expect(c.chapters, ['Readout']);
    expect(c.dossierLines.map((line) => line.species), [
      'RECEPTIONS',
      'RECEIVING_YARDS',
      'ANYTIME_TD',
    ]);
    expect(c.dossierLines.map((line) => line.quantlay), [.3901, .4871, .3575]);
    expect(c.dossierLines[1].line, 43.5);
    expect(c.dossierLines[1].market, .5026);
    expect(
      c.dossierLines.every(
        (line) => line.receipt.contains(
          'public/runtime/parity/2026_01_DEN_KC.json#/contracts/',
        ),
      ),
      isTrue,
    );
    final lines = c.dossierLines;
    c.draftCohort(ExplorerQuestion.homeWin);
    await c.apply();
    expect(c.dossierLines, same(lines));
    expect(c.result!.denominator, lessThan(8192));
    expect(c.dossierLines[1].quantlay, isNot(c.result!.chance));
    expect(
      () => PlayerDossierLine({'quantlayProbability': 1.5}),
      throwsFormatException,
    );
    final corrupted = ExplorerTestAssets();
    corrupted.json('assets/homepage/player_markets.json', {
      'object': 'altered',
    });
    await expectLater(
      PlayerDossierLine.load(corrupted, facts, c.player),
      throwsFormatException,
    );
  });

  test('coverage inspection keeps the saved population and route provenance intact', () async {
    final c = await controller();
    addTearDown(c.dispose);
    final result = c.result;
    c.showCoverage('MAN');
    expect(c.result, same(result));
    expect(c.history!.scope('ALL')!['families'][0]['p'], .24);
    final route = c.history!.raw['routeResults']['HITCH_CURL'];
    expect(route['driveScoreRate'], .51);
    expect(route['n'], 104);
    expect(route['sourceRef'], '/away/meta/families/HITCH_CURL/result');
    c.showCoverage('SHELL');
    expect(c.result, same(result));
  });

  test('conditional answer excludes its own event from denominator, preserves full bins and exact paths', () async {
    final c = await controller();
    addTearDown(c.dispose);
    final reference = c.result!;
    c.draftCohort(ExplorerQuestion.homeWin);
    c.apply();
    final r = c.result!;
    final a = [
      for (var i = 0; i < population.paths.length; i++)
        if (population.paths[i].margin.last > 0) i,
    ];
    final match = a
        .where(
          (i) =>
              c.event!.definition.evaluate(
                population.value(c.event!.definition, i),
              ) ==
              MarketOutcome.win,
        )
        .toList();
    expect(r.denominator, a.length);
    expect(r.matchingIds, match);
    expect(r.chance, match.length / a.length);
    expect(r.denominator, greaterThan(r.matchingIds.length));
    expect(r.bins.map((b) => b.lower), reference.bins.map((b) => b.lower));
    expect(r.bins.fold<int>(0, (s, b) => s + b.all), 8192);
    expect(r.bins.fold<int>(0, (s, b) => s + b.matching), a.length);
    expect(r.referenceIds.length, 8192);
    expect(r.referenceIds.length, greaterThan((facts.bundle as ExplorerBundle).paths.length));
  });
  test('historical draft changes only history; invalid thresholds cannot commit; cancel restores', () async {
    final c = await controller();
    addTearDown(c.dispose);
    final before = c.result!;
    c.edit();
    c.setDraftScope('TRAILING');
    c.setDraftCoverage('MAN');
    expect(c.scope, 'ALL');
    expect(c.result, same(before));
    c.apply();
    expect(c.scope, 'TRAILING');
    expect(c.result!.matchingIds, before.matchingIds);
    c.edit();
    c.setDraftScope('TRAILING_H2');
    expect(c.canApply, false);
    c.cancel();
    c.edit();
    c.thresholdInput('NaN');
    expect(c.canApply, false);
    c.apply();
    expect(c.editing, true);
    c.cancel();
    expect(c.canApply, true);
    expect(c.result!.matchingIds, before.matchingIds);
  });
  test('one shared brief preserves chapters, drafts and inspection; game change disposes identities', () async {
    final c = await controller();
    final brief = GameBriefController()..bind(facts.bundle.snapshotKey);
    addTearDown(brief.dispose);
    brief.showPlayer(c);
    c.changeTab('Readout');
    c.setDraftScope('H2');
    c.toggleExpand();
    c.anchors['Readout'] = 180;
    brief.showMarket();
    expect(brief.canGoBack, true);
    brief.back();
    expect(brief.mode, GameBriefMode.player);
    brief.close();
    brief.showPlayer(c);
    expect(c.tab, 'Readout');
    expect(c.draftScope, 'H2');
    expect(c.expanded, true);
    expect(c.anchors['Readout'], 180);
    c.inspect(2);
    expect(brief.playerEscape(), true);
    expect(c.selectedBin, null);
    brief.bind('another-game');
    expect(brief.player, null);
    expect(c.disposed, true);
  });
  test('late population does not replace a selected exact offer or revive a disposed player', () async {
    final deferred = Completer<MarketPopulation>();
    final c = PlayerAnalysisController(
      facts: facts,
      player: getPlayer('00-0034348'),
      assets: assets,
      populationFuture: deferred.future,
    );
    final d = c.definition(
      'RECEPTIONS',
      4,
      comparator: MarketComparator.atLeast,
    );
    c.openOffer(MarketClause(id: 'entry-offer', definition: d));
    deferred.complete(population);
    for (var i = 0; i < 100 && c.loading; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(c.event!.definition.identity, d.identity);
    expect(c.result!.event.definition.identity, d.identity);
    c.dispose();
    final pending = Completer<MarketPopulation>();
    final second = PlayerAnalysisController(
      facts: facts,
      player: getPlayer('00-0034348'),
      assets: assets,
      populationFuture: pending.future,
    );
    second.dispose();
    pending.complete(population);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(second.result, null);
  });
  test('sparse conditioned view keeps withheld counts and never borrows full-sample rates', () async {
    final b = await testExplorerRepository().load('2026_01_SF_LA');
    final f = (await WorkspaceFacts.load(
      HomepageRepository(assets: assets),
      b,
    ))!;
    final p = [
      ...f.home.players,
      ...f.away.players,
    ].singleWhere((p) => p.id == '00-0037557');
    final h = (await PlayerHistory.load(history, f, p))!;
    expect(h.view('ALL', 'ZONE')!.row['targets'], 1);
    expect(h.view('ALL', 'ZONE')!.cell, isNull);
    expect(h.view('ALL', 'ZONE')!.resultId, contains('/withheld/ZONE'));
    expect(h.view('ALL', 'ZONE')!.withheld, {'tgt': 1, 'floor': 6});
    expect(h.view('ALL', 'MAN')!.withheld, {'tgt': 0, 'floor': 6});
  });
  test('a market-only quarterback uses saved passing outcomes without invented receiving history', () async {
    final p = WorkspacePlayer.fromSimulation(
      '00-0033873',
      population.identities['00-0033873'],
    );
    final c = PlayerAnalysisController(
      facts: facts,
      player: p,
      assets: assets,
      populationFuture: Future.value(population),
    );
    addTearDown(c.dispose);
    for (var i = 0; i < 100 && (c.loading || c.historyError == null); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(c.result!.event.definition.species, 'PASS_YARDS');
    expect(c.result!.denominator, 8192);
    expect(p.hasObservedWorkload, false);
    expect(facts.player(p).excerpt, isNot(contains('0 charted targets')));
    expect(c.history, isNull);
    expect(c.chapters, ['Readout']);
    expect(c.historyError, isNotNull);
    final wrong = WorkspacePlayer.fromSimulation(p.id, {
      'name': p.name,
      'team': 'DEN',
    });
    final invalid = PlayerAnalysisController(
      facts: facts,
      player: wrong,
      assets: assets,
      populationFuture: Future.value(population),
    );
    addTearDown(invalid.dispose);
    for (var i = 0; i < 100 && invalid.loading; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(invalid.result, isNull);
    expect(invalid.error, isNotNull);
  });
  test('missing player values are excluded; suspended quote identity and strict boundaries survive', () async {
    final c = await controller();
    addTearDown(c.dispose);
    final measure = population.measures[c.event!.definition.measureKey]!;
    final values = List<int?>.of(measure.values)
      ..[0] = null
      ..[5] = null;
    final p = MarketPopulation(
      bundle: population.bundle,
      paths: population.paths,
      measures: {
        ...population.measures,
        measure.key: MarketMeasure(
          key: measure.key,
          species: measure.species,
          entity: measure.entity,
          label: measure.label,
          values: values,
        ),
      },
      identities: population.identities,
      sourceSha256: population.sourceSha256,
    );
    final d = c.definition(measure.species, 28);
    final offer = MarketOffer(
      id: 'suspended-test',
      source: 'Test fixture',
      definition: d,
    );
    final quote = MarketQuote(
      id: 'suspended-quote',
      offerId: offer.id,
      source: offer.source,
      american: -110,
      quotedAt: DateTime.utc(2026, 9, 18),
      status: MarketQuoteStatus.suspended,
    );
    final event = MarketClause(
      id: 'test',
      definition: d,
      offer: offer,
      quote: quote,
    );
    final r = PlayerResult(p, event, const []);
    expect(r.unknown, 2);
    expect(r.denominator, 8190);
    expect(r.event.quote!.status, MarketQuoteStatus.suspended);
    final inclusive = PlayerResult(
      p,
      MarketClause(
        id: 'inclusive',
        definition: c.definition(
          measure.species,
          28,
          comparator: MarketComparator.atLeast,
        ),
      ),
      const [],
    );
    expect(
      inclusive.matchingIds.length - r.matchingIds.length,
      values.where((v) => v == 28).length,
    );
    expect(() => PlayerResult(p, event, [event]), throwsFormatException);
  });
  for (final size in [
    const Size(680, 1100),
    const Size(320, 900),
    const Size(1200, 1100),
  ]) {
    testWidgets(
      'player brief fits ${size.width} with enlarged text and one continuous readout',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final c = await tester.runAsync(controller);
        if (size.width >= 1200) c!.expanded = true;
        final brief = GameBriefController()
          ..bind(facts.bundle.snapshotKey)
          ..showPlayer(c!);
        final market = MarketFilterController()..bind(facts.bundle as ExplorerBundle);
        market.population = population;
        await tester.pumpWidget(
          MaterialApp(
            theme: QuantlayTheme.light,
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: TextScaler.linear(size.width == 320 ? 1.7 : 1),
                disableAnimations: true,
              ),
              child: Scaffold(
                body: ListenableBuilder(
                  listenable: brief,
                  builder: (context, _) => GameBriefSheet(
                    controller: brief,
                    title: c.player.name,
                    onClose: brief.close,
                    onEdit: () {},
                    onMarket: brief.showMarket,
                    child: PlayerBrief(
                      controller: c,
                      market: market,
                      onAsk: () {},
                      onPaths: () {},
                      onWhatIf: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('AGAINST THE SAVED LINES'), findsOneWidget);
        expect(
          find.text('THE ROUTES HE RUNS, AND WHERE THEY LEAD'),
          findsOneWidget,
        );
        expect(find.text('Matchup'), findsNothing);
        for (final coverage in ['ALL', 'MAN', 'ZONE', 'SHELL']) {
          c.showCoverage(coverage);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        c.edit();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        brief.dispose();
        market.dispose();
      },
    );
  }
}
