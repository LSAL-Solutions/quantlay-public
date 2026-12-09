import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_page.dart';
import 'package:quantlay/features/workspace/analyst_controller.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/what_if/conditioned_view.dart';
import 'package:quantlay/features/what_if/view_store.dart';
import 'package:quantlay/features/what_if/what_if_controller.dart';
import 'package:quantlay/features/what_if/what_if_page.dart';
import 'package:quantlay/theme.dart';

import 'dart:convert';

import 'support/explorer_fixture.dart';

Future<(ExplorerController, WorkspaceAnalyst)> analystFor() async {
  final c = ExplorerController(repository: testExplorerRepository());
  await c.load((await leadBundle()).member.gameId);
  return (c, WorkspaceAnalyst(c));
}

class MemoryViewStore implements ConditionedViewStore {
  List<SavedConditionedView> entries = [];
  @override
  List<SavedConditionedView> read() => entries;
  @override
  bool write(List<SavedConditionedView> views) {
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

String? mockClipboard(WidgetTester tester) {
  String? copied;
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
        clipboardText = copied;
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return copied;
}

String? clipboardText;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the result in view can be asked about; the draft, not a run', (
    tester,
  ) async {
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = ExplorerController(repository: testExplorerRepository());
    await c.load((await leadBundle()).member.gameId);
    addTearDown(c.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        home: ExplorerPage(controller: c),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('ask-about-result')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ask-about-result')));
    await tester.pumpAndSettle();
    final composer = tester.widget<TextField>(
      find.byKey(const ValueKey('workspace-composer')),
    );
    expect(composer.controller!.text, 'Explain this matchup');
    expect(find.text('Copy answer'), findsNothing, reason: 'nothing ran');
    expect(tester.takeException(), isNull);
  });

  testWidgets('What-if turns and results copy; a result can be asked about', (
    tester,
  ) async {
    clipboardText = null;
    mockClipboard(tester);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 1000);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = WhatIfController(
      repository: testExplorerRepository(),
      store: MemoryViewStore(),
    );
    await c.init();
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: WhatIfPage(controller: c),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start with my team'));
    await tester.pumpAndSettle();
    final copyTurn = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key as ValueKey<String>).value.startsWith('copy-turn-'),
    );
    expect(copyTurn, findsWidgets);
    await tester.ensureVisible(copyTurn.first);
    await tester.tap(copyTurn.first);
    await tester.pumpAndSettle();
    expect(
      clipboardText,
      c.turns.firstWhere((t) => !t.user && t.text.isNotEmpty).text,
    );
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
    final result = c.results.single;
    await tester.ensureVisible(
      find.byKey(ValueKey('copy-result-${result.id}')),
    );
    await tester.tap(find.byKey(ValueKey('copy-result-${result.id}')));
    await tester.pumpAndSettle();
    expect(clipboardText, contains(result.name));
    expect(clipboardText, contains('retained paths'));
    c.composer.text = 'my own words';
    await tester.tap(find.byKey(ValueKey('ask-result-${result.id}')));
    await tester.pumpAndSettle();
    expect(c.composer.text, startsWith('my own words\nAbout "${result.name}"'));
    expect(c.results, hasLength(1), reason: 'asking runs nothing');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  test('a turn pins its scope and copies as plain text', () async {
    final (c, a) = await analystFor();
    addTearDown(() {
      a.dispose();
      c.dispose();
    });
    await a.submit('Explain this matchup');
    expect(a.history, hasLength(1));
    final t = a.history.single;
    final b = c.bundle!;
    expect(t.scopeLabel, contains('${b.awayCode} at ${b.homeCode}'));
    expect(t.scopeLabel, contains('Saved ${b.dateLabel}'));
    expect(t.plainText, contains('Q: Explain this matchup'));
    expect(t.plainText, contains(t.conclusion));
    expect(t.plainText, contains(t.resultId));
    expect(t.conversation, 1);
    expect(t.revisionOf, isNull);
    expect(t.regeneratedFrom, isNull);
  });

  test('editing a question makes a revision and keeps the original', () async {
    final (c, a) = await analystFor();
    addTearDown(() {
      a.dispose();
      c.dispose();
    });
    await a.submit('Explain this matchup');
    final original = a.history.single;
    a.edit(original);
    expect(a.editing, same(original));
    expect(a.draft.text, 'Explain this matchup');
    a.draft.text = 'Show ${c.bundle!.home} wins';
    await a.submit(a.draft.text);
    expect(a.editing, isNull);
    expect(a.history, hasLength(2));
    expect(a.history.last.revisionOf, original.id);
    expect(a.history.first, same(original));
    expect(original.request, 'Explain this matchup');
    // Cancelling an untouched edit clears the copied question; a changed
    // draft is the person's and stays.
    a.edit(original);
    a.cancelEdit();
    expect(a.editing, isNull);
    expect(a.draft.text, isEmpty);
    a.edit(original);
    a.draft.text = 'my own words';
    a.cancelEdit();
    expect(a.draft.text, 'my own words');
  });

  test(
    'regenerate narrates the pinned scope again and leaves the page',
    () async {
      final (c, a) = await analystFor();
      addTearDown(() {
        a.dispose();
        c.dispose();
      });
      await a.submit('Show ${c.bundle!.home} wins');
      final first = a.history.single;
      expect(
        c.question,
        first.question,
        reason: 'the request asked to be shown',
      );
      c.choose(ExplorerQuestion.all, userInitiated: true);
      await a.regenerate(first);
      expect(a.history, hasLength(2));
      final again = a.history.last;
      expect(again.regeneratedFrom, first.id);
      expect(again.request, first.request);
      expect(again.question, first.question);
      expect(again.scopeLabel, first.scopeLabel);
      expect(again.resultId, first.resultId);
      expect(
        c.question,
        ExplorerQuestion.all,
        reason: 'no page action replayed',
      );
    },
  );

  test('suggestions never overwrite a draft', () async {
    final (c, a) = await analystFor();
    addTearDown(() {
      a.dispose();
      c.dispose();
    });
    a.insertSuggestion('Explain this matchup');
    expect(a.draft.text, 'Explain this matchup');
    a.draft.text = 'my own words';
    a.insertSuggestion('Show KC wins');
    expect(a.draft.text, 'my own words\nShow KC wins');
    expect(a.draft.selection.baseOffset, a.draft.text.length);
    a.insertSuggestion('Show KC wins');
    expect(a.draft.text, 'my own words\nShow KC wins', reason: 'no duplicate');
  });

  test('a new conversation keeps the draft and the earlier turns', () async {
    final (c, a) = await analystFor();
    addTearDown(() {
      a.dispose();
      c.dispose();
    });
    await a.submit('Explain this matchup');
    a.draft.text = 'next question';
    a.newConversation();
    expect(a.conversation, 2);
    expect(a.thread, isEmpty);
    expect(a.history, hasLength(1));
    expect(a.draft.text, 'next question');
    expect(a.answer, isNull);
    await a.submit('Explain this matchup');
    expect(a.thread, hasLength(1));
    expect(a.history, hasLength(2));
    expect(a.history.last.conversation, 2);
    expect(a.history.first.conversation, 1);
  });

  testWidgets('message actions are visible controls; copy is plain text', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = ExplorerController(repository: testExplorerRepository());
    await c.load((await leadBundle()).member.gameId);
    addTearDown(c.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        home: ExplorerPage(controller: c),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('game-tool-chat')));
    await tester.pumpAndSettle();
    // Three starters, never more, and the scope line names the game.
    expect(find.byType(ActionChip), findsNWidgets(3));
    final b = c.bundle!;
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('composer-scope'))).data,
      contains('${b.awayCode} at ${b.homeCode}'),
    );
    await tester.enterText(
      find.byKey(const ValueKey('workspace-composer')),
      'Explain this matchup',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Send question'));
    await tester.pumpAndSettle();
    // Actions are buttons in the flow, reachable by keyboard and touch.
    for (final label in ['Copy answer', 'Edit question', 'Regenerate answer']) {
      expect(find.widgetWithText(TextButton, label), findsOneWidget);
    }
    await tester.ensureVisible(find.text('Copy answer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy answer'));
    await tester.pumpAndSettle();
    expect(copied, contains('Q: Explain this matchup'));
    expect(find.text('Answer copied'), findsOneWidget);
    // Edit opens an explicit state and fills the composer; cancel closes it.
    await tester.ensureVisible(find.text('Edit question'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit question'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('editing-question')), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('workspace-composer')))
          .controller!
          .text,
      'Explain this matchup',
    );
    await tester.tap(find.byTooltip('Cancel edit'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('editing-question')), findsNothing);
    // Every turn shows its pinned scope.
    expect(find.textContaining('Saved ${b.dateLabel}'), findsWidgets);
    // A new conversation clears the transcript, keeps history.
    await tester.tap(find.byKey(const ValueKey('new-conversation')));
    await tester.pumpAndSettle();
    expect(find.byType(ActionChip), findsNWidgets(3));
    expect(find.text('Copy answer'), findsNothing);
    final analyst = tester
        .widget<ExplorerPage>(find.byType(ExplorerPage))
        .controller;
    expect(analyst, same(c));
    expect(tester.takeException(), isNull);
  });
}

// ---- Result-level ask and What-if copy -------------------------------------
