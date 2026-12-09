import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/game_finding.dart';
import 'package:quantlay/features/workspace/mechanical_space.dart';
import 'package:quantlay/features/homepage/calibrated_gap.dart';
import 'package:quantlay/features/markets/game_market_rows.dart';
import 'package:quantlay/features/markets/game_market_rail.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/markets/market_filter_controls.dart';
import 'package:quantlay/features/workspace/analyst_controller.dart';
import 'package:quantlay/features/workspace/attack_matchup_panel.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';
import 'support/mock_gap_slate.dart';

Future<ExplorerController> loaded() async {
  final c = ExplorerController(repository: testExplorerRepository());
  await c.load(leadGameId);
  c.acceptGapSlate(await mockStateGapSlate(c.repository));
  await c.market.load();
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'weekly winner becomes the exact default; later choices survive defaults',
    () async {
      final c = await loaded();
      addTearDown(c.dispose);
      final winner = c.gapSlate!.winner!;
      await c.load(winner.bundle.member.gameId);
      expect(c.selectedDefinition!.identity, winner.definition.identity);
      expect(c.fullCount, winner.count);
      c.choose(ExplorerQuestion.over, userInitiated: true);
      await c.selectDefaultGap();
      expect(c.question, ExplorerQuestion.over);
    },
  );

  test('late selection cannot overwrite a newer question', () async {
    final c = ExplorerController(repository: testExplorerRepository());
    addTearDown(c.dispose);
    await c.load(leadGameId);
    final pending = c.ensureGapSlate();
    c.choose(ExplorerQuestion.awayWin, userInitiated: true);
    await pending;
    expect(c.question, ExplorerQuestion.awayWin);
    expect(c.market.hasApplied, isFalse);
  });

  test(
    'rail retains tails, orders all gaps and keeps unpriced questions',
    () async {
      final c = await loaded();
      addTearDown(c.dispose);
      final rows = gameMarketRows(c);
      final priced = rows.where((r) => r.difference != null).toList();
      expect(rows.length, greaterThan(20));
      expect(rows.any((r) => r.difference == null), isTrue);
      for (var i = 1; i < priced.length; i++) {
        expect(
          priced[i - 1].difference!.abs(),
          greaterThanOrEqualTo(priced[i].difference!.abs()),
        );
      }
      for (final tail in c.gameGaps.where((g) => !g.inBand)) {
        expect(
          rows.any((r) => r.definition.identity == tail.definition.identity),
          isTrue,
        );
      }
      final player = rows.firstWhere(
        (r) => r.definition.family == MarketFamily.player,
      );
      expect(await c.selectMarket(player.definition), isTrue);
      expect(c.fullCount, player.count);
      expect(c.market.result!.matching.length, player.count);
      expect(c.historyFor(player.definition)!.stateKey, c.bundle!.snapshotKey);
    },
  );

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

  testWidgets(
    'mechanical renderings persist across games without changing the forecast question',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = await loaded();
      addTearDown(c.dispose);
      c.choose(ExplorerQuestion.homeBySeven);
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          home: Scaffold(
            body: SingleChildScrollView(
              child: ListenableBuilder(
                listenable: c,
                builder: (_, _) => c.bundle == null
                    ? const SizedBox()
                    : MechanicalSpace(
                        gameId: c.bundle!.member.gameId,
                        home: true,
                        repository: c.repository,
                        controller: c,
                      ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final name in ['field', 'bars', 'numbers', 'shape']) {
        await tester.tap(find.byKey(ValueKey('mechanical-view:$name')));
        await tester.pumpAndSettle();
        expect(c.question, ExplorerQuestion.homeBySeven);
        expect(c.fullCount, 2500);
        expect(c.repository.mechanicalView.value, name);
        expect(tester.takeException(), isNull);
      }
      await tester.tap(find.byKey(const ValueKey('mechanical-view:numbers')));
      await tester.pumpAndSettle();
      await c.load('2026_01_BUF_HOU');
      await c.market.load();
      await tester.pumpAndSettle();
      expect(c.repository.mechanicalView.value, 'numbers');
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const ValueKey('mechanical-view:numbers')),
            )
            .selected,
        isTrue,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
}
