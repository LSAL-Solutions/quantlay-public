import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/homepage/home_analysis.dart';
import 'package:quantlay/features/workspace/analyst_controller.dart';
import 'package:quantlay/features/workspace/attack_brief.dart';
import 'package:quantlay/features/workspace/attack_matchup_panel.dart';
import 'package:quantlay/features/workspace/attack_evidence.dart';
import 'package:quantlay/features/workspace/passing_sample.dart';
import 'package:quantlay/features/workspace/workspace_data.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';

Future<WorkspaceFacts> factsFor([String id = leadGameId]) async {
  final repo = testExplorerRepository();
  return (await WorkspaceFacts.load(
    HomepageRepository(assets: repo.assets),
    await repo.load(id),
  ))!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'all saved attack cohorts conserve counts and retain source identities',
    () async {
      final repo = testExplorerRepository();
      for (final member in await repo.catalog()) {
        final b = await repo.load(member.gameId);
        final facts = (await WorkspaceFacts.load(
          HomepageRepository(assets: repo.assets),
          b,
        ))!;
        expect(facts.passingSource['sha256'], hasLength(64));
        for (final t in [facts.home, facts.away]) {
          expect(
            t.rushing.lanes.fold<int>(0, (n, v) => n + v.count),
            t.rushing.n,
          );
          for (final sample in [t.passing!, t.opponentPassing!]) {
            expect(
              sample.counts.values.fold<int>(0, (n, v) => n + v),
              sample.n,
            );
            expect(sample.n + sample.unassigned, sample.attempts);
            expect(
              sample.attempts + sample.sacks + sample.scrambles,
              sample.dropbacks,
            );
          }
        }
      }
      final facts = await factsFor();
      expect(facts.away.passing!.counts, {
        'behind': 135,
        'short': 320,
        'intermediate': 108,
        'deep': 79,
        'unknown': 0,
      });
      expect(facts.away.passing!.n, 642);
      expect(facts.away.passing!.unassigned, 36);
      expect(facts.home.rushing.middle!.quantiles, [0, 1, 3, 5, 7.5]);
      expect(
        facts.away.passing!.n,
        isNot(647),
        reason: 'Route-charted rows are not the targeted-throw cohort.',
      );
    },
  );
  test('malformed passing cohorts and quantile intervals fail closed', () {
    final j =
        jsonDecode(
              File('assets/homepage/passing.json').readAsStringSync(),
            )['teams']['DEN']['offense']
            as Map;
    expect(() => PassingSample({...j, 'n': 640}), throwsFormatException);
    expect(
      () => PassingSample({...j, 'unassigned': -1}),
      throwsFormatException,
    );
    expect(() => PassingSample({...j, 'dropbacks': 0}), throwsFormatException);
    expect(
      () => RushLane({
        'channel': 'MID',
        'count': 20,
        'medianYards': 3,
        'quantiles': [0, 2, 4, 1, 8],
      }),
      throwsFormatException,
    );
  });
  test(
    'all tones share identical findings, evidence IDs, and chart arrays',
    () async {
      final f = await factsFor();
      final e = AttackEvidence(
        facts: f,
        team: f.away,
        chapter: AttackChapter.pass,
        selection: 'deep',
      );
      for (final tone in BriefTone.values) {
        final next = e.withTone(tone);
        expect(next.finding, e.finding);
        expect(next.resultId, e.resultId);
        expect(next.team.passing, same(e.team.passing));
        expect(next.snapshotKey, e.snapshotKey);
        expect(next.sourceDetails, contains(f.passingSource['sha256']));
      }
      expect(() => e.select(AttackChapter.run, 'deep'), throwsFormatException);
      final other = await factsFor('2026_01_NE_SEA');
      expect(
        () => AttackEvidence(facts: f, team: other.home),
        throwsFormatException,
      );
    },
  );
  test('Ask carries attack selection into the same thread; new games reject stale evidence', () async {
    final c = ExplorerController(repository: testExplorerRepository());
    await c.load(leadGameId);
    final analyst = WorkspaceAnalyst(c);
    await analyst.submit('Explain this matchup');
    final f = analyst.facts!;
    final e = AttackEvidence(
      facts: f,
      team: f.away,
      chapter: AttackChapter.pass,
      selection: 'deep',
    );
    final q = c.question;
    analyst.draft.text = 'My unfinished question';
    expect(analyst.selectAttack(e), isTrue);
    expect(analyst.draft.text, 'My unfinished question');
    await analyst.submit('Explain this attack');
    expect(analyst.history, hasLength(2));
    expect(analyst.answer!.resultId, e.resultId);
    expect(analyst.answer!.attack!.selection, 'deep');
    expect(analyst.answer!.conclusion, contains('79/642'));
    expect(c.question, q);
    analyst.pin(analyst.answer!);
    await c.load('2026_01_NE_SEA');
    expect(analyst.selectedAttack, isNull);
    expect(analyst.selectAttack(e), isFalse);
    expect(analyst.pinned.single.attack!.snapshotKey, e.snapshotKey);
    analyst.dispose();
    c.dispose();
  });
  testWidgets(
    'attack controls remain readable at phone width and 200 percent text',
    (tester) async {
      tester.view.physicalSize = const Size(360, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final f = await factsFor();
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 844),
              textScaler: TextScaler.linear(2),
            ),
            child: Scaffold(
              body: SingleChildScrollView(
                child: AttackMatchupPanel(facts: f, onExplore: (_) {}),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byTooltip('Zones'));
      await tester.tap(find.byTooltip('Zones'));
      await tester.pumpAndSettle();
      // Zones is the saved world's field, reachable to its source at this
      // width and text size.
      await tester.ensureVisible(find.text('World mechanics & source'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
  for (final width in [390.0, 1440.0]) {
    testWidgets(
      'brief at $width supports chapters, tone, exact data and Ask context',
      (tester) async {
        tester.view.physicalSize = Size(width, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final f = await factsFor();
        final e = AttackEvidence(facts: f, team: f.away);
        AttackBriefResult? result;
        await tester.pumpWidget(
          MaterialApp(
            theme: QuantlayTheme.light,
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    result = await Navigator.push(
                      context,
                      quantlayRoute<AttackBriefResult>(
                        context,
                        pattern: QuantlayTransition.detail,
                        builder: (_) => AttackBriefPage(
                          evidence: e,
                          question: ExplorerQuestion.over,
                        ),
                      ),
                    );
                  },
                  child: const Text('Open attack'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open attack'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Studio'));
        await tester.pumpAndSettle();
        expect(
          find.text('The picture starts with where the ball goes.'),
          findsOneWidget,
        );
        await tester.tap(find.widgetWithText(TextButton, 'Pass'));
        await tester.pumpAndSettle();
        final deep = find.textContaining('Deep · 79');
        await tester.ensureVisible(deep);
        await tester.tap(deep);
        await tester.pumpAndSettle();
        expect(find.textContaining('79/642'), findsWidgets);
        final data = find.text('Exact chart data');
        await tester.ensureVisible(data);
        await tester.tap(data);
        await tester.pumpAndSettle();
        expect(find.textContaining('746 dropbacks'), findsOneWidget);
        final ask = find.text('Ask about this');
        await tester.ensureVisible(ask);
        await tester.tap(ask);
        await tester.pumpAndSettle();
        expect(result!.ask!.selection, 'deep');
        expect(result!.ask!.tone, BriefTone.studio);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
