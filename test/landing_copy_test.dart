import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_repository.dart';
import 'package:quantlay/features/landing/home_page.dart';
import 'package:quantlay/features/reading/game_reading_repository.dart';
import 'package:quantlay/theme.dart';

import 'support/marginal_forecast_fixture.dart';

/// The landing's words and order (audit 2026-10-12).
///
/// - A row's copy described its feature by absence ("not yet published", "not
///   available for this forecast") beside a card that was showing it. The row
///   now says what the feature is; a card that is there carries its own waiting
///   and unavailable states, and a row with no card says it is not here.
/// - The held-out season is the page's evidence: it stands right after the
///   claims it backs, not after the picks, the method and the coverage.
/// - The answers answer.
class _Landing {
  _Landing() : assets = MarginalFixtureAssets(summary: false) {
    assets.json('assets/explorer/schedule.json', {
      'object': 'QuantlayScheduleV1',
      'games': [
        {
          'gameId': marginalGameId,
          'season': 2026,
          'week': 4,
          'away': {'code': 'TEN', 'name': 'Tennessee'},
          'home': {'code': 'BAL', 'name': 'Baltimore'},
          'kickoff': DateTime.now()
              .toUtc()
              .add(const Duration(days: 1))
              .toIso8601String(),
          'stadium': 'M&T Bank Stadium',
        },
      ],
    });
  }

  final MarginalFixtureAssets assets;
  late final explorer = ExplorerController(
    repository: ExplorerRepository(assets: assets),
  );
  late final readings = GameReadingRepository(assets: assets);

  Future<void> pump(WidgetTester tester) async {
    // Tall, so every section is built.
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 9000);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      explorer.registerPublishedMembers([marginalPublishedMember()]);
      await explorer.load(marginalGameId);
      await readings.load(marginalGameId, forecastDigest: marginalPredictionId);
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: HomePage(
            explorer: explorer,
            week: null,
            readings: readings,
            onOpenGame: (_) {},
            onWhatIf: (_) {},
            onWeek: () {},
            onTrackRecord: () {},
          ),
        ),
      ),
    );
    for (var i = 0; i < 16; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    explorer.dispose();
  }
}

void main() {
  test('the lede carries its proof only when the page can show it', () {
    const claim =
        'See how likely every player line is and where both teams should '
        'land. Plain numbers, read from the rosters, their units and their '
        'coaches';
    expect(landingLede(), '$claim.');
    expect(
      landingLede(heldOut: 2025),
      '$claim, checked on all of 2025, a season the model never saw.',
    );
  });

  testWidgets('the evidence follows the claims; the bands alternate', (
    tester,
  ) async {
    final landing = _Landing();
    await landing.pump(tester);
    expect(tester.takeException(), isNull);
    // Each section by its own heading: no label stands above it (owner
    // 2026-10-17, the polish pass).
    double at(Finder heading) => tester.getTopLeft(heading.first).dy;
    final order = <(String, Finder)>[
      ('what you get', find.text('More than a hit rate')),
      (
        'proof',
        find.byWidgetPredicate(
          (w) =>
              w is Text &&
              (w.data == 'Track record' ||
                  w.data == 'Tested on a season it never saw'),
        ),
      ),
      ('your picks', find.text('Pick it. Track it. Settle it.')),
      ('how it works', find.text('Built from the players up')),
      ('coverage', find.text('Every NFL game, every week')),
      ('answers', find.text('Questions, answered')),
    ];
    for (var i = 1; i < order.length; i++) {
      expect(
        at(order[i].$2),
        greaterThan(at(order[i - 1].$2)),
        reason: '${order[i].$1} comes after ${order[i - 1].$1}',
      );
    }
    await landing.dispose(tester);
  });

  testWidgets('a row says what its feature is; with no card it says it is not here', (
    tester,
  ) async {
    final landing = _Landing();
    await landing.pump(tester);
    for (final words in [
      'not yet published',
      'is shown when it is published',
      'Linked outcomes are not available',
      'Joint outcomes are not available',
      'Pro and Max',
    ]) {
      expect(find.textContaining(words), findsNothing, reason: words);
    }
    // What each row says it is:
    expect(find.textContaining('See each player’s forecast and its published range'), findsOneWidget);
    expect(find.textContaining('with the reason when the two disagree'), findsOneWidget);
    expect(find.textContaining('each a bar toward a side'), findsOneWidget);
    expect(find.textContaining('who leads at half, and how often'), findsOneWidget);
    // This fixture's reading has no disagreement to show, so the why row has
    // no card and says so; the matchup and what-if rows have cards, which carry
    // their own states. The marginal engine's coverage says so for the two
    // parts it does not have.
    expect(find.text('Not available for this forecast.'), findsNWidgets(3));
    expect(
      find.text(
        'Reading a ticket photo and live tracking are coming to Pro, \$9.99.',
      ),
      findsOneWidget,
    );
    await landing.dispose(tester);
  });

  test('coverage names the parts of a forecast; the marginal engine lacks two', () {
    final full = landingCoverageItems(marginal: false);
    final marginal = landingCoverageItems(marginal: true);
    expect(full, hasLength(6));
    expect(marginal, hasLength(6));
    String body(List<(IconData, String, String)> items, String title) =>
        items.firstWhere((i) => i.$2 == title).$3;
    expect(body(full, 'Tipping points'), startsWith('The moments that swing a game'));
    expect(body(full, 'Together'), startsWith('How often two outcomes land'));
    expect(body(marginal, 'Tipping points'), 'Not available for this forecast.');
    expect(body(marginal, 'Together'), 'Not available for this forecast.');
    // The rest do not depend on the engine.
    for (final title in ['Game flow', 'Teams', 'Players', 'Venue & weather']) {
      expect(body(marginal, title), body(full, title), reason: title);
    }
  });

  testWidgets('the answers answer', (tester) async {
    final landing = _Landing();
    await landing.pump(tester);
    // The first stands open.
    expect(find.textContaining('No. Each outcome gets a number or a range'), findsOneWidget);
    for (final (question, answer) in [
      ('What does “70 in 100” mean?', 'in 100 games like this one, the outcome happens in 70'),
      ('Which games are covered?', 'Every NFL game, as its forecast publishes each week'),
      ('Is it free?', 'Pro is \$9.99'),
    ]) {
      await tester.tap(find.text(question));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.textContaining(answer), findsOneWidget, reason: question);
    }
    await landing.dispose(tester);
  });
}
