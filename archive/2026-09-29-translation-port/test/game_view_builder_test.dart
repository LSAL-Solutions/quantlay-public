import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/game_view.dart';
import 'package:quantlay/features/explorer/game_view_builder.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/what_if/conditioned_view.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExplorerController c;
  late GameViewChoices choices;
  late GameView base;
  setUpAll(() async {
    c = ExplorerController(repository: testExplorerRepository());
    await c.load(leadGameId);
    await c.market.load();
    choices = GameViewChoices(c.market.population!);
    // Typed questions at thresholds the test owns, whatever lines the game's
    // quick questions ask at.
    base = GameView(
      id: 'editable',
      snapshot: ViewSnapshot.fromMember(c.bundle!.member),
      first: choices.parseQuestion('KC by 7+')!,
      second: choices.parseQuestion('total over 47.5'),
    );
  });
  tearDownAll(() => c.dispose());
  Future<void> pump(
    WidgetTester tester, {
    List<GameView> saved = const [],
    ValueChanged<GameView>? preview,
    void Function(GameView, String?)? save,
    bool sheet = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = sheet
        ? const Size(390, 844)
        : const Size(1440, 1000);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final builder = GameViewBuilder(
      initial: base,
      choices: choices,
      saved: saved,
      onPreview: preview ?? (_) {},
      onSave: save ?? (_, _) {},
      onClose: () {},
      sheet: sheet,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: sheet
              ? SizedBox(height: 460, child: builder)
              : SingleChildScrollView(child: builder),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final target = find.byKey(ValueKey(key));
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('join, slice and baseline comparison stay editable until Add', (
    tester,
  ) async {
    GameView? preview, saved;
    await pump(tester, preview: (v) => preview = v, save: (v, _) => saved = v);
    await tap(tester, 'view-token-join');
    await tap(tester, 'view-join-any');
    await tap(tester, 'view-verb-slice');
    await tap(tester, 'view-slice-quarter');
    await tap(tester, 'view-slice-q4');
    await tap(tester, 'view-verb-compare');
    await tap(tester, 'view-compare-baseline');
    expect(c.fullCount, 8192);
    expect(saved, isNull);
    await tap(tester, 'view-preview');
    expect(preview!.join, MarketJoin.any);
    expect(preview!.period, MarketPeriod.q4);
    expect(preview!.compare, GameViewCompare.baseline);
    expect(c.fullCount, 8192);
    await tap(tester, 'view-add');
    expect(saved!.toJson(), preview!.toJson());
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'option counts belong to the question; live count belongs to the sentence',
    (tester) async {
      await pump(tester);
      await tester.enterText(
        find.byKey(const ValueKey('view-search')),
        'total over 47.5',
      );
      await tester.pumpAndSettle();
      final option = find.byKey(const ValueKey('view-option-TOTAL-G'));
      expect(
        find.descendant(of: option, matching: find.text('2,398')),
        findsOneWidget,
      );
      final combined = c.market.population!.paths
          .where((p) => p.margin.last >= 7 && p.total.last > 47.5)
          .length;
      expect(combined, lessThan(2398));
      expect(find.text('${grouped(combined)} of 8,192'), findsOneWidget);
      await tap(tester, 'view-token-join');
      await tap(tester, 'view-join-any');
      await tap(tester, 'view-token-second');
      await tester.enterText(
        find.byKey(const ValueKey('view-search')),
        'total over 47.5',
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: option, matching: find.text('2,398')),
        findsOneWidget,
      );
      final either = c.market.population!.paths
          .where((p) => p.margin.last >= 7 || p.total.last > 47.5)
          .length;
      expect(find.text('${grouped(either)} of 8,192'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('seventh row requires the user to choose its replacement', (
    tester,
  ) async {
    String? replacement;
    await pump(
      tester,
      saved: [
        for (var i = 0; i < 6; i++) base.copy(id: 'saved-$i', name: 'Saved $i'),
      ],
      save: (_, id) => replacement = id,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('view-add')))
          .onPressed,
      isNull,
    );
    await tester.ensureVisible(find.text('Saved 4'));
    await tester.tap(find.text('Saved 4'));
    await tester.pumpAndSettle();
    await tap(tester, 'view-add');
    expect(replacement, 'saved-4');
  });
  testWidgets(
    'typed unsupported events cannot commit; exact zero is visible before saving',
    (tester) async {
      GameView? saved;
      await pump(tester, save: (v, _) => saved = v);
      await tap(tester, 'view-verb-ask');
      await tester.enterText(
        find.byKey(const ValueKey('view-search')),
        'inside the last two minutes',
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey('view-add')))
            .onPressed,
        isNull,
      );
      await tester.enterText(
        find.byKey(const ValueKey('view-search')),
        'KC by 999+',
      );
      await tester.pumpAndSettle();
      expect(find.text('0 of 8,192'), findsOneWidget);
      await tap(tester, 'view-add');
      expect(saved!.evaluate(c.market.population!).count, 0);
      expect(saved!.second, isNull);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('sheet keeps its live count pinned while choices scroll', (
    tester,
  ) async {
    await pump(tester, sheet: true);
    final counter = find.byKey(const ValueKey('view-live-count'));
    final before = tester.getRect(counter);
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -250),
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(counter), before);
    expect(tester.takeException(), isNull);
  });
}
