import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/game_outcome_explorer.dart';
import 'package:quantlay/features/homepage/featured_game_hero.dart';
import 'package:quantlay/features/homepage/slate_schedule.dart';
import 'package:quantlay/features/live/live_game_mock.dart';
import 'package:quantlay/features/live/live_game_read.dart';
import 'package:quantlay/features/markets/game_market_carousel.dart';
import 'package:quantlay/features/published_week/game_card_read.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/chart_card.dart';

import 'partial_card_delivery_test.dart' show PartialDeliveryFixture;
import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The quick questions ask at the game's own lines (support/game_lines_fixture.dart).
  setUpAll(rememberPulledLines);
  for (final partial in [false, true]) {
    for (final width in [1440.0, 390.0]) {
      testWidgets(
        '${partial ? 'published' : 'uniform'} Games keeps its frame through live state at $width',
        (tester) async {
          // A game in play breathes without end; these tests read frames and
          // states, so they settle with the reader's reduced motion.
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(disableAnimations: true);
          addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
          );
          tester.view.physicalSize = Size(width, 1600);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final prior = weekStateOverride.value;
          weekStateOverride.choose(WeekPageState.ahead);
          addTearDown(() => weekStateOverride.choose(prior));
          final c = ExplorerController(repository: testExplorerRepository());
          addTearDown(c.dispose);
          if (partial) {
            final fixture = PartialDeliveryFixture();
            c.registerDeliveries({
              '2026_03_LA_DEN': fixture.entry('ready', 2),
            }, fixture.read);
            await c.load('2026_03_LA_DEN');
          } else {
            await c.load(leadGameId);
            await c.market.load();
          }
          final identity = c.cardIdentity!;
          final baseline = GameCardRead(identity);
          final bounds = {
            for (final q in ExplorerQuestion.values) q: baseline.percent(q),
          };
          await tester.pumpWidget(
            MaterialApp(
              theme: QuantlayTheme.light,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: ListenableBuilder(
                    listenable: Listenable.merge([c, weekStateOverride]),
                    builder: (context, _) => QChartCard(
                      child: GameOutcomeExplorer(
                        controller: c,
                        onOpenPath: () {},
                        liveRead: liveGameReadForState(
                          c.cardIdentity,
                          ExplorerQuestion.homeBySeven,
                          weekStateOverride.value,
                          null,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final frame = find.byKey(const ValueKey('game-three-zone-explorer'));
          final plot = find.byKey(const ValueKey('game-outcome-plot'));
          final rail = find.byKey(const ValueKey('game-question-rail'));
          expect(frame, findsOneWidget);
          final plotRect = tester.getRect(plot);
          final railRect = width > 1000 ? tester.getRect(rail) : null;
          if (railRect != null) {
            expect(plotRect.right, lessThan(railRect.left));
            expect(plotRect.top, greaterThanOrEqualTo(railRect.top));
          }
          final chartElement = tester.element(find.byType(GameOutcomeExplorer));
          for (final state in [
            WeekPageState.inPlay,
            WeekPageState.ahead,
            WeekPageState.inPlay,
            WeekPageState.settled,
          ]) {
            weekStateOverride.choose(state);
            await tester.pumpAndSettle();
            expect(
              tester.element(find.byType(GameOutcomeExplorer)),
              same(chartElement),
            );
            expect(tester.getRect(plot), plotRect);
            if (railRect != null) expect(tester.getRect(rail), railRect);
            expect(find.byType(LiveGameCard), findsNothing);
            expect(find.byType(FeaturedOutcomeField), findsNothing);
            expect(
              find.byType(LiveGameRailReadout),
              state == WeekPageState.inPlay ? findsOneWidget : findsNothing,
            );
            expect(c.cardIdentity, same(identity));
            expect({
              for (final q in ExplorerQuestion.values)
                q: GameCardRead(c.cardIdentity!).percent(q),
            }, bounds);
            expect(find.byType(GameMarketCarousel), findsOneWidget);
            expect(tester.takeException(), isNull);
          }
          if (partial) {
            c.choose(ExplorerQuestion.homeWin);
            await tester.pumpAndSettle();
            expect(find.text(bounds[ExplorerQuestion.homeWin]!), findsWidgets);
            expect(c.bundle, isNull);
          }
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }
  test(
    'moving the question preserves live support and does not rewrite All games',
    () async {
      final b = await leadBundle();
      final state = mockedLiveRead(
        b,
        ExplorerQuestion.homeBySeven,
        LiveMockState.kernel,
      );
      for (final q in ExplorerQuestion.values) {
        final read = state.forQuestion(q);
        expect(read.question, q);
        expect(read.support, same(state.support));
        expect(read.game, same(state.game));
        expect(read.savedPercent, GameCardRead(b).percent(q));
      }
    },
  );
}
