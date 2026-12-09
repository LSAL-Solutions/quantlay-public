import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/markets/market_population.dart';
import 'package:quantlay/features/review/review_data.dart';
import 'package:quantlay/features/review/review_page.dart';
import 'package:quantlay/features/review/review_preferences.dart';
import 'package:quantlay/features/review/review_repository.dart';
import 'package:quantlay/features/review/review_charts.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/layout/compact_layout.dart';
import 'package:quantlay/layout/page_format.dart';

import 'support/explorer_fixture.dart';
import 'review_test.dart' as fixture;

final player = SavedPlayerReview(
  playerId: 'fixture-player',
  name: 'Fixture Receiver',
  team: 'KC',
  metric: 'receivingYards',
  unit: 'receiving yd',
  line: 40.5,
  chance: .4,
  includesOvertime: true,
  distribution: ReviewDistribution(const [
    OutcomeMass(0, 10),
    OutcomeMass(30, 50),
    OutcomeMass(60, 30),
    OutcomeMass(100, 10),
  ], 100),
);
ObservedPlayerResult observation({
  String id = 'fixture-player',
  bool overtime = true,
  int value = 100,
}) => ObservedPlayerResult(
  playerId: id,
  team: 'KC',
  metric: 'receivingYards',
  value: value,
  source: 'Explicit test fixture',
  url: 'https://example.com/player',
  includesOvertime: overtime,
);
ReviewForecastReceipt publication(String digest) => ReviewForecastReceipt(
  id: 'fixture-players',
  digest: digest,
  gameId: leadGameId,
  event: fixture.identity(),
  publishedAt: DateTime.utc(2026, 9, 2),
  informationCutoff: DateTime.utc(2026, 9, 1),
  publicationEvidence: 'https://example.com/receipt',
  official: true,
  players: [player],
  events: const [
    SavedReviewEvent(
      id: 'total',
      label: 'Total over 47.5',
      kind: ReviewEventKind.totalOver,
      chance: .29,
      basis: 'Explicit test publication',
      line: 47.5,
      fullGameIncludingOvertime: true,
    ),
  ],
);
FinalObservation finalWith(List<ObservedPlayerResult> players) =>
    FinalObservation(
      gameId: leadGameId,
      home: 'KC',
      away: 'DEN',
      homeScore: 31,
      awayScore: 20,
      source: 'Explicit test fixture',
      url: 'https://example.com/final',
      updatedAt: fixture.kickoff.add(const Duration(hours: 4)),
      revision: 'fixture',
      identity: fixture.identity(),
      includesOvertime: true,
      players: players,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'player actuals require a unique identity and matching full-game measure',
    () async {
      final b = await leadBundle();
      CompletedReview review(List<ObservedPlayerResult> actuals) =>
          CompletedReview(
            actual: finalWith(actuals),
            bundle: b,
            receipt: publication(b.member.digest),
          );
      final settled = review([observation()]).playerSettlements.single;
      expect(settled.percentile, 1);
      expect(settled.rarity, .1);
      expect(settled.cleared, isTrue);
      expect(
        review([observation(value: 30)]).playerSettlements.single.cleared,
        isFalse,
      );
      for (final values in [
        [observation(id: 'someone-else')],
        [observation(overtime: false)],
        [observation(), observation()],
        <ObservedPlayerResult>[],
      ]) {
        expect(review(values).playerSettlements.single.actual, isNull);
      }
      expect(
        CompletedReview(actual: finalWith([observation()])).playerSettlements,
        isEmpty,
      );
      expect(player.distribution.mass.last.count, 10);
    },
  );
  test(
    'inclusive tails count the actual value and never call a tail exact',
    () {
      final d = player.distribution;
      expect(d.atOrAbove(100), 10);
      expect(d.atOrBelow(30), .6);
      expect(d.tailShare(100), .1);
      expect(d.tailShare(101), 0);
      expect(percentileLabel(.11), '11th');
      expect(percentileLabel(.21), '21st');
    },
  );
  test(
    'scope intersects an additive team union and personal choices persist',
    () async {
      final catalog = await testExplorerRepository().catalog();
      final a = catalog.first, b = catalog.last;
      final store = <String, String>{};
      final p = ReviewPreferences(
        read: (k) => store[k],
        write: (k, v) {
          store[k] = v;
          return true;
        },
      );
      p.teams.addAll([a.awayCode, b.homeCode]);
      expect(p.matches(a, null), isTrue);
      expect(p.matches(b, null), isTrue);
      p.scope = ReviewScope.saved;
      p.toggle(p.saved, a.gameId);
      expect(p.matches(a, null), isTrue);
      expect(p.matches(b, null), isFalse);
      p.toggle(p.following, b.homeCode);
      p.scope = ReviewScope.following;
      expect(p.matches(b, null), isTrue);
      final restored = ReviewPreferences(
        read: (k) => store[k],
        write: (_, _) => true,
      );
      expect(restored.saved, {a.gameId});
      expect(restored.following, {b.homeCode});
    },
  );
  test(
    'shared result typography is symmetric, bounded and neutral without rank',
    () {
      final type = QuantlayTheme.light.extension<QuantlayTypeTokens>()!;
      List<double> axes(double? p) =>
          type.settlement(p).fontVariations!.map((v) => v.value).toList();
      expect(axes(.5), [400, 96]);
      expect(axes(.3), [560, 103]);
      expect(axes(.15), [680, 108]);
      expect(axes(.05), [760, 112]);
      expect(axes(.95), [760, 112]);
      expect(axes(null), [400, 100]);
      expect(type.data.fontVariations, isNull);
    },
  );
  test(
    'a saved population\'s reference lines settle each player from its own values',
    () async {
      final repo = testExplorerRepository();
      final bundle = await repo.load('2026_01_ARI_LAC');
      final population = await MarketPopulationRepository(
        assets: repo.assets,
      ).load(bundle);
      final lines = ReviewRepository.playerLines(population);
      // Yards and catches only: the scorer indicator follows no box score.
      expect(lines.map((l) => l.metric).toSet(), {
        'passingYards',
        'rushingYards',
        'receivingYards',
        'receptions',
      });
      final mcbride = lines.singleWhere(
        (l) => l.playerId == '00-0037744' && l.metric == 'receivingYards',
      );
      expect(mcbride.team, 'ARI');
      expect(mcbride.line, 57);
      expect(mcbride.distribution.population, bundle.populationCount);
      expect(mcbride.chance, closeTo(.432, .001));
      final settled = PlayerSettlement(
        mcbride,
        const ObservedPlayerResult(
          playerId: '00-0037744',
          team: 'ARI',
          metric: 'receivingYards',
          value: 95,
          source: 'ESPN',
          url: 'https://www.espn.com/nfl/game/_/gameId/401872926',
          includesOvertime: true,
        ),
      );
      expect(settled.cleared, isTrue);
      expect(percentileLabel(settled.percentile!), '80th');
    },
  );
  for (final width in [1440.0, 390.0, 320.0]) {
    testWidgets(
      'populated settlement treatment fits $width with real controls',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 1000);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final b = await leadBundle();
        final repo = ReviewRepository(
          explorer: testExplorerRepository(),
          receipts: [publication(b.member.digest)],
          read: (_) => null,
          write: (_, _) => true,
        );
        // The feed's week entry names the game settled: What happened's
        // one source for its state.
        final feed = fixture.feedWith(leadGameId, 'settled');
        addTearDown(feed.dispose);
        await fixture.pumpReviewPage(
          tester,
          MaterialApp(
            theme: width == 390 ? QuantlayTheme.dark : QuantlayTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: true,
                textScaler: TextScaler.linear(width == 320 ? 2 : 1),
              ),
              child: child!,
            ),
            home: QuantlayLiveScope(
              repository: feed,
              child: ReviewPage(
                repository: repo,
                actuals: [
                  finalWith([observation()]),
                ],
                initialGameId: leadGameId,
              ),
            ),
          ),
        );
        // Compact: the masthead is the title row; its score and status
        // controls follow the reshaped settlement card.
        final compact = width < 768;
        final header = find.byType(
          compact ? QCompactPageHeader : QPageMasthead,
        );
        expect(header, findsOneWidget);
        expect(
          find.byType(compact ? QPageMasthead : QCompactPageHeader),
          findsNothing,
        );
        expect(
          find.descendant(of: header, matching: find.text('What happened')),
          findsOneWidget,
        );
        // The kicker is the week's (its control when the season has more
        // than one); the game's state is the chip's.
        expect(
          find.descendant(of: header, matching: find.text('WEEK 1 · 2026')),
          findsOneWidget,
        );
        if (compact) {
          expect(find.text('DEN 20 · KC 31'), findsOneWidget);
          // Settled: one chip in the same place on every card, naming the
          // tier — the opening card, the controls, the range and the
          // evidence card.
          expect(find.text('VERIFIED'), findsNWidgets(4));
          expect(find.text('SETTLED'), findsNothing);
          expect(find.text('FINAL RECORDED'), findsNothing);
          expect(find.byKey(const ValueKey('compact-hero')), findsOneWidget);
          // The opening card's action names the card it opens.
          expect(
            find.widgetWithText(FilledButton, 'What resolved'),
            findsOneWidget,
          );
        } else {
          expect(
            find.descendant(of: header, matching: find.text('DEN 20 · KC 31')),
            findsOneWidget,
          );
          expect(
            find.descendant(of: header, matching: find.text('VERIFIED')),
            findsOneWidget,
          );
          expect(find.text('FINAL RECORDED'), findsNothing);
        }
        expect(find.byType(PlayerSettlementRange), findsOneWidget);
        expect(find.text('Fixture Receiver'), findsOneWidget);
        expect(find.text('HAPPENED'), findsOneWidget);
        expect(find.text('100th'), findsOneWidget);
        expect(tester.takeException(), isNull);
        final saved = find.text('Save this game');
        await tester.ensureVisible(saved);
        await tester.pumpAndSettle();
        await tester.tap(saved);
        await tester.pumpAndSettle();
        final scope = find.byKey(const ValueKey('review-scope:saved'));
        await tester.ensureVisible(scope);
        await tester.pumpAndSettle();
        await tester.tap(scope);
        await tester.pumpAndSettle();
        expect(find.text('Saved by me · 1'), findsOneWidget);
        expect(find.byType(PlayerSettlementRange), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
