import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_page.dart';
import 'package:quantlay/features/explorer/game_switcher.dart';
import 'package:quantlay/features/explorer/odds.dart';
import 'package:quantlay/features/workspace/analyst_controller.dart';
import 'package:quantlay/features/workspace/analyst_panel.dart';
import 'package:quantlay/features/workspace/workspace_data.dart';
import 'package:quantlay/features/workspace/attack_matchup_panel.dart';
import 'package:quantlay/features/workspace/workspace_panels.dart';
import 'package:quantlay/features/homepage/home_analysis.dart';
import 'package:quantlay/features/venue/kickoff_weather.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';

Future<ExplorerController> controller() async {
  final c = ExplorerController(repository: testExplorerRepository());
  await c.load('2026_01_NE_SEA');
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'NE lane count, median and denominator are the original saved receipts',
    () async {
      final c = await controller();
      final f = (await WorkspaceFacts.load(
        HomepageRepository(assets: c.repository.assets),
        c.bundle!,
      ))!;
      expect(f.away.rushing.middle!.count, 143);
      expect(f.away.rushing.n, 500);
      expect(f.away.rushing.middle!.median, 3);
      expect(f.home.rushing.middle!.count, 151);
      expect(f.home.rushing.n, 564);
      expect(f.away.rushing.share(f.away.rushing.middle!), .286);
      expect(f.home.players.first.id, '00-0038543');
      expect(f.home.players.first.targets, 185);
      expect(f.home.players.first.image!['sha256'], hasLength(64));
      expect(
        () => RushingSample({
          'n': 10,
          'entries': [
            {'channel': 'MID', 'count': 9},
          ],
        }),
        throwsFormatException,
      );
      c.dispose();
    },
  );
  test('show outcome commits full-population answer and the same retained read; follow-up pins survive', () async {
    final c = await controller();
    final a = WorkspaceAnalyst(c);
    await a.submit('Show the games Seattle wins.');
    final b = a.explorer.bundle!;
    expect(a.explorer.question, ExplorerQuestion.homeWin);
    expect(a.answer!.question, ExplorerQuestion.homeWin);
    expect(a.answer!.analysis!.bundle, same(b));
    expect(
      a.answer!.conclusion,
      contains(grouped(b.countFor(ExplorerQuestion.homeWin))),
    );
    a.pin(a.answer!);
    final first = a.answer!;
    await a.submit('How does that compare with the book?');
    expect(a.answer!.kind, AnswerKind.market);
    expect(a.answer!.question, ExplorerQuestion.homeWin);
    expect(a.answer!.quote, isNull);
    expect(a.pinned.single, same(first));
    expect(
      ExplorerMarketDefinition.forQuestion(
        b,
        ExplorerQuestion.homeWin,
      )!.settlement,
      'tie_is_nonwin',
    );
    a.dispose();
    a.explorer.dispose();
  });
  test(
    'explanation preserves plot; follow-up retains the answered outcome',
    () async {
      final c = await controller();
      final a = WorkspaceAnalyst(c);
      await a.submit('How often does Seattle win?');
      expect(a.explorer.question, ExplorerQuestion.all);
      expect(a.answer!.kind, AnswerKind.outcome);
      await a.submit('How does that compare with the book?');
      expect(a.answer!.question, ExplorerQuestion.homeWin);
      expect(a.explorer.question, ExplorerQuestion.all);
      await a.submit('Show Seattle wins if they trail at halftime');
      expect(a.answer!.kind, AnswerKind.unavailable);
      expect(a.explorer.question, ExplorerQuestion.all);
      a.dispose();
      a.explorer.dispose();
    },
  );
  test('late answers cannot attach to a new game; stop cancels and preserves last result', () async {
    final c = await controller();
    final pending = Completer<AnswerSelection>();
    final a = WorkspaceAnalyst(c, resolver: (_, _) => pending.future);
    final response = a.submit('Show Seattle wins');
    expect(a.loading, isTrue);
    await c.load(leadGameId);
    pending.complete(
      const AnswerSelection(AnswerKind.outcome, 'outcome:homeWin', show: true),
    );
    await response;
    expect(a.answer, isNull);
    expect(c.question, ExplorerQuestion.all);
    a.dispose();
    c.dispose();
    final c2 = await controller();
    var wait = false;
    final next = Completer<AnswerSelection>();
    final a2 = WorkspaceAnalyst(
      c2,
      resolver: (q, ctx) => wait ? next.future : resolveSavedQuestion(q, ctx),
    );
    await a2.submit('Explain this matchup');
    final valid = a2.answer;
    wait = true;
    final response2 = a2.submit('Show Seattle wins');
    a2.stop();
    next.complete(
      const AnswerSelection(AnswerKind.outcome, 'outcome:homeWin', show: true),
    );
    await response2;
    expect(a2.answer, same(valid));
    expect(c2.question, ExplorerQuestion.all);
    expect(a2.stopped, isTrue);
    a2.dispose();
    c2.dispose();
  });
  test('structured result selection rejects unknown refs and retains the valid chart', () async {
    final c = await controller();
    var invalid = false;
    final a = WorkspaceAnalyst(
      c,
      resolver: (q, ctx) => invalid
          ? Future.value(
              const AnswerSelection(AnswerKind.outcome, 'probability:made-up'),
            )
          : resolveSavedQuestion(q, ctx),
    );
    await a.submit('Show Seattle wins');
    final valid = a.answer;
    invalid = true;
    await a.submit('Invent a result');
    expect(a.answer, same(valid));
    expect(a.error, isNotNull);
    a.dispose();
    c.dispose();
  });
  test(
    'player context does not turn the selected game market into a player prop',
    () async {
      final c = await controller();
      final a = WorkspaceAnalyst(c);
      await a.submit('Show Seattle wins');
      final player = a.facts!.home.players.first;
      a.selectPlayer(player);
      await a.submit('Explain this player');
      expect(a.answer!.analysis!.playerIds, [player.id]);
      expect(a.explorer.question, ExplorerQuestion.homeWin);
      a.pin(a.answer!);
      final saved = a.answer!;
      await a.explorer.load(leadGameId);
      expect(a.selectedPlayer, isNull);
      expect(a.answer, isNull);
      expect(a.pinned.single, same(saved));
      expect(a.canApply(saved), isFalse);
      a.dispose();
      a.explorer.dispose();
    },
  );
  test(
    'weather is bound to stadium, forecast identity and its own issued clock',
    () async {
      final c = await controller(), b = c.bundle!;
      final j = <String, dynamic>{
        'gameId': b.member.gameId,
        'forecastDigest': b.member.digest,
        'stadium': 'Lumen Field',
        'source': 'Test fixture',
        'sourceUrl': 'https://example.com/weather',
        'issuedAt': '2026-09-02T12:00:00Z',
        'validAt': '2026-09-10T20:00:00Z',
        'payload': {
          'version': '3.1',
          'id': 'fixture',
          'location': {'name': 'Seattle'},
          'units': {'temperature': 'fahrenheit'},
          'time': {'localTimeOfDay': .5},
          'updatedAt': '2026-09-02T12:00:00Z',
          'current': {
            'temperature': 72,
            'tempMin': 65,
            'tempMax': 78,
            'conditionCode': 'rain',
          },
          'forecast': [
            {
              'label': 'Thu',
              'tempMin': 65,
              'tempMax': 78,
              'conditionCode': 'rain',
            },
          ],
        },
      };
      final r = KickoffWeather(j);
      expect(r.matches(b, 'Lumen Field'), isTrue);
      expect(r.matches(b, 'Arrowhead Stadium'), isFalse);
      expect(r.newerThan(b), isTrue);
      expect(
        () => KickoffWeather({...j, 'sourceUrl': 'javascript:bad'}),
        throwsFormatException,
      );
      expect(
        await KickoffWeather.load(c.repository.assets, b, 'Lumen Field'),
        isNull,
      );
      c.dispose();
    },
  );
  test('a delayed reply does not erase the next draft', () async {
    final c = await controller();
    final pending = Completer<AnswerSelection>();
    final a = WorkspaceAnalyst(c, resolver: (_, _) => pending.future);
    a.draft.text = 'Explain this matchup';
    final response = a.submit(a.draft.text);
    expect(a.draft.text, isEmpty);
    a.draft.text = 'A follow-up I am still writing';
    pending.complete(const AnswerSelection(AnswerKind.finding, 'brief'));
    await response;
    expect(a.answer, isNotNull);
    expect(a.draft.text, 'A follow-up I am still writing');
    a.dispose();
    c.dispose();
  });

  testWidgets(
    'new replies respect reading position; Latest, resize and drag work',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 1000);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final c = await controller();
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          home: ExplorerPage(controller: c),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('game-tool-chat')));
      await tester.pumpAndSettle();
      final a = tester.widget<AnalystPanel>(find.byType(AnalystPanel)).analyst;
      final thread = tester
          .widget<SingleChildScrollView>(
            find.byKey(const PageStorageKey('workspace-conversation-scroll')),
          )
          .controller!;
      await a.submit('Show Seattle wins');
      await tester.pumpAndSettle();
      expect(thread.position.extentBefore, lessThanOrEqualTo(20));
      thread.jumpTo(0);
      await tester.pumpAndSettle();
      await a.submit('Explain this matchup');
      await tester.pumpAndSettle();
      expect(thread.offset, 0);
      expect(find.byKey(const ValueKey('chat-latest')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('chat-latest')));
      await tester.pumpAndSettle();
      expect(thread.position.extentAfter, lessThan(1));
      await a.submit('Compare with the market');
      await tester.pumpAndSettle();
      final canvas = tester.getRect(
        find.byKey(const ValueKey('workspace-conversation')),
      );
      final reply = tester.getRect(find.text('Compare with the market'));
      expect(reply.top, greaterThanOrEqualTo(canvas.top));
      expect(reply.bottom, lessThanOrEqualTo(canvas.bottom));
      final sheet = find.byKey(const ValueKey('game-chat-sheet'));
      final halfHeight = tester.getSize(sheet).height;
      await tester.tap(find.byTooltip('Expand chat'));
      await tester.pumpAndSettle();
      expect(tester.getSize(sheet).height, greaterThan(halfHeight));
      await tester.tap(find.byTooltip('Reduce chat height'));
      await tester.pumpAndSettle();
      expect(tester.getSize(sheet).height, halfHeight);
      await tester.drag(
        find.byKey(const ValueKey('chat-drag-handle')),
        const Offset(0, 140),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('workspace-composer')), findsNothing);
      expect(a.history, hasLength(3));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
    },
  );

  for (final size in [
    const Size(1182, 1026),
    const Size(1440, 1100),
    const Size(2560, 1440),
  ]) {
    testWidgets(
      'chat sheet preserves draft and reading position and fits the keyboard at $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final c = await controller();
        await tester.pumpWidget(
          MaterialApp(
            theme: QuantlayTheme.dark,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(size.height == 1000 ? 2 : 1),
              ),
              child: child!,
            ),
            home: ExplorerPage(controller: c),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('workspace-composer')), findsNothing);
        final bar = find.byKey(const ValueKey('game-tools-bar'));
        final dock = tester.getRect(bar);
        if (size.width < 760) {
          expect(dock.left, 0);
          expect(dock.width, size.width);
          expect(dock.bottom, size.height);
        } else {
          expect(dock.width, lessThanOrEqualTo(380));
          expect(dock.left, greaterThanOrEqualTo(16));
          expect(dock.right, lessThanOrEqualTo(size.width - 16));
        }
        await tester.tap(find.byKey(const ValueKey('game-tool-chat')));
        await tester.pumpAndSettle();
        final sheet = tester.getRect(
          find.byKey(const ValueKey('game-chat-sheet')),
        );
        // Ask grows into the conversation at the same bottom anchor.
        expect(bar, findsNothing);
        expect(sheet.bottom, greaterThan(dock.top));
        expect(sheet.left, greaterThanOrEqualTo(size.width < 760 ? 0 : 12));
        final input = find.byKey(const ValueKey('workspace-composer'));
        expect(input, findsOneWidget);
        expect(tester.widget<TextField>(input).focusNode!.hasFocus, isFalse);
        expect(find.text('What would you like to explore?'), findsNothing);
        await tester.tapAt(
          tester.getCenter(find.byKey(const ValueKey('sheet-composer'))),
        );
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(input).focusNode!.hasFocus, isTrue);
        await tester.enterText(input, 'Show Seattle wins');
        await tester.pump();
        await tester.tap(find.byTooltip('Send question'));
        await tester.pumpAndSettle();
        expect(c.question, ExplorerQuestion.homeWin);
        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const ValueKey('workspace-conversation')),
          findsOneWidget,
        );
        await tester.enterText(input, 'Unsent follow-up');
        final thread = tester
            .widget<SingleChildScrollView>(
              find.byKey(const PageStorageKey('workspace-conversation-scroll')),
            )
            .controller!;
        thread.jumpTo(0);
        await tester.pumpAndSettle();
        final readingPosition = thread.offset;
        await tester.drag(
          find.byKey(const ValueKey('workspace-conversation')),
          const Offset(0, -35),
        );
        await tester.pumpAndSettle();
        expect(find.byTooltip('Close chat'), findsOneWidget);
        thread.jumpTo(readingPosition);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Close chat'));
        await tester.pumpAndSettle();
        expect(input, findsNothing);
        expect(
          find.byKey(const ValueKey('workspace-conversation')),
          findsNothing,
        );
        await tester.tap(find.byKey(const ValueKey('game-tool-chat')));
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextField>(input).controller!.text,
          'Unsent follow-up',
        );
        expect(thread.offset, readingPosition);
        final page = tester
            .widget<SingleChildScrollView>(
              find.byKey(const ValueKey('workspace-scroll')),
            )
            .controller!;
        page.jumpTo(100);
        await tester.pumpAndSettle();
        expect(
          input,
          findsOneWidget,
          reason: 'Programmatic movement must not close chat',
        );
        final outside = Offset(
          8,
          tester.getTopLeft(find.byKey(const ValueKey('workspace-scroll'))).dy +
              24,
        );
        await tester.sendEventToBinding(
          PointerScrollEvent(
            position: outside,
            scrollDelta: const Offset(0, 8),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          input,
          findsOneWidget,
          reason: 'A stray wheel tick must not close chat',
        );
        for (var i = 0; i < 2; i++) {
          await tester.sendEventToBinding(
            PointerScrollEvent(
              position: outside,
              scrollDelta: const Offset(0, 8),
            ),
          );
          await tester.pump(const Duration(milliseconds: 30));
        }
        await tester.pumpAndSettle();
        expect(
          input,
          findsNothing,
          reason: 'Scrolling the game closes only the sheet',
        );
        await tester.tap(find.byKey(const ValueKey('game-tool-chat')));
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextField>(input).controller!.text,
          'Unsent follow-up',
        );
        expect(thread.offset, readingPosition);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(input, findsNothing);
        await tester.tap(find.byKey(const ValueKey('game-tool-chat')));
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(ExplorerPage), findsOneWidget);
        expect(input, findsNothing);
        await tester.tap(find.byKey(const ValueKey('game-tool-chat')));
        await tester.pumpAndSettle();
        if (size.width >= 1100) {
          // The field sits above the finding/attack row; the players sit
          // beneath the market card in its left column at full width, or
          // with the updates below it when stacked. Inspect those slots.
          final field = tester.getRect(
            find.byKey(const ValueKey('game-explorer-hero')),
          );
          final attack = tester.getRect(find.byType(AttackMatchupPanel));
          final players = tester.getRect(find.byType(PlayersPanel));
          expect(attack.top, greaterThan(field.bottom));
          expect(players.top, greaterThan(attack.top));
          expect(players.left, greaterThanOrEqualTo(field.left));
          expect(players.right, lessThanOrEqualTo(field.right));
        }
        if (size.width < 760) {
          tester.view.viewInsets = const FakeViewPadding(bottom: 300);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(
            tester.getBottomLeft(find.byTooltip('Send question')).dy,
            lessThan(size.height - 300),
          );
          tester.view.resetViewInsets();
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byTooltip('Close chat'));
        await tester.pumpAndSettle();
        final selected = c.question;
        final semantics = tester.ensureSemantics();
        final directory = find.textContaining(RegExp(r'^All \d+ players'));
        await tester.ensureVisible(directory);
        await tester.tap(directory);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('player-sheet-search')),
          'Jaxon',
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('player-sheet-row:00-0038543')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('game-brief-sheet')), findsOneWidget);
        expect(find.text('Jaxon Smith-Njigba'), findsWidgets);
        expect(find.byTooltip('Close player details'), findsOneWidget);
        expect(input, findsNothing);
        expect(c.question, selected);
        await tester.tap(find.byTooltip('Close player details'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('game-tool-chat')));
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextField>(input).controller!.text,
          'Unsent follow-up',
        );
        semantics.dispose();
        await tester.pumpWidget(const SizedBox.shrink());
        c.dispose();
      },
    );
  }
  testWidgets('the game tools float over the page, and the title keeps only '
      'what the snapshot itself says', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    final c = await controller();
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        home: ExplorerPage(controller: c),
      ),
    );
    await tester.pumpAndSettle();
    // No strip of its own: the bar is laid over the page, not beside it.
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).first).bottomNavigationBar,
      isNull,
    );
    final bar = tester.getRect(find.byKey(const ValueKey('game-tools-bar')));
    final page = tester.getRect(find.byKey(const ValueKey('workspace-scroll')));
    expect(bar.width, lessThan(page.width * .5), reason: 'a pill, not a bar');
    expect(
      page.bottom,
      greaterThan(bar.bottom),
      reason: 'the page runs under the tools rather than ending at them',
    );
    // The end of the page still clears them.
    await tester.drag(
      find.byKey(const ValueKey('workspace-scroll')),
      const Offset(0, -20000),
    );
    await tester.pumpAndSettle();
    final last = tester.getRect(find.text('Track record').first);
    expect(last.bottom, lessThan(bar.top));
    // Every page carries the same foot.
    expect(find.byKey(const ValueKey('quantlay-footer')), findsOneWidget);
    expect(find.text('Track record'), findsOneWidget);
    expect(find.text('Model'), findsOneWidget);
    expect(find.text('Support'), findsOneWidget);
    expect(
      find.text('Game explorer'),
      findsNothing,
      reason: 'a page does not offer the page you are reading',
    );
    // Redundant controls are gone: the conversation has its floating tool and
    // appearance lives in the header.
    expect(find.byTooltip('Ask about this game'), findsNothing);
    expect(find.byTooltip('Appearance'), findsNothing);
    expect(find.byTooltip('Snapshot details'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('an open conversation dims the game without taking it away', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    final c = await controller();
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        home: ExplorerPage(controller: c),
      ),
    );
    await tester.pumpAndSettle();
    AnimatedOpacity dim() => tester.widget<AnimatedOpacity>(
      find.ancestor(
        of: find.byKey(const ValueKey('chat-scrim')),
        matching: find.byType(AnimatedOpacity),
      ),
    );
    expect(dim().opacity, 0, reason: 'nothing is dimmed while reading');
    await tester.tap(find.byKey(const ValueKey('game-tool-chat')));
    await tester.pumpAndSettle();
    expect(dim().opacity, 1);
    // The dim is not a barrier: the page scrolls behind it, which is how the
    // sheet is dismissed.
    expect(
      find.ancestor(
        of: find.byType(ColoredBox),
        matching: find.byType(IgnorePointer),
      ),
      findsWidgets,
    );
    await tester.drag(
      find.byKey(const ValueKey('workspace-scroll')),
      const Offset(0, -900),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('the games keep their place while the game scrolls under them', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    final c = await controller();
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        home: ExplorerPage(controller: c),
      ),
    );
    await tester.pumpAndSettle();
    final band = find.byKey(const ValueKey('games-band'));
    final page = find.byKey(const ValueKey('workspace-scroll'));
    final scene = tester.getRect(
      find.byKey(const ValueKey('game-context-header')),
    );
    final paperFinder = find.byKey(const ValueKey('game-chart-paper'));
    final paper = tester.getRect(paperFinder);
    final material = tester.widget<Material>(paperFinder);
    expect(paper.top, scene.bottom, reason: 'one seam, with no gap or overlap');
    expect(paper.left, scene.left);
    expect(paper.right, scene.right);
    expect(material.elevation, 0);
    expect(material.shadowColor, Colors.transparent);
    expect(find.textContaining('How it works'), findsOneWidget);
    expect(find.byTooltip('Snapshot details'), findsOneWidget);
    expect((material.borderRadius! as BorderRadius).topLeft, Radius.zero);
    expect(
      tester.getRect(find.byKey(const ValueKey('game-context-slot'))),
      scene,
    );
    expect(band, findsOneWidget);
    expect(
      find.descendant(of: page, matching: band),
      findsNothing,
      reason: 'the strip is not part of what scrolls',
    );
    final before = tester.getRect(band);
    expect(
      tester.getRect(page).top,
      greaterThanOrEqualTo(before.bottom),
      reason: 'the page runs under the games, not behind them',
    );
    await tester.drag(page, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(tester.getRect(band), before);
    // The quiet strip keeps the current game in place and switches peers.
    final switcher = tester.widget<GameSwitcher>(find.byType(GameSwitcher));
    expect(
      switcher.members!.any((m) => m.gameId == c.bundle!.member.gameId),
      isTrue,
      reason: 'the shown game keeps its place in the shared calendar',
    );
    final nextId = switcher.members!
        .firstWhere((m) => m.gameId != c.bundle!.member.gameId)
        .gameId;
    final nextGame = find.byKey(ValueKey('slate-game-$nextId'));
    await tester.ensureVisible(nextGame);
    await tester.tap(nextGame);
    await tester.pumpAndSettle();
    expect(c.bundle!.member.gameId, nextId);
    expect(tester.getRect(band), before);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
  });
}
