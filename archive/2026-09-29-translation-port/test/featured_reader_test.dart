import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/venue/open_meteo.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_card.dart';
import 'package:quantlay/features/explorer/outcome_distribution.dart';
import 'package:quantlay/features/homepage/featured_game_hero.dart';
import 'package:quantlay/features/homepage/featured_game_header.dart';
import 'package:quantlay/features/homepage/featured_score_range.dart';
import 'package:quantlay/features/homepage/returning_home.dart';
import 'package:quantlay/features/walkthrough/reading_topics.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

void main() {
  late OpenMeteo original;
  setUp(() {
    original = OpenMeteo.shared;
    OpenMeteo.shared = OpenMeteo(
      clock: () => DateTime.utc(2026, 9, 20),
      client: MockClient(
        (_) async => http.Response(
          File('test/fixtures/open_meteo_kickoff.json').readAsStringSync(),
          200,
        ),
      ),
    );
  });
  tearDown(() => OpenMeteo.shared = original);
  setUpAll(() async {
    // The quick questions ask at the game's own lines: the saved 42.5 total
    // and DraftKings' KC −2.5.
    rememberPulledLines();
    for (final f in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('Newsreader', 'assets/fonts/Newsreader.ttf'),
      ('QuantlayMono', 'assets/fonts/IBMPlexMono-Regular.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(f.$1)..addFont(rootBundle.load(f.$2))).load();
    }
  });
  for (final (width, height, scale) in [
    (1512.0, 860.0, 1.0),
    (1440.0, 800.0, 1.0),
    (1280.0, 720.0, 1.0),
    (1440.0, 1100.0, 1.0),
    (1280.0, 800.0, 1.0),
    (1182.0, 1100.0, 1.0),
    (1032.0, 1376.0, 1.0),
    (834.0, 1100.0, 1.0),
    (390.0, 844.0, 1.0),
    (320.0, 740.0, 1.0),
    (834.0, 390.0, 1.0),
    (1440.0, 1100.0, 2.0),
  ]) {
    testWidgets(
      'featured hero and linked selection at $width × $height / $scale',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, height);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final feed = LiveFeedRepository(clock: () => DateTime.utc(2026, 9, 20));
        addTearDown(feed.dispose);
        feed.accept({
          'object': 'QuantlayLiveFeedV1',
          'lastSuccessAt': '2026-09-20T00:00:00Z',
          'freshForSeconds': 120,
          'healthy': true,
          'reports': [],
          'prices': [],
          'scores': [
            {
              'gameId': leadGameId,
              'season': 2026,
              'away': 'DEN',
              'home': 'KC',
              'awayScore': null,
              'homeScore': null,
              'phase': 'pregame',
              'status': 'Scheduled',
              'source': 'Test schedule',
              'url': 'https://example.com/schedule',
              'updatedAt': '2026-09-20T00:00:00Z',
              'resultDetails': {
                'season': 2026,
                'week': 1,
                'away': 'DEN',
                'home': 'KC',
                'kickoff': '2026-09-15T00:15:00Z',
              },
            },
          ],
        });
        final controller = ExplorerController(
          repository: testExplorerRepository(),
        );
        await controller.load(leadGameId);
        controller.choose(ExplorerQuestion.homeBySeven, userInitiated: true);
        final b = controller.bundle!, snapshot = b.snapshotKey;
        await tester.pumpWidget(
          MaterialApp(
            theme: width == 1182 ? QuantlayTheme.dark : QuantlayTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                // Layout and interaction checks hold ambient weather still.
                // Playback and motion have dedicated tests.
                disableAnimations: true,
                textScaler: TextScaler.linear(scale),
              ),
              child: QuantlayLiveScope(repository: feed, child: child!),
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ExplorerLeadCard(
                  controller: controller,
                  active: false,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Game of the week'), findsOneWidget);
        final compact = width < 768;
        // The forecast covers the game, so its window is never named: the
        // one conditions line, on the header or the phone's band, says
        // whether the weather holds.
        expect(find.textContaining('First 4h'), findsNothing);
        expect(
          find.textContaining(
            RegExp('clear throughout', caseSensitive: false),
          ),
          findsOneWidget,
        );
        expect(find.text('QUANTLAY’S VIEW'), findsOneWidget);
        expect(
          find.text('About 8 in 10 simulated games finish in this range.'),
          findsNothing,
        );
        expect(
          find.byTooltip('About 8 in 10 simulated games finish in this range.'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('featured-win-finding')),
          findsNothing,
        );
        expect(
          find.text('approximately, in the saved simulations'),
          findsNothing,
        );
        expect(
          find.text('ARROWHEAD STADIUM'),
          compact ? findsNothing : findsOneWidget,
        );
        final hero = find.byKey(const ValueKey('featured-game-hero'));
        final frame = tester.getRect(hero);
        final actions = find.byKey(const ValueKey('featured-actions'));
        final actionsRect = tester.getRect(actions);
        final away = tester.getRect(
          find.byKey(const ValueKey('game-scene-team-DEN')),
        );
        final home = tester.getRect(
          find.byKey(const ValueKey('game-scene-team-KC')),
        );
        if (compact) {
          final card = tester.getRect(find.byKey(const ValueKey('compact-hero')));
          final band = tester.getRect(
            find.byKey(const ValueKey('compact-scene-band')),
          );
          expect(band.top, closeTo(card.top, .5));
          expect(band.height, closeTo(132, .01));
          expect(find.byKey(const ValueKey('game-scene-stadium')), findsNothing);
          expect(away.left, lessThan(home.left));
          expect(
            find.descendant(
              of: find.byType(CompactGameSceneBand),
              matching: find.byType(Image),
            ),
            findsNWidgets(2),
            reason: 'Both team crests stay on the scene band',
          );
          expect(frame.top, greaterThan(card.bottom));
          // The scene's help is the site's reading help: the sky's guide.
          await tester.tap(
            find.descendant(
              of: find.byType(CompactGameSceneBand),
              matching: find.byIcon(Icons.info_outline),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('compact-guide-sheet')),
            findsOneWidget,
          );
          expect(find.text(ReadingTopics.skyBand.title), findsOneWidget);
          await tester.tapAt(const Offset(8, 8));
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('compact-guide-sheet')), findsNothing);
        } else {
          final place = tester.getRect(
            find.byKey(const ValueKey('game-scene-stadium')),
          );
          if (frame.width / scale >= 650) {
            expect(place.left, greaterThan(away.right));
            expect(place.right, lessThan(home.left));
            expect(place.top, lessThan(away.bottom));
          } else {
            expect(place.top, greaterThanOrEqualTo(away.bottom));
            expect(place.top, greaterThanOrEqualTo(home.bottom));
          }
          expect(
            find.descendant(
              of: find.byType(FeaturedGameHeader),
              matching: find.byType(Image),
            ),
            findsNWidgets(2),
            reason: 'Both team crests stay in the weather header',
          );
        }
        final available = width - (width < 648 ? 48 : 96);
        final sidebar = available / scale >= 1120;
        expect(
          frame.width,
          closeTo(
            sidebar
                ? (available -
                          const QuantlaySpacing().horizontal(QSpace.roomy)) *
                      2 /
                      3
                : available,
            .01,
          ),
        );
        expect(frame.contains(actionsRect.topLeft), isTrue);
        expect(frame.contains(actionsRect.bottomRight), isTrue);
        // The answer now sits beside the paths (above them on narrow screens).
        // Keep the footer inside the naturally scrolling card rather than
        // compressing this reading to an old fixed-height overlay budget.
        expect(find.byType(FeaturedOutcomeField), findsOneWidget);
        expect(find.byType(OutcomeDistribution), findsOneWidget);
        final observation = tester.getRect(
          find.byKey(const ValueKey('featured-observation')),
        );
        final support = tester.getRect(
          find.byKey(const ValueKey('featured-supporting')),
        );
        if (sidebar) {
          expect(observation.top, frame.top);
          expect(observation.left, greaterThan(frame.right));
          expect(support.left, observation.left);
          expect(support.top, greaterThan(observation.bottom));
          expect(find.text('WHAT TO WATCH'), findsOneWidget);
          expect(find.textContaining('In this saved forecast'), findsOneWidget);
          expect(
            find.descendant(
              of: find.byKey(const ValueKey('featured-observation')),
              matching: find.byType(ExpansionTile),
            ),
            findsNothing,
            reason: 'The editorial section stays visible at every height',
          );
          final comparison = tester.getRect(
            find.byKey(const ValueKey('price-comparison')),
          );
          final distribution = tester.getRect(find.byType(OutcomeDistribution));
          expect(distribution.right, lessThanOrEqualTo(comparison.right + .01));
          expect(
            distribution.bottom,
            lessThanOrEqualTo(comparison.bottom + .01),
          );
        } else {
          expect(support.top, greaterThan(frame.bottom));
          if (frame.width / scale >= 800) {
            expect(observation.top, support.top);
            expect(observation.right, lessThan(support.left));
          } else {
            expect(observation.top, greaterThan(support.bottom));
          }
        }
        final news = tester.getRect(find.byType(GameDevelopmentPanel));
        if (!sidebar && available / scale >= 800) {
          expect(news.left, frame.left);
          expect(news.width, closeTo(frame.width, .01));
          expect(news.top, greaterThan(observation.bottom));
          expect(news.top, greaterThan(support.bottom));
        } else {
          expect(news.left, support.left);
          expect(news.width, closeTo(support.width, .01));
        }
        // Filtering highlights a subset, while the win bar keeps its original
        // full-population denominator and the top only carries team identity.
        void expectSavedChances() {
          final away = b.countFor(ExplorerQuestion.awayWin);
          final home = b.countFor(ExplorerQuestion.homeWin);
          final tie = b.populationCount - away - home;
          expect(
            find.text(
              '${b.awayCode} ${(away / b.populationCount * 100).toStringAsFixed(1)}%',
            ),
            findsOneWidget,
          );
          expect(
            find.text(
              '${b.homeCode} ${(home / b.populationCount * 100).toStringAsFixed(1)}%',
            ),
            findsOneWidget,
          );
          expect(
            find.text(
              'Tie ${(tie / b.populationCount * 100).toStringAsFixed(1)}%',
            ),
            findsOneWidget,
          );
          expect(find.text('Saved win chances'), findsOneWidget);
          expect(find.text('Among matching games'), findsNothing);
          expect(
            find.byKey(const ValueKey('featured-team-caps')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('featured-team-trim')),
            findsNothing,
          );
        }

        expectSavedChances();
        final actionElement = tester.element(actions);
        Future<void> chooseHero(ExplorerQuestion question) async {
          final menu = find.byKey(const ValueKey('featured-question-menu'));
          if (menu.evaluate().isNotEmpty) {
            await Scrollable.ensureVisible(
              tester.element(menu),
              alignment: .35,
            );
            await tester.pumpAndSettle();
            await tester.tap(menu);
            await tester.pumpAndSettle();
          }
          final choice = find.byKey(
            ValueKey('featured-question-${question.name}'),
          );
          await Scrollable.ensureVisible(
            tester.element(choice),
            alignment: .35,
          );
          await tester.pumpAndSettle();
          await tester.tap(choice);
          await tester.pumpAndSettle();
          expectSavedChances();
        }

        expect(find.byType(SegmentedButton<ExplorerQuestion>), findsNothing);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('price-comparison')),
            matching: find.byType(ChoiceChip),
          ),
          findsNothing,
        );
        await chooseHero(ExplorerQuestion.over);
        expect(controller.question, ExplorerQuestion.over);
        expect(controller.bundle!.snapshotKey, snapshot);
        expect(find.text('Score margin · KC − DEN'), findsOneWidget);
        expect(find.text('Final total distribution'), findsOneWidget);
        final count = b.countFor(ExplorerQuestion.over);
        expect(
          find.text(
            '${grouped(count)} of ${grouped(b.populationCount)} simulated games',
          ),
          findsOneWidget,
        );
        final range = FeaturedScoreRange.fromController(controller);
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('distribution-p10')))
              .data,
          ScorePercentileLadder.number(range.metric, range.low!),
        );
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('distribution-p90')))
              .data,
          ScorePercentileLadder.number(range.metric, range.high!),
        );
        expect(range.metric, ExplorerMetric.total);
        expect(range.low, greaterThan(42.5));
        await chooseHero(ExplorerQuestion.homeBySeven);
        expect(tester.element(actions), same(actionElement));
        expect(controller.question, ExplorerQuestion.homeBySeven);
        expect(controller.bundle!.snapshotKey, snapshot);
        expect(tester.element(actions), same(actionElement));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      },
    );
  }
}
