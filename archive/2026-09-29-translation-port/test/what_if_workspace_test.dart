import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/what_if/conditioned_view.dart';
import 'package:quantlay/features/what_if/what_if_controller.dart';
import 'package:quantlay/features/what_if/what_if_page.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';
import 'what_if_test.dart' show MemoryViews;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('workspace opens an identified read-only baseline without creating a result', () async {
    final c = WhatIfController(
      repository: testExplorerRepository(),
      store: MemoryViews(),
    );
    addTearDown(c.dispose);
    await c.init();
    expect(c.baseline?.populationCount, 8192);
    expect(c.baseline?.paths.length, 512);
    expect(c.view.team, isNull);
    expect(c.view.active, isNull);
    expect(c.turns, isEmpty);
    expect(c.results, isEmpty);
    expect(c.inputChangeCount, 0);
  });

  test('preset waits for a named matchup and stays a proposal', () async {
    final c = WhatIfController(
      repository: testExplorerRepository(),
      store: MemoryViews(),
    );
    addTearDown(c.dispose);
    await c.init();
    c.usePreset(WhatIfPreset.heavyWind);
    expect(c.pendingPreset, WhatIfPreset.heavyWind);
    expect(c.view.team, isNull);
    c.chooseTeam('KC');
    c.chooseMatchup(c.teamMatchups.single);
    await c.loadBaseline();
    final identity = c.baseline!.snapshotKey;
    expect(c.inputProposals(WhatIfInputSlot.conditions), [
      WhatIfPreset.heavyWind.note,
    ]);
    expect(c.pendingPreset, isNull);
    expect(c.inputChangeCount, 1);
    c.setInputProposal(WhatIfInputSlot.conditions, 'Wind 30 mph, gusts 40 mph');
    expect(c.inputProposals(WhatIfInputSlot.conditions), [
      'Wind 30 mph, gusts 40 mph',
    ]);
    expect(c.inputChangeCount, 1);
    expect(c.baseline!.snapshotKey, identity);
    expect(c.results, isEmpty);
    final proposal = jsonDecode(c.handoff()) as Map;
    expect(proposal['execution'], isNull);
    expect(proposal['status'], 'draft_not_submitted');
    expect(proposal['requestedPopulationCount'], 8192);
    c.setInputProposal(WhatIfInputSlot.conditions, '');
    expect(c.inputChangeCount, 0);
    expect(c.requiresRun, isFalse);
  });

  test('baseline follows the selected matchup and is absent for hypothetical contexts', () async {
    final c = WhatIfController(
      repository: testExplorerRepository(),
      store: MemoryViews(),
    );
    addTearDown(c.dispose);
    await c.init();
    c.chooseTeam('BUF');
    c.chooseMatchup(c.teamMatchups.first);
    await c.loadBaseline();
    expect(c.baseline!.member.gameId, c.view.active!.snapshot!.gameId);
    expect(c.baseline!.snapshotKey, isNot(contains('DEN_KC')));
    c.hypothetical('KC', 2, 2026);
    await c.loadBaseline();
    expect(c.baseline, isNull);
    expect(c.baselineLoading, isFalse);
    expect(c.view.active!.hypothetical, isTrue);
    expect(c.results, isEmpty);
  });

  test(
    'named input proposals survive save and restore with dirty-state tracking',
    () async {
      final store = MemoryViews();
      final c = WhatIfController(
        repository: testExplorerRepository(),
        store: store,
      );
      addTearDown(c.dispose);
      await c.init();
      c.chooseTeam('KC');
      c.chooseMatchup(c.teamMatchups.single);
      c.usePreset(WhatIfPreset.backupQuarterback);
      expect(c.draftSaved, isFalse);
      expect(c.save('Lineup study', followTeam: false), isTrue);
      expect(c.draftSaved, isTrue);
      c.setInputProposal(WhatIfInputSlot.roster, 'Another proposed lineup');
      expect(c.draftSaved, isFalse);
      c.reopen(store.entries.single);
      await c.loadBaseline();
      expect(c.draftSaved, isTrue);
      expect(c.inputProposals(WhatIfInputSlot.roster), [
        WhatIfPreset.backupQuarterback.note,
      ]);
      expect(c.results, isEmpty);
    },
  );

  for (final theme in [QuantlayTheme.light, QuantlayTheme.dark]) {
    testWidgets(
      'state rail edits stay connected across resize in ${theme.brightness.name}',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1440, 1000);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final c = WhatIfController(
          repository: testExplorerRepository(),
          store: MemoryViews(),
        );
        await c.init();
        c.chooseTeam('KC');
        c.chooseMatchup(c.teamMatchups.single);
        await c.loadBaseline();
        final baseline = c.baseline;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: WhatIfPage(controller: c),
          ),
        );
        await tester.pumpAndSettle();
        final model = find.byKey(const ValueKey('what-if-model-rail'));
        final field = find.byKey(const ValueKey('what-if-baseline-field'));
        final run = find.byKey(const ValueKey('what-if-run-rail'));
        expect(
          tester.getTopLeft(model).dx,
          lessThan(tester.getTopLeft(field).dx),
        );
        expect(
          tester.getTopLeft(field).dx,
          lessThan(tester.getTopLeft(run).dx),
        );
        await tester.tap(
          find.byKey(const ValueKey('what-if-slot-availability')),
        );
        await tester.pumpAndSettle();
        final input = find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              w.decoration?.labelText == 'Proposed input change',
        );
        await tester.enterText(input, 'Starting receiver unavailable');
        await tester.tap(find.text('Keep proposal'));
        await tester.pumpAndSettle();
        expect(c.inputProposals(WhatIfInputSlot.availability), [
          'Starting receiver unavailable',
        ]);
        expect(c.baseline, same(baseline));
        expect(c.results, isEmpty);
        // Runs are scheduled, not requested: there is no queue control.
        expect(find.text('Queue a run'), findsNothing);
        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(field).dy,
          lessThan(tester.getTopLeft(model).dy),
        );
        expect(
          tester.getTopLeft(model).dy,
          lessThan(tester.getTopLeft(run).dy),
        );
        expect(c.inputChangeCount, 1);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        c.dispose();
      },
    );
  }
}
