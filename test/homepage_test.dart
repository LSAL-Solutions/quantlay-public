import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/odds.dart';
import 'package:quantlay/features/homepage/home_analysis.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The quick questions ask at the game's own lines (support/game_lines_fixture.dart).
  setUpAll(rememberPulledLines);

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
  test('a pushing whole line, wrong OT, prior forecast and conditional quote are not equivalent', () async {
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
    // Each differs from the game's own line (KC −2.5, KC by 3+) in one way.
    for (final def in [
      ExplorerMarketDefinition(
        gameId: leadGameId,
        outcome: correct.outcome,
        threshold: correct.threshold,
        line: -correct.threshold,
        settlement: 'push_at_${correct.threshold}',
      ),
      ExplorerMarketDefinition(
        gameId: leadGameId,
        outcome: correct.outcome,
        threshold: correct.threshold,
        line: correct.line,
        includesOvertime: false,
      ),
      ExplorerMarketDefinition(
        gameId: leadGameId,
        outcome: correct.outcome,
        threshold: correct.threshold,
        line: correct.line,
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

}
