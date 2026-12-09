import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/homepage/home_analysis.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/markets/market_population.dart';
import 'package:quantlay/features/markets/market_result.dart';
import 'package:quantlay/features/players/player_controller.dart';
import 'package:quantlay/features/players/player_evidence.dart';
import 'package:quantlay/features/workspace/analyst_controller.dart';
import 'package:quantlay/features/workspace/game_brief.dart';
import 'package:quantlay/features/workspace/workspace_data.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExplorerBundle bundle;
  late MarketPopulation population;
  late WorkspaceFacts facts;
  final assets = ExplorerTestAssets();
  setUpAll(() async {
    // The quick questions ask at the game's own lines: the saved 42.5 total
    // and DraftKings' KC −2.5.
    rememberPulledLines();
    bundle = await leadBundle();
    population = await MarketPopulationRepository(assets: assets).load(bundle);
    facts = (await WorkspaceFacts.load(
      HomepageRepository(assets: assets),
      bundle,
    ))!;
  });
  MarketQuery question(ExplorerQuestion q) => MarketQuery(
    snapshotKey: bundle.snapshotKey,
    revision: 1,
    clauses: [
      MarketClause(
        id: 'question',
        definition: MarketDefinition.forQuestion(bundle, q)!,
      ),
    ],
  );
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
  Future<void> ready(PlayerAnalysisController c) async {
    for (var i = 0; i < 100 && c.loading; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(c.loading, false);
    expect(c.error, isNull);
  }

  test('draft edits stay local; applying publishes label, rows and denominator together', () async {
    final c = ExplorerController(repository: testExplorerRepository());
    addTearDown(c.dispose);
    await c.load(leadGameId);
    await c.market.load();
    var pageChanges = 0;
    c.addListener(() => pageChanges++);
    final initial = c.market.result;
    c.market.replaceQuery(question(ExplorerQuestion.over));
    expect(pageChanges, 0);
    expect(c.market.result, same(initial));
    expect(c.hasFilter, false);
    final observations = <(String?, String?, int, int)>[];
    c.addListener(
      () => observations.add((
        c.researchQuery?.contentKey,
        c.market.result?.query.contentKey,
        c.fullCount,
        c.market.result!.denominator,
      )),
    );
    expect(await c.market.applyAsync(), true);
    expect(observations, hasLength(1));
    expect(observations.single.$1, observations.single.$2);
    expect(observations.single.$3, 3370);
    expect(observations.single.$4, 8192);
  });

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

  test('conversation pins applied research conditions and counts before later navigation', () async {
    final c = ExplorerController(repository: testExplorerRepository());
    await c.load(leadGameId);
    await c.market.load();
    c.market.replaceQuery(question(ExplorerQuestion.over));
    await c.market.applyAsync();
    final a = WorkspaceAnalyst(c);
    addTearDown(a.dispose);
    addTearDown(c.dispose);
    await a.submit('Explain this matchup');
    final answer = a.answer!;
    expect(answer.researchCount, 3370);
    expect(answer.researchDenominator, 8192);
    expect(answer.conclusion, contains('3,370 of 8,192'));
    c.choose(ExplorerQuestion.homeBySeven);
    await a.regenerate(answer);
    expect(a.answer!.researchCount, 3370);
    expect(
      a.answer!.researchQuery!.contentKey,
      answer.researchQuery!.contentKey,
    );
  });
}
