import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/what_if/conditioned_view.dart';
import 'package:quantlay/features/what_if/what_if_controller.dart';
import 'package:quantlay/features/what_if/what_if_page.dart';
import 'package:quantlay/features/what_if/view_store.dart';
import 'package:quantlay/features/what_if/user_dataset.dart';
import 'package:quantlay/features/what_if/byod_panel.dart';
import 'package:quantlay/features/explorer/trajectory_view.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';

class MemoryViews implements ConditionedViewStore {
  List<SavedConditionedView> entries = [];
  bool available = true;
  @override
  List<SavedConditionedView> read() => entries;
  @override
  bool write(List<SavedConditionedView> views) {
    if (!available) return false;
    entries = views
        .map(
          (e) => SavedConditionedView.fromJson(
            jsonDecode(jsonEncode(e.toJson())) as Map<String, dynamic>,
          ),
        )
        .toList();
    return true;
  }
}

Future<WhatIfController> ready({MemoryViews? store}) async {
  final c = WhatIfController(
    repository: testExplorerRepository(),
    store: store ?? MemoryViews(),
  );
  await c.init();
  c.chooseTeam('KC');
  c.chooseMatchup(c.teamMatchups.single);
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'saved result uses all 8192 rows; edits never relabel older paths',
    () async {
      final c = await ready();
      addTearDown(c.dispose);
      c.condition(
        const ViewCondition(
          id: 'margin',
          measure: ViewMeasure.margin,
          comparator: MarketComparator.atLeast,
          line: 7,
        ),
      );
      await c.openSaved();
      expect(c.error, isNull);
      expect(c.results, hasLength(1));
      final first = c.results.single, engine = c.resultControllers[first.id]!;
      expect(engine.fullCount, 2500);
      expect(engine.market.result!.denominator, 8192);
      expect(engine.matching.length, lessThan(8192));
      engine.nextPath();
      engine.pin();
      final pinned = engine.pinnedOrdinal;
      c.removeCondition('margin');
      c.condition(
        const ViewCondition(
          id: 'total',
          measure: ViewMeasure.total,
          line: 47.5,
        ),
      );
      expect(c.results.single.queryIdentity, first.queryIdentity);
      expect(engine.fullCount, 2500);
      c.present(first.id, ViewChart.histogram);
      expect(engine.pinnedOrdinal, pinned);
      expect(c.results, hasLength(1));
      await c.openSaved();
      expect(c.results, hasLength(2));
      expect(c.resultControllers[c.results.last.id], isNot(same(engine)));
    },
  );
  test(
    'hypothetical and input changes cannot masquerade as new results',
    () async {
      final c = await ready();
      addTearDown(c.dispose);
      c.assumption('Different lineup');
      await c.openSaved();
      expect(c.results, isEmpty);
      await c.openSaved(baselineOnly: true);
      expect(c.results.single.matchup.assumptions, isEmpty);
      expect(c.view.active!.assumptions, contains('Different lineup'));
      c.hypothetical('BUF', 2, 2026);
      expect(c.view.active!.hypothetical, isTrue);
      await c.openSaved();
      expect(c.results, hasLength(1));
      final proposal = jsonDecode(c.handoff());
      expect(proposal['execution'], isNull);
      expect(proposal['status'], 'draft_not_submitted');
    },
  );
  test(
    'team-relative condition swaps home and away without switching the team',
    () async {
      final c = await ready();
      addTearDown(c.dispose);
      final m = c.view.active!;
      const predicate = ViewCondition(
        id: 'team',
        measure: ViewMeasure.teamPoints,
        line: 20.5,
      );
      expect(predicate.definition(m, 'KC').entity, 'H');
      final snap = m.snapshot!, j = snap.toJson();
      j['homeCode'] = 'DEN';
      j['awayCode'] = 'KC';
      final away = ViewMatchup(
        id: 'away',
        opponent: 'DEN',
        week: 1,
        season: 2026,
        snapshot: ViewSnapshot.fromJson(j),
      );
      expect(predicate.definition(away, 'KC').entity, 'A');
    },
  );
  test('named view round trip retains selected path, pin, context and follow preference', () async {
    final store = MemoryViews();
    final c = await ready(store: store);
    addTearDown(c.dispose);
    await c.openSaved();
    final r = c.results.single, engine = c.resultControllers[r.id]!;
    engine.nextPath();
    engine.pin();
    engine.checkpoint(2);
    c.pinResult(r.id);
    expect(c.save('KC study', followTeam: true), isTrue);
    final fresh = WhatIfController(
      repository: testExplorerRepository(),
      store: store,
    );
    addTearDown(fresh.dispose);
    fresh.reopen(store.entries.single);
    while (fresh.pendingResults.isNotEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(fresh.view.name, 'KC study');
    expect(fresh.view.followTeam, isTrue);
    expect(fresh.results.single.pinned, isTrue);
    expect(
      fresh.resultControllers[r.id]!.selectedOrdinal,
      engine.selectedOrdinal,
    );
    expect(fresh.resultControllers[r.id]!.pinnedOrdinal, engine.pinnedOrdinal);
    expect(fresh.resultControllers[r.id]!.selectedCheckpoint, 2);
    store.available = false;
    expect(fresh.save('unsaved', followTeam: false), isFalse);
    expect(fresh.view.name, 'KC study');
    expect(fresh.notice, contains('has not been saved'));
  });
  test('wrong publication cannot reopen as the latest run', () async {
    final c = await ready();
    addTearDown(c.dispose);
    await c.openSaved();
    final j = c.results.single.toJson();
    (j['matchup'] as Map)['snapshot']['digest'] = 'unavailable';
    final bad = ViewResultRef.fromJson(j);
    c.results[0] = bad.withPresentation(chart: ViewChart.table);
    c.resultControllers.remove(bad.id)?.dispose();
    await c.restoreResult(bad.id);
    expect(c.resultControllers[bad.id], isNull);
    expect(c.resultErrors[bad.id], contains('exact saved result'));
  });
  test(
    'CSV handles quoted commas/newlines and rejects ambiguous structure',
    () {
      final d = UserDataset.parse(
        'a.csv',
        'team,note,value\r\nKC,"first, second",2\r\nDEN,"two\nlines",3',
      );
      expect(d.rows[0]['note'], 'first, second');
      expect(d.rows[1]['note'], 'two\nlines');
      expect(d.digest, hasLength(64));
      for (final raw in [
        'a,a\n1,2',
        'a,b\n1',
        'a\n"unfinished',
        '[{"x":{"nested":1}}]',
      ]) {
        expect(() => UserDataset.parse('bad', raw), throwsFormatException);
      }
    },
  );
  test('data mapping requires identity, clocks, values and context; never applies data', () async {
    final c = await ready();
    addTearDown(c.dispose);
    final d = UserDataset.parse(
      'usage.csv',
      'team,metric,value,observed,available\nKC,targets,8,2026-09-01T12:00:00Z,2026-09-01T13:00:00Z',
    );
    final mapping = {
      'team': DataConcept.team,
      'metric': DataConcept.metric,
      'value': DataConcept.value,
      'observed': DataConcept.observedAt,
      'available': DataConcept.availableAt,
    };
    expect(
      DataProposal.validate(d, {}, source: '', context: '', unit: ''),
      isNotEmpty,
    );
    expect(
      DataProposal.validate(
        d,
        mapping,
        source: 'User observation',
        context: 'Team usage for this matchup',
        unit: 'targets',
      ),
      isEmpty,
    );
    c.addData(
      DataProposal(
        id: 'data',
        fileName: d.name,
        digest: d.digest,
        rowCount: d.rows.length,
        columns: d.columns,
        mapping: mapping,
        source: 'User',
        context: 'Team usage',
        unit: 'targets',
        missingPolicy: 'reject_incomplete_rows',
        matchupId: c.view.activeId!,
        preview: d.rows,
      ),
    );
    expect(c.requiresRun, isTrue);
    await c.openSaved();
    expect(c.results, isEmpty);
    final payload = jsonDecode(c.handoff());
    expect(payload['dataProposals'][0]['appliedToBaseline'], isFalse);
    expect(payload['execution'], isNull);
  });
  testWidgets(
    'BYOD mapping review keeps a proposal, not an applied world change',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      DataProposal? kept;
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: ByodPanel(
                matchupId: 'context',
                onSave: (p) => kept = p,
                onClose: () {},
              ),
            ),
          ),
        ),
      );
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f.first);
        await tester.pumpAndSettle();
        await tester.tap(f.first);
        await tester.pumpAndSettle();
      }

      await tester.enterText(
        find.widgetWithText(TextField, 'Or paste your data'),
        'team,metric,value,observed,available\nKC,targets,8,2026-09-01T12:00:00Z,2026-09-01T13:00:00Z',
      );
      await tap(find.text('Preview data'));
      for (final entry in {
        'team': 'Team identity',
        'metric': 'Measurement name',
        'value': 'Measurement value',
        'observed': 'Observed at (ISO 8601)',
        'available': 'Available at (ISO 8601)',
      }.entries) {
        await tap(
          find.widgetWithText(DropdownButtonFormField<DataConcept>, entry.key),
        );
        await tap(find.text(entry.value).last);
      }
      for (final entry in {
        'Unit (if not a mapped column)': 'targets',
        'Source': 'User observation',
        'Context and proposed use':
            'Team target observations for the focal matchup',
      }.entries) {
        final field = find.widgetWithText(TextField, entry.key);
        await tester.ensureVisible(field);
        await tester.enterText(field, entry.value);
      }
      await tap(find.text('Review mapping'));
      expect(find.text('Keep this data proposal?'), findsOneWidget);
      await tap(find.text('Keep proposal'));
      expect(kept, isNotNull);
      expect(kept!.matchupId, 'context');
      expect(kept!.toJson()['appliedToBaseline'], isFalse);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('What-if large text remains one column without overflow', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1000);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = await ready();
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: WhatIfPage(controller: c),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
  for (final width in [390.0, 1440.0]) {
    testWidgets(
      'quiet full page, one composer and genuine saved response at $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 1000);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final c = WhatIfController(
          repository: testExplorerRepository(),
          store: MemoryViews(),
        );
        await c.init();
        await tester.pumpWidget(
          MaterialApp(
            theme: QuantlayTheme.light,
            home: WhatIfPage(controller: c),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Build around your team'), findsOneWidget);
        expect(find.text('PRO / MAX'), findsOneWidget);
        expect(find.byType(TrajectoryView), findsNothing);
        expect(find.byKey(const ValueKey('what-if-composer')), findsNothing);
        expect(find.byKey(const ValueKey('game-tool-chat')), findsOneWidget);
        await tester.tap(find.text('Start with my team'));
        await tester.pumpAndSettle();
        c.chooseTeam('KC');
        c.chooseMatchup(c.teamMatchups.single);
        await tester.pumpAndSettle();
        c.condition(
          const ViewCondition(
            id: 'seven',
            measure: ViewMeasure.margin,
            line: 7,
            comparator: MarketComparator.atLeast,
          ),
        );
        await tester.runAsync(c.openSaved);
        await tester.pumpAndSettle();
        expect(find.byType(TrajectoryView), findsOneWidget);
        expect(find.byKey(const ValueKey('chat-trace')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('game-tool-chat')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('what-if-composer')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        c.dispose();
      },
    );
  }
  testWidgets('a player handoff opens its prepared draft in the shared dock', (
    tester,
  ) async {
    final c = WhatIfController(
      repository: testExplorerRepository(),
      store: MemoryViews(),
    );
    await c.init();
    c.chooseTeam('KC');
    c.composer.text = 'Explore a change for this player';
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: WhatIfPage(controller: c, initialChat: true),
      ),
    );
    await tester.pumpAndSettle();
    final input = find.byKey(const ValueKey('what-if-composer'));
    expect(input, findsOneWidget);
    expect(
      tester.widget<TextField>(input).controller!.text,
      'Explore a change for this player',
    );
    await tester.tap(find.byTooltip('Close chat'));
    await tester.pumpAndSettle();
    expect(input, findsNothing);
    expect(c.results, isEmpty);
    expect(c.composer.text, 'Explore a change for this player');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
}
