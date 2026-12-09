import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/checkpoint_detail.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_page.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/workspace/attack_brief.dart';
import 'package:quantlay/features/workspace/game_brief.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The quick questions ask at the game's own lines: the saved 42.5 total and
  // DraftKings' KC −2.5.
  setUp(rememberPulledLines);
  Future<ExplorerController> mount(
    WidgetTester tester, {
    bool phone = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(phone ? 390 : 1600, phone ? 844 : 1100);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = ExplorerController(repository: testExplorerRepository());
    await c.load(leadGameId);
    await c.market.load();
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: ExplorerPage(controller: c),
      ),
    );
    await tester.pumpAndSettle();
    // These picker scenarios begin with all games, after the page's default
    // calibrated question has settled.
    c.clearFilters();
    await tester.pumpAndSettle();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    });
    return c;
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
    await tester.tap(finder.first);
    await tester.pumpAndSettle();
  }

  for (final phone in [false, true]) {
    testWidgets(
      'market picker applies real counts and preserves sheet/tab state ${phone ? 'phone' : 'desktop'}',
      (tester) async {
        final c = await mount(tester, phone: phone);
        if (phone) {
          await tapVisible(
            tester,
            find.byKey(const ValueKey('mobile-question-action')),
          );
          await tapVisible(tester, find.text('Edit'));
        } else {
          await tapVisible(tester, find.text('Market filters'));
        }
        expect(
          find.text(
            'No verified sportsbook catalog is connected for this game.',
          ),
          findsOneWidget,
        );
        await tapVisible(tester, find.text('Build a custom question'));
        await tester.enterText(
          find.widgetWithText(TextField, 'Custom threshold'),
          '42', // Whole points; over 42 counts the same games as the saved 42.5.
        );
        await tapVisible(tester, find.text('Add condition'));
        expect(c.market.dirty, isTrue);
        expect(c.fullCount, 8192);
        await tapVisible(tester, find.text('Show matching games'));
        expect(c.fullCount, c.bundle!.countFor(ExplorerQuestion.over));
        expect(find.byKey(const ValueKey('game-brief-sheet')), findsOneWidget);
        await tapVisible(tester, find.text('Paths'));
        expect(
          find.textContaining('Examples are the first 12'),
          findsOneWidget,
        );
        final count = c.fullCount;
        await tester.drag(
          find.byKey(const ValueKey('market-readout-scroll')),
          const Offset(0, -160),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('game-brief-sheet')), findsOneWidget);
        await tester.tap(find.byTooltip('Close brief'));
        await tester.pumpAndSettle();
        expect(c.fullCount, count);
        expect(c.market.hasApplied, isTrue);
        await tapVisible(
          tester,
          phone
              ? find.byKey(const ValueKey('mobile-question-action'))
              : find.text('View matches'),
        );
        expect(
          find.textContaining('Examples are the first 12'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'quick outcomes and the field remain on page and update an open brief',
    (tester) async {
      final c = await mount(tester);
      c.market.putDraft(
        MarketClause(
          id: 'test',
          definition: MarketDefinition.forQuestion(
            c.bundle!,
            ExplorerQuestion.over,
          )!,
        ),
      );
      c.market.apply();
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('View matches'));
      final quick = find.byKey(const ValueKey('game-question-homeBySeven'));
      await tapVisible(tester, quick);
      expect(c.fullCount, 3363);
      expect(find.byKey(const ValueKey('game-brief-sheet')), findsOneWidget);
      expect(
        find.text('3,363 of 8,192 eligible simulated games match.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('game-outcome-plot')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'outside vertical wheel dismisses only the brief; programmatic movement does not',
    (tester) async {
      final c = await mount(tester);
      c.market.putDraft(
        MarketClause(
          id: 'test',
          definition: MarketDefinition.forQuestion(
            c.bundle!,
            ExplorerQuestion.homeBySeven,
          )!,
        ),
      );
      c.market.apply();
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('View matches'));
      final finder = find.byKey(const ValueKey('workspace-scroll'));
      final scrollable = tester.state<ScrollableState>(
        find.descendant(of: finder, matching: find.byType(Scrollable)).first,
      );
      scrollable.position.jumpTo(scrollable.position.pixels + 25);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('game-brief-sheet')), findsOneWidget);
      await tester.sendEventToBinding(
        const PointerScrollEvent(
          position: Offset(200, 450),
          scrollDelta: Offset(0, 70),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('game-brief-sheet')), findsNothing);
      expect(c.fullCount, 3363);
      expect(c.market.hasApplied, isTrue);
    },
  );
  testWidgets(
    'attack and market use one detail surface and back preserves attack evidence',
    (tester) async {
      await mount(tester);
      await tapVisible(tester, find.text('Sources & attack study'));
      expect(find.byType(GameBriefSheet), findsOneWidget);
      expect(find.byType(AttackBriefPage), findsOneWidget);
      await tester.tap(find.byTooltip('Market readout'));
      await tester.pumpAndSettle();
      expect(find.byType(GameBriefSheet), findsOneWidget);
      expect(find.byType(AttackBriefPage), findsNothing);
      await tester.tap(find.byTooltip('Back to attack brief'));
      await tester.pumpAndSettle();
      expect(find.byType(AttackBriefPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'path button and matching-game readout use the edge sheet with only inside corners rounded',
    (tester) async {
      final c = await mount(tester);
      await tapVisible(tester, find.text('Open one of these games'));
      final panel = find.byKey(const ValueKey('game-brief-sheet'));
      expect(panel, findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(find.byKey(const ValueKey('game-brief-scrim')), findsOneWidget);
      expect(tester.getRect(panel).right, 1600);
      final shape =
          (tester.widget<Material>(panel).shape! as RoundedRectangleBorder)
              .borderRadius
              .resolve(TextDirection.ltr);
      expect(shape.topRight, Radius.zero);
      expect(shape.bottomRight, Radius.zero);
      expect(shape.topLeft.x, greaterThan(0));
      expect(shape.bottomLeft.x, greaterThan(0));
      final ordinal = c.selectedOrdinal;
      await tester.tap(find.byTooltip('Market readout'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Back to simulated game'), findsOneWidget);
      await tester.tap(find.byTooltip('Back to simulated game'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('brief-path-scroll')), findsOneWidget);
      expect(c.selectedOrdinal, ordinal);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      expect(c.selectedOrdinal, ordinal);
      expect(tester.takeException(), isNull);
    },
  );
  test('checkpoint deltas use actual stored scores and coalesce regulation/final only when identical', () async {
    final b = await leadBundle();
    for (final p in b.paths) {
      final stations = availableCheckpoints(p);
      expect(
        stations.contains(4),
        p.total[3] != p.total[4] || p.margin[3] != p.margin[4],
      );
      var h = 0, a = 0;
      for (final station in stations) {
        final detail = CheckpointSummary(b, p, station);
        expect(
          detail.homeAdded,
          (station == 0 ? 0 : p.homeAt(station - 1)) - h,
        );
        expect(
          detail.awayAdded,
          (station == 0 ? 0 : p.awayAt(station - 1)) - a,
        );
        h = detail.home;
        a = detail.away;
      }
    }
  });
  testWidgets(
    'selected checkpoint has keyboard controls and closes when filtering removes its path',
    (tester) async {
      final c = await mount(tester);
      c.select(0);
      c.checkpoint(2);
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('checkpoint-detail')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('checkpoint-detail')), findsOneWidget);
      final detail = CheckpointSummary(c.bundle!, c.selected!, 2);
      expect(find.text(detail.change), findsOneWidget);
      await tester.tap(find.byTooltip('Close checkpoint detail'));
      await tester.pumpAndSettle();
      expect(c.selectedCheckpoint, isNull);
      c.checkpoint(2);
      c.market.putDraft(
        MarketClause(
          id: 'test',
          definition: MarketDefinition.forQuestion(
            c.bundle!,
            ExplorerQuestion.homeBySeven,
          )!,
        ),
      );
      c.market.apply();
      await tester.pumpAndSettle();
      expect(c.selectedOrdinal, isNull);
      expect(c.selectedCheckpoint, isNull);
      expect(
        find.text('The selected path no longer matches these conditions.'),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      expect(tester.takeException(), isNull);
    },
  );
}
