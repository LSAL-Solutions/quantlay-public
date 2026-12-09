import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/workspace/analyst_controller.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExplorerBundle bundle;
  setUpAll(() async {
    // The quick questions ask at the game's own lines: the saved 42.5 total
    // and DraftKings' KC −2.5.
    rememberPulledLines();
    bundle = await leadBundle();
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
