import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_motion.dart';
import 'package:quantlay/features/explorer/odds.dart';
import 'package:quantlay/features/homepage/home_analysis.dart';
import 'package:quantlay/features/homepage/homepage_preference.dart';
import 'package:quantlay/features/homepage/featured_game.dart';
import 'package:quantlay/features/homepage/analysis_detail.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'historical panels retain their sources and never claim input inclusion',
    () async {
      final assets = ExplorerTestAssets(), b = await leadBundle();
      final repo = HomepageRepository(assets: assets),
          stories = await repo.stories(b);
      expect(stories, hasLength(3));
      expect(stories[0].data[0].value, closeTo(86 / 354 * 100, 1e-10));
      expect(stories[0].data[1].value, closeTo(90 / 444 * 100, 1e-10));
      expect(stories[0].source, contains('2025 season'));
      expect(stories[0].detail, contains('not a predicted'));
      expect(stories[1].data.first.value, 108);
      expect(stories[1].playerIds, isNotEmpty);
      expect(stories[2].kind, AnalysisKind.unavailable);
      expect(stories[2].data, isEmpty);
      expect(await loadFeaturedGame(repo, testExplorerRepository()), isNull);
      for (final s in stories) {
        expect(s.snapshotKey, b.snapshotKey);
      }
    },
  );
  test(
    'changed source bytes and missing bindings cannot produce a story',
    () async {
      final assets = ExplorerTestAssets(), b = await leadBundle();
      final j = jsonDecode(
        utf8.decode(assets.values['assets/homepage/context.json']!),
      ) as Map<String, dynamic>;
      (j['contexts'] as List).clear();
      assets.json('assets/homepage/context.json', j);
      final repo = HomepageRepository(assets: assets);
      await expectLater(repo.stories(b), throwsFormatException);
      final digest = sha256
          .convert(assets.values['assets/homepage/context.json']!)
          .toString();
      assets.json('assets/homepage/index.json', {
        'object': 'QuantlayHomepageIndexV1',
        'path': 'context.json',
        'sha256': digest,
      });
      final items = await repo.stories(b);
      expect(items, hasLength(1));
      expect(items.single.kind, AnalysisKind.unavailable);
    },
  );
  test('percentiles use all discrete mass, not the display sample', () async {
    final b = await leadBundle(),
        a = HomeAnalysis.basics(await leadBundle()).last;
    final expanded = [
      for (final m in b.distributions[ExplorerMetric.total]!)
        for (var i = 0; i < m.count; i++) m.value,
    ];
    for (final p in [.1, .25, .5, .75, .9]) {
      expect(a.percentile(p), expanded[(p * 8192).ceil() - 1]);
    }
    expect(a.distribution.fold<int>(0, (n, m) => n + m.count), 8192);
  });
  test('row visibility is independent of hero completion and is stable during the visit', () {
    final row = HomepagePreference(seen: false, persist: false);
    expect(row.returning, isFalse);
    row.markVisible();
    expect(row.returning, isFalse);
    row.showLatest();
    expect(row.returning, isTrue);
    row.exploreBasics();
    expect(row.returning, isFalse);
    row.dispose();
  });
  test(
    'activation requires a deliberate question followed by a matching game',
    () async {
      final c = ExplorerController(repository: testExplorerRepository());
      await c.load(leadGameId);
      c.choose(ExplorerQuestion.homeBySeven);
      c.nextPath();
      c.recordOpenedPath(c.selectedOrdinal!);
      expect(c.activated, isFalse);
      expect(c.userQuestionCount, 0);
      c.choose(ExplorerQuestion.over, userInitiated: true);
      c.recordOpenedPath(
        c.bundle!.paths
            .firstWhere((p) => !c.bundle!.matches(p, c.question))
            .ordinal,
      );
      expect(c.activated, isFalse);
      c.nextPath();
      c.recordOpenedPath(c.selectedOrdinal!);
      expect(c.activated, isTrue);
      expect(c.matchingGameOpenCount, 1);
      c.dispose();
    },
  );
  test('a pushing -7, wrong OT, prior forecast and conditional quote are not equivalent', () async {
    final c = ExplorerController(repository: testExplorerRepository());
    await c.load(leadGameId);
    c.choose(ExplorerQuestion.homeBySeven);
    final correct = c.marketDefinition;
    ExplorerPrice quote(ExplorerMarketDefinition def, {String? digest}) =>
        ExplorerPrice(
          gameId: leadGameId,
          question: ExplorerQuestion.homeBySeven,
          american: 200,
          source: 'Test quote',
          quotedAt: DateTime.utc(2026, 9, 2),
          definition: def,
          forecastDigest: digest ?? c.bundle!.member.digest,
        );
    for (final def in [
      ExplorerMarketDefinition(
        gameId: leadGameId,
        outcome: correct.outcome,
        threshold: 7,
        line: -7,
        settlement: 'push_at_7',
      ),
      ExplorerMarketDefinition(
        gameId: leadGameId,
        outcome: correct.outcome,
        threshold: 7,
        line: -6.5,
        includesOvertime: false,
      ),
      ExplorerMarketDefinition(
        gameId: leadGameId,
        outcome: correct.outcome,
        threshold: 7,
        line: -6.5,
        population: 'trailing_at_half',
      ),
    ]) {
      c.acceptQuote(quote(def));
      expect(c.comparisonPrice, isNull);
    }
    c.acceptQuote(quote(correct, digest: 'old'));
    expect(c.comparisonPrice, isNull);
    c.acceptQuote(quote(correct));
    expect(c.comparisonPrice?.american, 200);
    c.choose(ExplorerQuestion.over);
    expect(c.comparisonPrice, isNull);
    c.dispose();
  });
  testWidgets(
    'one clock coordinates the explorer motion, settles, and reduced motion jumps',
    (tester) async {
      final c = ExplorerController(repository: testExplorerRepository());
      await c.load(leadGameId);
      final probe = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          home: CoordinatedExplorer(
            controller: c,
            detailOpen: false,
            child: SizedBox(key: probe),
          ),
        ),
      );
      await tester.pumpAndSettle();
      ExplorerMotion motion() => ExplorerMotion.maybeOf(probe.currentContext!)!;
      c.choose(ExplorerQuestion.homeBySeven, userInitiated: true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 140));
      expect(motion().expression, closeTo(.5, .02));
      c.choose(ExplorerQuestion.over, userInitiated: true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(motion().progress, 1);
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pump();
      c.choose(ExplorerQuestion.awayWin, userInitiated: true);
      await tester.pump();
      expect(motion().progress, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
    },
  );
  testWidgets(
    'prepared Ask Quantlay opens the exact question without a fabricated free-text answer',
    (tester) async {
      final c = ExplorerController(repository: testExplorerRepository());
      await c.load(leadGameId);
      var opened = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          home: Scaffold(
            body: AskQuantlay(
              controller: c,
              prepared: ExplorerQuestion.homeBySeven,
              initial: 'KC by 7+',
              onExplore: () => opened = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(c.activated, isFalse);
      expect(find.textContaining('2,500 of 8,192'), findsOneWidget);
      await tester.tap(find.text('See the matching games'));
      expect(opened, isTrue);
      expect(c.question, ExplorerQuestion.homeBySeven);
      expect(c.userQuestionCount, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
    },
  );
}
