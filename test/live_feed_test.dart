import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/live/live_feed_widgets.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/quantlay_header.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

Map<String, Object?> report(
  String id, {
  int revision = 1,
  bool retracted = false,
  String? game,
  int? season,
  String kind = 'report',
  List<String> teams = const [],
}) => {
  'id': id,
  'developmentId': id,
  'revision': revision,
  'title': 'Published report $id',
  'summary': 'A source-backed test report.',
  'source': 'Fixture publisher',
  'url': 'https://example.org/report/$id',
  'publishedAt': '2026-09-18T12:00:00Z',
  'ingestedAt': '2026-09-18T12:00:00Z',
  'association': game == null ? 'league' : 'exact',
  'gameId': game,
  'season': season,
  'retracted': retracted,
  'kind': kind,
  'teams': teams,
};
Map<String, Object?> score({int home = 7}) => {
  'gameId': '2026_01_DEN_KC',
  'season': 2026,
  'away': 'DEN',
  'home': 'KC',
  'awayScore': 3,
  'homeScore': home,
  'phase': 'live',
  'status': 'Q2 · 8:12',
  'source': 'Fixture scores',
  'url': 'https://example.org/game',
  'updatedAt': '2026-09-18T12:00:00Z',
};
Map<String, Object?> envelope({
  List<Map> reports = const [],
  List<Map> scores = const [],
  List<Map> prices = const [],
  String at = '2026-09-18T12:00:00Z',
}) => {
  'object': 'QuantlayLiveFeedV1',
  'lastSuccessAt': at,
  'freshForSeconds': 120,
  'healthy': true,
  'reports': reports,
  'scores': scores,
  'prices': prices,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The quick questions ask at the game's own lines (support/game_lines_fixture.dart).
  setUpAll(rememberPulledLines);
  test('arrivals queue without changing displayed stories; revisions and retractions reconcile', () {
    final feed = LiveFeedRepository(clock: () => DateTime.utc(2026, 9, 18, 12));
    addTearDown(feed.dispose);
    feed.accept(envelope(reports: [report('a')]));
    feed.accept(envelope(reports: [report('a'), report('b'), report('b')]));
    expect(feed.visible.map((s) => s.id), ['a']);
    expect(feed.pendingCount, 1);
    feed.revealUpdates();
    expect(feed.visible.map((s) => s.id), ['b', 'a']);
    feed.accept(
      envelope(
        reports: [report('a', revision: 2, retracted: true), report('b')],
      ),
    );
    expect(feed.visible.singleWhere((s) => s.id == 'a').retracted, isTrue);
    expect(feed.pendingCount, 0);
    feed.revealUpdates();
    expect(feed.visible.length, 2);
  });
  test(
    'healthy connection expires from content time, not attempted refresh',
    () {
      var now = DateTime.utc(2026, 9, 18, 12);
      final feed = LiveFeedRepository(clock: () => now);
      addTearDown(feed.dispose);
      expect(feed.health, FeedHealth.unavailable);
      feed.accept(envelope(scores: [score()]));
      expect(feed.scoreIsLive(feed.scores.single), isTrue);
      now = now.add(const Duration(minutes: 3));
      expect(feed.health, FeedHealth.delayed);
      expect(feed.scoreIsLive(feed.scores.single), isFalse);
      feed.accept(envelope(at: '2026-09-18T11:59:00Z'));
      expect(feed.lastSuccess, DateTime.utc(2026, 9, 18, 12));
      expect(feed.scores.length, 1);
    },
  );
  test(
    'game scope uses exact game plus season and explicit forecast receipt',
    () async {
      final b = await leadBundle();
      final feed = LiveFeedRepository(
        clock: () => DateTime.utc(2026, 9, 18, 12),
      );
      addTearDown(feed.dispose);
      feed.accept(
        envelope(
          reports: [
            report('league'),
            report('same-team-old-game', game: '2025_01_DEN_KC', season: 2025),
            report('exact', game: b.member.gameId, season: b.season),
            report('wrong-season', game: b.member.gameId, season: 2025),
          ],
        ),
      );
      expect(feed.forGame(b).map((s) => s.id), ['exact']);
      expect(feed.forGame(b).single.relationship(b), 'Report only');
      expect(b.countFor(ExplorerQuestion.homeBySeven), greaterThan(0));
    },
  );
  test('a malformed snapshot leaves accepted content and queue intact', () {
    final feed = LiveFeedRepository(clock: () => DateTime.utc(2026, 9, 18, 12));
    addTearDown(feed.dispose);
    feed.accept(envelope(reports: [report('a')], scores: [score()]));
    final malformed = envelope(
      reports: [report('b')],
      scores: [score(home: 21)],
    )..['freshForSeconds'] = 'invalid';
    expect(() => feed.accept(malformed), throwsFormatException);
    expect(feed.visible.single.id, 'a');
    expect(feed.scores.single.homeScore, 7);
    expect(feed.pendingCount, 0);
  });
  test(
    'feed prices require the exact saved outcome and choose the latest quote',
    () async {
      final b = await leadBundle();
      final feed = LiveFeedRepository(
        clock: () => DateTime.utc(2026, 9, 18, 12),
      );
      addTearDown(feed.dispose);
      // The margin question at the game's own line: DraftKings' KC −2.5,
      // KC by 3 or more.
      Map<String, Object?> price(
        int american, {
        String? digest,
        num line = -2.5,
        String at = '2026-09-18T12:00:00Z',
      }) => {
        'gameId': b.member.gameId,
        'question': 'homeBySeven',
        'american': american,
        'source': 'Test quote',
        'quotedAt': at,
        'forecastDigest': digest ?? b.member.digest,
        'definition': {
          'gameId': b.member.gameId,
          'outcome': 'home_margin_at_least',
          'threshold': 3,
          'line': line,
          'period': 'full_game',
          'includesOvertime': true,
          'settlement': 'binary_no_push',
          'population': 'unconditional_fixed_personnel',
        },
      };
      feed.accept(
        envelope(
          prices: [
            price(180, at: '2026-09-18T11:59:00Z'),
            price(220, digest: 'different-forecast'),
            price(230, line: -3),
            price(200),
          ],
        ),
      );
      expect(
        feed.matchingPrice(b, ExplorerQuestion.homeBySeven)?.american,
        200,
      );
      expect(feed.matchingPrice(b, ExplorerQuestion.homeWin), isNull);
      expect(feed.matchingPrice(b, ExplorerQuestion.over), isNull);
    },
  );
  test(
    'the teams window is the two sides playing, and a tab is one of them',
    () async {
      final feed = LiveFeedRepository(
        clock: () => DateTime.utc(2026, 9, 18, 12),
      );
      feed.accept(
        envelope(
          reports: [
            report('game', game: '2026_01_DEN_KC', season: 2026),
            report('away', teams: ['DEN'], kind: 'availability'),
            report('home', teams: ['kc'], kind: 'availability'),
            report('elsewhere', teams: ['BUF'], kind: 'availability'),
            report('league-wide'),
          ],
        ),
      );
      final b = await leadBundle();
      expect(
        feed.forTeams(b).map((s) => s.id),
        containsAll(<String>['game', 'away', 'home']),
      );
      expect(
        feed.forTeams(b).map((s) => s.id),
        isNot(contains('elsewhere')),
        reason: 'a report naming neither side is not this matchup',
      );
      expect(
        feed.forTeams(b).map((s) => s.id),
        isNot(contains('league-wide')),
        reason: 'a report naming no team is not attributed to one',
      );
      // A team's own tab is what names that team; a code is matched by value,
      // not by case.
      expect(
        feed.forTeams(b).where((s) => s.teams.contains('KC')).map((s) => s.id),
        ['home'],
      );
      expect(
        feed.forTeams(b).singleWhere((s) => s.id == 'game').teams,
        isEmpty,
        reason: 'citing a game never invents a team association',
      );
    },
  );

  test('a source says what kind a report is; an unknown kind is refused', () {
    expect(LiveReport.fromJson(report('a')).kind, 'report');
    expect(
      LiveReport.fromJson(report('b', kind: 'availability')).kind,
      'availability',
    );
    expect(
      () => LiveReport.fromJson(report('c', kind: 'rumour')),
      throwsFormatException,
    );
    expect(
      () => LiveReport.fromJson(report('d', teams: ['Denver Broncos'])),
      throwsFormatException,
    );
  });

  test('the feed backend publishes an envelope this client accepts as-is', () {
    // A real reply from scripts/feed_server.mjs, kept so the two halves of
    // the contract cannot drift apart unnoticed.
    final data = jsonDecode(
      File('test/fixtures/live_feed_espn.json').readAsStringSync(),
    ) as Map;
    final published = DateTime.parse(data['lastSuccessAt'] as String);
    final feed = LiveFeedRepository(
      clock: () => published.add(const Duration(seconds: 10)),
    );
    feed.accept(data);
    expect(feed.health, FeedHealth.current);
    expect(feed.lastSuccess, published.toUtc());
    expect(feed.scores.length, 4);
    expect(
      feed.scores.map((s) => s.gameId),
      contains('2026_01_NE_SEA'),
      reason: 'the backend speaks this product game identity',
    );
    final seattle = feed.scores.firstWhere((s) => s.gameId == '2026_01_NE_SEA');
    expect(seattle.phase, GamePhase.finalScore);
    expect(seattle.tally, '10:13');
    expect(seattle.source, 'ESPN');
    expect(
      feed.scoreIsLive(seattle),
      isFalse,
      reason: 'a completed game is not a live observation',
    );
    // Scores are connected; reporting and prices are not, and the backend
    // says so rather than filling them.
    expect(feed.visible, isEmpty);
    expect(feed.prices, isEmpty);
    expect(feed.pendingCount, 0);
  });

  testWidgets(
    'score change settles once, and reduced motion skips the shape change',
    (tester) async {
      var value = 7;
      var reduced = false;
      Widget render() => MaterialApp(
        theme: QuantlayTheme.light,
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(800, 600),
            disableAnimations: reduced,
          ),
          child: Scaffold(
            body: Center(
              child: LiveScoreChip(
                score: LiveScore.fromJson(score(home: value)),
                live: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(render());
      await tester.pumpAndSettle();
      RoundedRectangleBorder shape() =>
          tester
                  .widgetList<Material>(
                    find.descendant(
                      of: find.byType(LiveScoreChip),
                      matching: find.byType(Material),
                    ),
                  )
                  .firstWhere((m) => m.shape is RoundedRectangleBorder)
                  .shape!
              as RoundedRectangleBorder;
      final start = shape().borderRadius;
      value = 14;
      await tester.pumpWidget(render());
      await tester.pump(const Duration(milliseconds: 180));
      expect(shape().borderRadius, isNot(start));
      await tester.pumpAndSettle();
      expect(shape().borderRadius, start);
      reduced = true;
      value = 21;
      await tester.pumpWidget(render());
      await tester.pump(const Duration(milliseconds: 180));
      expect(shape().borderRadius, start);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'compact header has real targets, menu dismisses with Escape, selected route stays',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var selected = 1;
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: SafeArea(
              child: QuantlayHeader(
                expanded: false,
                selected: selected,
                onSelect: (i) => selected = i,
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Open navigation'));
      await tester.pumpAndSettle();
      expect(find.text('What happened'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(selected, 1);
      expect(find.text('What happened'), findsNothing);
      await tester.tap(find.byTooltip('Open navigation'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close navigation').last);
      await tester.pumpAndSettle();
      expect(selected, 1);
      expect(find.text('What happened'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'feed preserves queued headlines until acknowledgement on a narrow display',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final feed = LiveFeedRepository(
        clock: () => DateTime.utc(2026, 9, 18, 12),
      );
      addTearDown(feed.dispose);
      feed.accept(envelope(reports: [report('a')]));
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          builder: (context, child) =>
              QuantlayLiveScope(repository: feed, child: child!),
          home: const Scaffold(body: LatestStrip()),
        ),
      );
      feed.accept(envelope(reports: [report('a'), report('b')]));
      await tester.pumpAndSettle();
      expect(find.text('Published report b'), findsNothing);
      await tester.tap(find.text('Updates'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1 new update'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Published report b'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('the game card is fixed to the two teams, with a tab per side', (
    tester,
  ) async {
    final b = await leadBundle();
    final feed = LiveFeedRepository(clock: () => DateTime.utc(2026, 9, 18, 12));
    feed.accept(
      envelope(
        reports: [
          report('away-note', teams: [b.awayCode], kind: 'availability'),
          report('home-note', teams: [b.homeCode], kind: 'availability'),
          report('elsewhere', teams: ['BUF'], kind: 'availability'),
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        home: QuantlayLiveScope(
          repository: feed,
          child: Scaffold(
            body: SingleChildScrollView(
              child: GameUpdatesPanel(bundle: b, scope: UpdatesScope.teams),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Availability and updates'), findsOneWidget);
    expect(
      find.text('This game'),
      findsNothing,
      reason: 'a card fixed to one matchup has no scope to pick',
    );
    expect(find.text('Published report away-note'), findsOneWidget);
    expect(find.text('Published report home-note'), findsOneWidget);
    expect(
      find.text('Published report elsewhere'),
      findsNothing,
      reason: 'a report naming neither side is not this matchup',
    );
    // Each side reads on its own tab.
    await tester.tap(find.text(b.homeCode));
    await tester.pumpAndSettle();
    expect(find.text('Published report home-note'), findsOneWidget);
    expect(find.text('Published report away-note'), findsNothing);
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(find.text('Published report away-note'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
