import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/workspace/mechanical_space.dart';
import 'package:quantlay/features/markets/game_market_rows.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';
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
  // The quick questions ask at the game's own lines (support/game_lines_fixture.dart).
  setUpAll(rememberPulledLines);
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
        expect(c.fullCount, 3363);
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
