import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/homepage/featured_game_hero.dart';
import 'package:quantlay/features/homepage/slate_schedule.dart';
import 'package:quantlay/features/live/live_game_mock.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/live/live_game_read.dart';
import 'package:quantlay/theme.dart';

import 'partial_card_delivery_test.dart' show PartialDeliveryFixture;
import 'partial_card_summary_test.dart' show rememberFixtureLines;
import 'live_feed_test.dart' as source show envelope;
import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The summary asks the spread at a book's DEN −6.5: DEN by 7 or more.
  setUpAll(rememberFixtureLines);
  testWidgets(
    'one week menu drives the current card and removes the separate game state',
    (tester) async {
      // A game in play breathes without end; these tests read frames and
      // states, so they settle with the reader's reduced motion.
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      tester.view.physicalSize = const Size(1440, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final prior = weekStateOverride.value;
      weekStateOverride.choose(WeekPageState.ahead);
      addTearDown(() => weekStateOverride.choose(prior));
      final fixture = PartialDeliveryFixture();
      final controller = ExplorerController(
        repository: testExplorerRepository(),
      );
      addTearDown(controller.dispose);
      controller.registerDeliveries({
        '2026_03_LA_DEN': fixture.entry('ready', 2),
      }, fixture.read);
      await controller.load('2026_03_LA_DEN');
      final saved = controller.partialSummary!;
      await tester.pumpWidget(
        QuantlayThemeMode(
          appearance: QuantlayAppearance.light,
          onChanged: (_) {},
          child: MaterialApp(
            theme: QuantlayTheme.light,
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    const QuantlayThemeMenu(),
                    FeaturedGameHero(
                      controller: controller,
                      onExplore: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final before = tester.getRect(
        find.byKey(const ValueKey('featured-game-hero')),
      );
      for (final state in [
        WeekPageState.inPlay,
        WeekPageState.ahead,
        WeekPageState.settled,
        WeekPageState.nextWeekUp,
        null,
      ]) {
        await tester.tap(find.byTooltip('Appearance'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Dev · Game:'), findsNothing);
        final item = find.byKey(ValueKey('dev-week-${state?.name ?? 'live'}'));
        await tester.ensureVisible(item);
        await tester.tap(item);
        await tester.pumpAndSettle();
        expect(weekStateOverride.value, state);
        if (state == WeekPageState.inPlay) {
          expect(find.byType(LiveGameCard), findsOneWidget);
          final read = tester
              .widget<LiveGameCard>(find.byType(LiveGameCard))
              .read;
          expect(read.mock, isTrue);
          expect(read.live, isTrue);
          expect(read.scoreboard, contains('Q3'));
          expect(read.bundle.member.gameId, saved.member.gameId);
          expect(read.savedTotal, saved.populationCount);
          expect(read.savedShare, isNull);
          expect(read.savedPercent, saved.interval(read.question));
          expect(read.threshold, 7);
        } else {
          expect(find.byType(LiveGameCard), findsNothing);
          expect(
            tester.getRect(find.byKey(const ValueKey('featured-game-hero'))),
            before,
          );
        }
        expect(identical(controller.partialSummary, saved), isTrue);
        expect(controller.bundle, isNull);
        expect(tester.takeException(), isNull);
      }
      final kickoff = mockedLiveRead(
        saved,
        controller.question,
        LiveMockState.pregame,
      );
      expect(kickoff.livePercent, saved.interval(kickoff.question));
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'published partial card follows the real score state without inventing live probability',
    (tester) async {
      // A game in play breathes without end; these tests read frames and
      // states, so they settle with the reader's reduced motion.
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      tester.view.physicalSize = const Size(1440, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final prior = weekStateOverride.value;
      weekStateOverride.choose(null);
      addTearDown(() => weekStateOverride.choose(prior));
      final fixture = PartialDeliveryFixture();
      final controller = ExplorerController(
        repository: testExplorerRepository(),
      );
      addTearDown(controller.dispose);
      controller.registerDeliveries({
        '2026_03_LA_DEN': fixture.entry('ready', 2),
      }, fixture.read);
      await controller.load('2026_03_LA_DEN');
      final saved = controller.partialSummary!;
      final feed = LiveFeedRepository(
        clock: () => DateTime.utc(2026, 9, 18, 12),
      );
      addTearDown(feed.dispose);
      Map<String, Object?> score(String phase) => {
        'gameId': '2026_03_LA_DEN',
        'season': 2026,
        'away': 'LA',
        'home': 'DEN',
        'awayScore': 17,
        'homeScore': 24,
        'phase': phase,
        'status': 'Q3 · 6:14',
        'source': 'Fixture scores',
        'url': 'https://example.org/game',
        'updatedAt': '2026-09-18T12:00:00Z',
        'resultDetails': {
          'periods': [
            {'number': 1, 'home': 7, 'away': 7, 'complete': true},
            {'number': 2, 'home': 10, 'away': 3, 'complete': true},
          ],
        },
      };
      feed.accept(source.envelope(scores: [score('pregame')]));
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: QuantlayLiveScope(
            repository: feed,
            child: Scaffold(
              body: SingleChildScrollView(
                child: FeaturedGameHero(
                  controller: controller,
                  onExplore: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LiveGameCard), findsNothing);
      feed.accept(source.envelope(scores: [score('live')]));
      await tester.pumpAndSettle();
      expect(find.byType(LiveGameCard), findsOneWidget);
      final read = tester.widget<LiveGameCard>(find.byType(LiveGameCard)).read;
      expect(read.mock, isFalse);
      expect(read.scoreboard, 'LA 17 · DEN 24  Q3 · 6:14');
      expect(read.savedPercent, saved.interval(read.question));
      expect(read.savedTotal, saved.populationCount);
      expect(read.completed, 1);
      expect(read.game.margin.take(2), [0, 7]);
      expect(read.liveShare, isNull);
      expect(read.livePercent, '—');
      expect(identical(controller.partialSummary, saved), isTrue);
      expect(controller.bundle, isNull);
      for (final state in [
        WeekPageState.ahead,
        WeekPageState.settled,
        WeekPageState.nextWeekUp,
      ]) {
        weekStateOverride.choose(state);
        await tester.pumpAndSettle();
        expect(find.byType(LiveGameCard), findsNothing);
      }
      weekStateOverride.choose(WeekPageState.inPlay);
      await tester.pumpAndSettle();
      expect(
        tester.widget<LiveGameCard>(find.byType(LiveGameCard)).read.mock,
        isTrue,
      );
      weekStateOverride.choose(null);
      await tester.pumpAndSettle();
      expect(
        tester.widget<LiveGameCard>(find.byType(LiveGameCard)).read.mock,
        isFalse,
      );
      feed.accept(source.envelope(scores: [score('finalScore')]));
      await tester.pumpAndSettle();
      expect(find.byType(LiveGameCard), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
