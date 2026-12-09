import 'package:quantlay/layout/compact_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_page.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/markets/mobile_question_panel.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

Future<ExplorerController> loadQuestion() async {
  final c = ExplorerController(repository: testExplorerRepository());
  await c.load(leadGameId);
  await c.market.load();
  c.choose(ExplorerQuestion.homeBySeven);
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The margin question asks at DraftKings' KC −2.5: KC by 3 or more.
  setUp(rememberPulledLines);
  test(
    'one answer uses the committed denominator and names the join',
    () async {
      final c = await loadQuestion();
      addTearDown(c.dispose);
      final answer = QuestionPanelAnswer(c);
      expect(answer.count, 3363);
      expect(answer.sentence, 'of 8,192 games — about 41 in 100.');
      expect(answer.drawn, '196 of the 512 drawn are lit.');
      final parent = MarketQuery(
        snapshotKey: c.bundle!.snapshotKey,
        revision: 1,
        clauses: [
          MarketClause(
            id: 'parent',
            definition: MarketDefinition.forQuestion(
              c.bundle!,
              ExplorerQuestion.homeWin,
            )!,
          ),
        ],
      );
      c.market.replaceQuery(
        MarketQuery(
          snapshotKey: c.bundle!.snapshotKey,
          revision: 2,
          population: parent,
          clauses: [
            MarketClause(
              id: 'margin',
              definition: MarketDefinition.forQuestion(
                c.bundle!,
                ExplorerQuestion.homeBySeven,
              )!,
            ),
            MarketClause(
              id: 'total',
              definition: MarketDefinition.forQuestion(
                c.bundle!,
                ExplorerQuestion.over,
              )!,
            ),
          ],
        ),
      );
      expect(c.market.apply(), isTrue);
      expect(answer.denominator, c.bundle!.countFor(ExplorerQuestion.homeWin));
      expect(answer.sentence, contains('match all questions together'));
      expect(
        answer.sentence,
        startsWith('of ${grouped(answer.denominator)} games'),
      );
      c.clearFilters();
      expect(answer.count, 8192);
      expect(answer.question, 'All games');
      expect(answer.primaryLabel, 'View all games');
    },
  );

  test('zero recovery removes the last committed question and preserves an open draft', () async {
    final c = await loadQuestion();
    addTearDown(c.dispose);
    final first = MarketClause(
      id: 'margin',
      definition: MarketDefinition.forQuestion(
        c.bundle!,
        ExplorerQuestion.homeBySeven,
      )!,
    );
    final tail = MarketClause(
      id: 'tail',
      definition: MarketDefinition.forQuestion(
        c.bundle!,
        ExplorerQuestion.over,
      )!.at(10000),
    );
    c.market.replaceDraft([first, tail]);
    expect(c.market.apply(), isTrue);
    final answer = QuestionPanelAnswer(c);
    expect(answer.count, 0);
    expect(answer.sentence, 'No games in this population match.');
    expect(answer.primaryLabel, 'Remove the last question');
    c.market.replaceQuery(
      MarketQuery(
        snapshotKey: c.bundle!.snapshotKey,
        revision: 8,
        clauses: [first, tail],
        join: MarketJoin.any,
      ),
    );
    final draft = c.market.draft!.contentKey;
    answer.removeLast();
    expect(c.market.applied!.clauses.map((item) => item.id), ['margin']);
    expect(answer.count, 3363);
    expect(c.market.applied!.join, MarketJoin.all);
    expect(c.market.draft!.contentKey, draft);
  });

  for (final (dark, width, scale) in [
    (true, 390.0, 1.0),
    (false, 390.0, 1.0),
    (true, 320.0, 2.0),
  ]) {
    testWidgets(
      'answer precedes one primary action at $width/$scale, dark=$dark',
      (tester) async {
        tester.view.physicalSize = Size(width, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final c = await loadQuestion();
        var viewed = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? QuantlayTheme.dark : QuantlayTheme.light,
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 1000),
                textScaler: TextScaler.linear(scale),
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: ListenableBuilder(
                      listenable: c,
                      builder: (_, _) => MobileQuestionPanel(
                        controller: c,
                        onView: () => viewed++,
                        onFilters: () {},
                        onBuild: () {},
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final panel = find.byType(MobileQuestionPanel);
        final primary = find.byKey(const ValueKey('mobile-question-view'));
        final count = find.text('3,363');
        expect(
          find.descendant(of: panel, matching: find.byType(FilledButton)),
          findsOneWidget,
        );
        expect(
          tester.getTopLeft(find.byType(InputChip)).dy,
          lessThan(tester.getTopLeft(count).dy),
        );
        expect(
          tester.getBottomLeft(count).dy,
          lessThan(tester.getTopLeft(primary).dy),
        );
        expect(tester.getSize(primary).width, tester.getSize(panel).width);
        expect(tester.getSize(primary).height, greaterThanOrEqualTo(48));
        final build = find.widgetWithText(OutlinedButton, 'Add to build');
        // The desktop's own verb: "Market filters", counted once applied.
        final filters = find.byKey(const ValueKey('mobile-question-filters'));
        expect(
          find.descendant(
            of: filters,
            matching: find.textContaining('Market filters'),
          ),
          findsOneWidget,
        );
        expect(tester.getSize(build).width, tester.getSize(filters).width);
        expect(tester.getSize(build).height, greaterThanOrEqualTo(44));
        expect(find.textContaining('%'), findsNothing);
        await tester.ensureVisible(primary);
        await tester.tap(primary);
        expect(viewed, 1);
        expect(c.fullCount, 3363);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(
          find.byKey(const ValueKey('mobile-question-clear')),
        );
        await tester.tap(find.byKey(const ValueKey('mobile-question-clear')));
        await tester.pumpAndSettle();
        expect(find.text('8,192'), findsOneWidget);
        expect(find.text('View all games'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        c.dispose();
      },
    );
  }

  testWidgets('mobile page registers tools with the shared shell without a second dock', (tester) async {
    tester.view.physicalSize = const Size(390, 844); tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize); addTearDown(tester.view.resetDevicePixelRatio);
    final c = await loadQuestion();
    final hooks = QuantlayShellHooksController();
    await tester.pumpWidget(MaterialApp(theme: QuantlayTheme.dark,
      home: QuantlayShellChat(notifier: hooks, child: ExplorerPage(controller: c)),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mobile-question-panel')), findsNothing);
    expect(find.byKey(const ValueKey('game-tools-bar')), findsNothing);
    expect(hooks.value?.viewSelection, isNotNull);
    expect(hooks.value?.editSelection, isNotNull);
    hooks.value!.viewSelection!();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('game-brief-sheet')), findsOneWidget);
    await tester.tap(find.byTooltip('Close brief'));
    await tester.pumpAndSettle();
    expect(c.fullCount, 3363);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(hooks.value, isNull);
    hooks.dispose(); c.dispose();
  });
}
