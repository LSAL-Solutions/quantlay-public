import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_repository.dart';
import 'package:quantlay/features/homepage/home_analysis.dart';
import 'package:quantlay/features/highlights/highlight_cards.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<HomeAnalysis> entries;
  late ExplorerTestAssets assets;
  late List<ExplorerBundle> bundles;
  setUpAll(() async {
    // Each example asks at its game's own lines: ARI at LAC's spread is
    // DraftKings' LAC −8.5, so the margin card asks LAC by 9 or more.
    rememberPulledLines();
    for (final font in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(font.$1)..addFont(rootBundle.load(font.$2))).load();
    }
    assets = ExplorerTestAssets();
    final repository = ExplorerRepository(assets: assets);
    final catalog = await repository.catalog();
    bundles = await Future.wait([
      repository.load(leadGameId),
      ...catalog.take(3).map((m) => repository.load(m.gameId)),
    ]);
    entries = await HomepageRepository(assets: assets).exploreExamples(bundles);
  });

  Future<List<String>> mount(
    WidgetTester tester, {
    double width = 1100,
    double scale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 1000);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: TextScaler.linear(scale),
          ),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: QuantlayHighlights(
              items: entries,
              onOpen: (a) => opened.add(a.id),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return opened;
  }

  test(
    'examples keep their own catalog snapshots and complete saved counts',
    () {
      expect(entries, hasLength(5));
      expect(
        entries.every((a) => a.bundle.member.gameId != leadGameId),
        isTrue,
      );
      expect(entries.take(3).map((a) => a.snapshotKey).toSet(), hasLength(3));
      final question = entries.first;
      expect(
        question.distribution.fold<int>(0, (n, m) => n + m.count),
        question.forecast.populationCount,
      );
      expect(entries[1].kind, AnalysisKind.workload);
      expect(entries[1].source, contains('2025 season'));
      expect(entries[1].sourceDigest, isNotNull);
      expect(entries[2].metric, ExplorerMetric.total);
      expect(entries.any((a) => a.kind == AnalysisKind.unavailable), isFalse);
    },
  );

  testWidgets('three app entry points open from the whole card', (
    tester,
  ) async {
    final opened = await mount(tester);
    expect(find.text('Explore Quantlay'), findsOneWidget);
    expect(find.text('Show more'), findsOneWidget);
    expect(find.text('Could a team win by 9 or more?'), findsOneWidget);
    expect(find.text('Who drew the targets?'), findsOneWidget);
    expect(find.text('What if scoring takes off?'), findsOneWidget);
    expect(find.text('Explore the basics'), findsNothing);
    for (final item in entries.take(3)) {
      final card = find.byKey(ValueKey('highlight-${item.id}'));
      await tester.ensureVisible(card);
      await tester.pumpAndSettle();
      final box = tester.getRect(card);
      await tester.tapAt(box.topLeft + const Offset(8, 8));
      await tester.pumpAndSettle();
    }
    expect(opened, entries.take(3).map((a) => a.id).toList());
    expect(tester.takeException(), isNull);
  });

  testWidgets('show more expands inline and preserves the first three cards', (
    tester,
  ) async {
    await mount(tester);
    final first = find.byKey(ValueKey('highlight-${entries.first.id}'));
    final before = tester.getRect(first);
    await tester.tap(find.text('Show more'));
    await tester.pumpAndSettle();
    expect(tester.getRect(first), before);
    expect(find.text('Where does a team run?'), findsOneWidget);
    expect(find.text('How wide is the scoring range?'), findsOneWidget);
    await tester.tap(find.text('Show less'));
    await tester.pumpAndSettle();
    expect(find.text('Where does a team run?'), findsNothing);
    expect(tester.getRect(first), before);
  });

  testWidgets('keyboard can open a card without targeting its text', (
    tester,
  ) async {
    final opened = await mount(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(opened, [entries.first.id]);
  });

  for (final (width, scale) in [(390.0, 1.0), (800.0, 1.0), (1100.0, 2.0)]) {
    testWidgets('entry cards reflow at $width / $scale without clipped data', (
      tester,
    ) async {
      await mount(tester, width: width, scale: scale);
      final first = tester.getRect(
        find.byKey(ValueKey('highlight-${entries.first.id}')),
      );
      final second = tester.getRect(
        find.byKey(ValueKey('highlight-${entries[1].id}')),
      );
      if (width / scale < 560) {
        expect(second.top, greaterThan(first.bottom));
      } else {
        expect(second.top, first.top);
        final third = tester.getRect(
          find.byKey(ValueKey('highlight-${entries[2].id}')),
        );
        expect(third.width, closeTo(width - 40, .01));
      }
      await tester.tap(find.text('Show more'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  test('an example without a spread line offers no margin card', () async {
    GameLines.forget();
    addTearDown(rememberPulledLines);
    final withdrawn = await HomepageRepository(
      assets: assets,
    ).exploreExamples(bundles);
    expect(
      withdrawn.any((a) => a.question == ExplorerQuestion.homeBySeven),
      isFalse,
    );
    // The total still asks at the forecast's own saved line.
    expect(
      withdrawn.where((a) => a.question == ExplorerQuestion.over),
      hasLength(1),
    );
    expect(withdrawn, hasLength(entries.length - 1));
  });
}
