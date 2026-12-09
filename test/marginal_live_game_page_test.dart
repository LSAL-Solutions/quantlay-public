import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_repository.dart';
import 'package:quantlay/features/landing/hero_card.dart';
import 'package:quantlay/backend/backend_live.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/live/live_forecast_repository.dart';
import 'package:quantlay/features/loading/loading_surface.dart';
import 'package:quantlay/features/picks/live_picks.dart';
import 'package:quantlay/features/picks/picks.dart';
import 'package:quantlay/features/reading/game_markets.dart';
import 'package:quantlay/features/reading/game_page.dart';
import 'package:quantlay/features/reading/game_reading_repository.dart';
import 'package:quantlay/features/reading/reading_model.dart';
import 'package:quantlay/platform/preferences_service.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/section_tabs.dart';

import 'support/marginal_forecast_fixture.dart';
import 'support/backend_datastore.dart';

// The live forecast as the backend serves it (`BackendLiveEditions`, `BackendLiveSummaries`): the game's current live
// forecast, its state, its summary beside the pregame one, and its readout at the pregame main line. These are UI
// fixtures, not model forecasts.
const _pregameForecast = '01a12f2a-0000-7000-8000-000000000001';
const _market = '01a12f2a-0000-7000-8000-0000000000aa';

/// Publishes a live forecast of the marginal fixture's game at state revision [revision]: who wins now 61-37-2, the
/// pregame main line for player-1's passing yards at [line] and the live chance of its over [over] (none: the
/// forecast can't read that line), with 125 yards so far.
void publish(BackendStandIn db, {int revision = 7, String? digest, double line = 213.5, int? over = 73}) {
  final id = '01a12f2a-0000-7000-8000-${revision.toString().padLeft(12, '0')}';
  Map<String, dynamic> chance(num? per100) => per100 == null
      ? {'point': null, 'lower': 0, 'upper': 1, 'status': 'unavailable_not_emitted', 'method': null}
      : {'point': per100 / 100, 'lower': per100 / 100, 'upper': per100 / 100, 'status': 'available',
         'method': 'linear_quantile_cdf_with_lattice_midpoints_v1'};
  Map<String, dynamic> range(num middle) =>
      {'middle': middle, 'likely_low': middle - 7, 'likely_high': middle + 7, 'low': middle - 12, 'high': middle + 12};
  db
    ..put('forecasts', [
      {'forecast_id': id, 'game_id': marginalGameId, 'kind': 'live', 'current': true,
       'prediction_digest': digest ?? 'b' * 64, 'state_revision': revision, 'model_revision': 'same_weights_live_v1',
       'production_qualified': false, 'computed_at': '2026-10-04T18:00:30Z', 'published_at': '2026-10-04T18:00:40Z'},
    ])
    ..put('games', [
      {'game_id': marginalGameId, 'home_team_id': 'BAL', 'away_team_id': 'TEN', 'home_periods': [7, 7],
       'away_periods': [7, 0]},
    ])
    ..put('game_states', [
      {'game_id': marginalGameId, 'revision': revision, 'observed_at': '2026-10-04T18:00:00Z', 'phase': 'in_play',
       'period': 2, 'seconds_remaining': 300, 'away_score': 7, 'home_score': 14, 'possession': 'HOME', 'down': 2,
       'to_go': 7, 'yardline_100': 61, 'event': 'score'},
    ])
    ..put('forecast_summaries', [
      {'game_id': marginalGameId, 'horizon': 'full_game', 'forecast_id': _pregameForecast, 'kind': 'pregame',
       'current': true, 'state_revision': null, 'home_win': chance(51), 'away_win': chance(47), 'tie': chance(2), 'total_points': range(41),
       'home_points': range(21), 'away_points': range(20)},
      {'game_id': marginalGameId, 'horizon': 'full_game', 'forecast_id': id, 'kind': 'live', 'current': true,
       'state_revision': revision, 'home_win': chance(61), 'away_win': chance(37), 'tie': chance(2), 'total_points': range(43),
       'home_points': range(25), 'away_points': range(18)},
    ])
    ..put('line_readouts', [
      {'forecast_id': _pregameForecast, 'market_id': _market, 'subject_kind': 'player', 'player_id': 'player-1',
       'target': 'passing_yards', 'horizon': 'full_game', 'comparator': 'over', 'settlement': 'push_at_line',
       'line': line, 'main': true},
      {'forecast_id': id, 'market_id': _market, 'subject_kind': 'player', 'horizon': 'full_game', 'line': line,
       'yes': chance(over), 'no': chance(over == null ? null : 100 - over)},
    ])
    ..put('distributions', [
      {'forecast_id': id, 'subject_kind': 'player', 'horizon': 'full_game', 'player_id': 'player-1',
       'target': 'passing_yards', 'observed_value': 125},
    ]);
}

Future<void> pumpUpdates(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    // The real Supabase client crosses the widget test's fake clock through
    // the HTTP stand-in; let its IO-zone completion settle between frames.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

class PageHarness {
  final assets = MarginalFixtureAssets(full: marginalFixture(book: true));
  final db = BackendStandIn();
  final callbacks = <String, VoidCallback>{};
  late final LiveFeedRepository feed;
  LiveFeedRepository _createFeed() => LiveFeedRepository(
    liveForecasts: LiveForecastRepository(
      datastore: db.datastore,
      watch: (id, changed, connected) async {
        callbacks[id] = changed;
        connected(true);
        return () async {
          callbacks.remove(id);
        };
      },
    ),
    liveSummarySource: BackendLiveSummaries(datastore: db.datastore),
    client: MockClient(
      (_) async => throw StateError('No HTTP/archive fallback'),
    ),
    clock: () => DateTime.utc(2026, 10, 4, 18, 1),
  );
  late final explorer = ExplorerController(
    repository: ExplorerRepository(assets: assets),
  );
  late final model = GameReadingModel(
    explorer: explorer,
    repository: GameReadingRepository(assets: assets),
  );
  final picks = ReaderPicks(preferences: MemoryPreferencesService());

  Future<void> load() async {
    feed = _createFeed();
    explorer.registerPublishedMembers([marginalPublishedMember()]);
    await explorer.load(marginalGameId);
    await model.repository.load(
      marginalGameId,
      forecastDigest: marginalPredictionId,
    );
    await model.repository.propCount(
      marginalGameId,
      forecastDigest: marginalPredictionId,
    );
  }

  Widget widget() => MaterialApp(
    theme: QuantlayTheme.light,
    home: QuantlayLiveScope(
      repository: feed,
      child: PicksScope(
        picks: picks,
        child: Scaffold(
          body: GameReadingPage(model: model, explorer: explorer),
        ),
      ),
    ),
  );

  Future<void> dispose() async {
    model.dispose();
    explorer.dispose();
    picks.dispose();
    feed.dispose();
    await db.client.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final width in [390.0, 1280.0]) {
    testWidgets(
      'V2 page uses selected live edition at $width without changing pregame or eager props',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 2400);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final h = PageHarness();
        addTearDown(() => tester.runAsync(h.dispose));
        final fullPath = 'assets/reading/${marginalGameId}_props.json';
        final propsReady = Completer<void>();
        h.assets.beforeRead = (path) async {
          if (path == fullPath) await propsReady.future;
        };
        final pregameBytes = List<int>.from(
          h.assets.values['assets/reading/$marginalGameId.json']!,
        );
        publish(h.db);
        await tester.runAsync(h.load);
        // Header scores come from the observed scoreboard, independently
        // of the selected model edition and its marginal probabilities.
        h.feed.scores = [
          LiveScore.fromJson({
            'gameId': marginalGameId,
            'season': 2026,
            'away': 'TEN',
            'home': 'BAL',
            'awayScore': 7,
            'homeScore': 14,
            'phase': 'live',
            'status': 'Q2 5:00',
            'source': 'Observed scoreboard fixture',
            'url': 'https://example.test/scoreboard',
            'updatedAt': '2026-10-04T18:01:00Z',
          }),
        ];
        // There is no old feed summary or live entry to initiate this lookup.
        expect(h.feed.live, isEmpty);
        await tester.pumpWidget(h.widget());
        await pumpUpdates(tester);
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('live-tab')), findsOneWidget);
        expect(find.text('Who wins now'), findsOneWidget);
        expect(find.text('Lines now'), findsOneWidget);
        // The hero carries the numbers read before kickoff, in development's
        // words, not the /100 and middle score (owner 2026-10-11).
        final hero = find.byType(HeroCardFrame);
        for (final words in ['Who wins · Before kickoff', 'Likely score', ' in 100']) {
          expect(
            find.descendant(of: hero, matching: find.text(words)),
            findsOneWidget,
            reason: words,
          );
        }
        expect(find.descendant(of: hero, matching: find.text('/100')), findsNothing);
        expect(find.text('MIDDLE SCORE'), findsNothing);
        for (final code in ['TEN', 'BAL']) {
          expect(find.byKey(ValueKey('game-hero-crest-$code')), findsOneWidget);
          expect(find.byKey(ValueKey('game-hero-team-$code')), findsOneWidget);
          expect(find.byKey(ValueKey('game-hero-score-$code')), findsOneWidget);
        }
        expect(
          find.byWidgetPredicate(
            (w) => w is LoadingSurface && w.label == 'Game header',
          ),
          findsNothing,
        );
        final headerSnapshot = h.explorer.cardIdentity!.snapshotKey;
        expect(
          tester.widget<Text>(find.byKey(const ValueKey('game-hero-score-TEN'))).data,
          '7',
        );
        expect(
          tester.widget<Text>(find.byKey(const ValueKey('game-hero-score-BAL'))).data,
          '14',
        );
        expect(h.feed.live[marginalGameId]!.sourceKind, 'tensorlens_marginal');
        expect(
          h.db.requests.where(
            (r) => r.path.endsWith('/forecasts') && r.queryParameters['kind'] == 'eq.live',
          ),
          hasLength(1),
        );
        int? count() => tester
            .widget<SectionTabs>(find.byType(SectionTabs))
            .counts[GameTab.props.index];
        expect(count(), 3);
        expect(h.model.reading!.value!.propsLoaded, isFalse);
        expect(h.assets.requests.where((p) => p == fullPath), isEmpty);
        final originalWins = Map.of(h.model.reading!.value!.game.win);
        expect(originalWins, {'TEN': 47, 'BAL': 51});
        await tester.ensureVisible(
          find.byKey(const ValueKey('live-props-link')),
        );
        await tester.tap(find.byKey(const ValueKey('live-props-link')));
        await pumpUpdates(tester);
        expect(h.model.tab, GameTab.props);
        expect(count(), 3);
        expect(h.assets.requests.where((p) => p == fullPath), hasLength(1));
        expect(h.model.reading!.value!.props, isEmpty);
        propsReady.complete();
        await pumpUpdates(tester);
        expect(h.model.reading!.value!.props, hasLength(3));
        final row = find.byWidgetPredicate(
          (w) => w is PropRow && w.prop.stat == 'PASS_YARDS',
        );
        await tester.ensureVisible(row);
        expect(tester.widget<PropRow>(row).live!.over, 73);
        expect(tester.widget<PropRow>(row).prop.id, 'passing_yards:player-1');
        List<int?> numbers() => tester
            .widgetList<OutOfHundred>(
              find.descendant(of: row, matching: find.byType(OutOfHundred)),
            )
            .map((w) => w.value)
            .toList();
        expect(numbers(), [
          52,
          73,
        ]); // saved pregame stays beside the live number
        expect(
          find.descendant(of: row, matching: find.textContaining('so far 125')),
          findsOneWidget,
        );

        // A new edition at another book line cannot reuse the old live count.
        publish(h.db, revision: 8, digest: 'c' * 64, line: 214.5, over: 81);
        h.callbacks[marginalGameId]!();
        await pumpUpdates(tester);
        expect(tester.widget<PropRow>(row).live, isNull);
        expect(numbers(), [52]);
        // An explicit unavailable value at the matching line stays a dash.
        publish(h.db, revision: 9, digest: 'd' * 64, over: null);
        h.callbacks[marginalGameId]!();
        await pumpUpdates(tester);
        expect(numbers(), [52, null]);
        expect(h.model.reading!.value!.game.win, originalWins);
        expect(h.model.reading!.value!.forecastDigest, marginalPredictionId);
        expect(h.explorer.cardIdentity!.snapshotKey, headerSnapshot);
        expect(h.explorer.cardIdentity!.member.saved, isFalse);
        expect(h.explorer.bundle, isNull);
        expect(
          h.assets.values['assets/reading/$marginalGameId.json'],
          orderedEquals(pregameBytes),
        );
        expect(h.assets.requests.where((p) => p == fullPath), hasLength(1));
        expect(
          h.assets.requests.where((p) => p.startsWith('assets/markets/')),
          isEmpty,
        );
        // The live numbers are read from the backend's views, never from files.
        expect(
          h.db.requests.map((r) => r.pathSegments.last).toSet(),
          containsAll(['forecasts', 'game_states', 'forecast_summaries', 'line_readouts', 'distributions']),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'V2 shows no live numbers while the selected live forecast is still being read',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 2400);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final h = PageHarness();
      addTearDown(() => tester.runAsync(h.dispose));
      await tester.runAsync(h.load);
      final bodyReady = Completer<void>();
      h.db.beforeAnswer = (request) async {
        if (request.url.path.endsWith('forecast_summaries')) await bodyReady.future;
      };
      publish(h.db);
      await tester.pumpWidget(h.widget());
      await pumpUpdates(tester);
      expect(h.feed.live[marginalGameId]!.sourceKind, 'tensorlens_marginal');
      expect(find.byKey(const ValueKey('live-tab')), findsNothing);
      expect(find.text('Who wins now'), findsNothing);
      expect(find.textContaining('has not arrived'), findsNothing);
      h.model.show(GameTab.props);
      await pumpUpdates(tester);
      final prop = find.byWidgetPredicate(
        (w) => w is PropRow && w.prop.stat == 'PASS_YARDS',
      );
      await tester.ensureVisible(prop);
      expect(tester.widget<PropRow>(prop).live, isNull);
      h.model.show(GameTab.overview);
      await pumpUpdates(tester);
      bodyReady.complete();
      await pumpUpdates(tester);
      expect(find.byKey(const ValueKey('live-tab')), findsOneWidget);
      expect(h.feed.liveSummaries.summaryOf(marginalGameId)!.winHome, 61);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
