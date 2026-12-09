import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/side_paths.dart';
import 'package:quantlay/features/homepage/week_games.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/week_games_section.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

LiveScore score(
  ExplorerBundle b, {
  GamePhase phase = GamePhase.pregame,
  DateTime? kickoff,
  String? gameId,
  int? week,
}) => LiveScore.fromJson({
  'gameId': gameId ?? b.member.gameId,
  'season': b.season,
  'away': b.awayCode,
  'home': b.homeCode,
  'awayScore': phase == GamePhase.finalScore ? 21 : null,
  'homeScore': phase == GamePhase.finalScore ? 28 : null,
  'phase': phase.name,
  'status': phase == GamePhase.finalScore ? 'Final' : 'Sunday',
  'source': 'Explicit test fixture',
  'url': 'https://example.org/fixture',
  'updatedAt': '2026-09-19T12:00:00Z',
  'resultDetails': {
    'season': b.season,
    'week': week ?? b.week,
    'kickoff': (kickoff ?? DateTime.utc(2026, 9, 20, 20)).toIso8601String(),
  },
});

Future<ExplorerBundle> nextWeekFixture() async {
  final assets = ExplorerTestAssets();
  final index =
      jsonDecode(await assets.loadString('assets/explorer/index.json')) as Map;
  final member = Map<String, dynamic>.from(
    (index['games'] as List).firstWhere((j) => j['gameId'] == leadGameId),
  );
  final j = jsonDecode(
    await assets.loadString('assets/explorer/${member['path']}'),
  ) as Map<String, dynamic>;
  for (final value in [member, j]) {
    value['gameId'] = '2026_02_DEN_KC';
    value['week'] = 2;
    value['worldRef'] = 'explicit-week-two-test-world';
    value['populationRef'] = 'explicit-week-two-test-population';
  }
  final bytes = utf8.encode(jsonEncode(j));
  member['sha256'] = sha256.convert(bytes).toString();
  return ExplorerBundle.decode(bytes, ExplorerMember.fromJson(member));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    // The quick questions ask at the game's own lines: the saved 42.5 total
    // and DraftKings' KC −2.5.
    rememberPulledLines();
    for (final f in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('Newsreader', 'assets/fonts/Newsreader.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(f.$1)..addFont(rootBundle.load(f.$2))).load();
    }
  });

  test(
    'side paths preserve every checkpoint, winner and shared score scale',
    () async {
      final b = await leadBundle();
      final domain = b.domain(ExplorerMetric.margin);
      const field = Rect.fromLTWH(0, 0, 1000, 300);
      for (final p in b.paths) {
        final points = sidePathPoints(p, field, domain);
        expect(points.length, 6);
        expect(points.last.dx, 500);
        if (p.margin.last < 0) expect(points.first.dx, 0);
        if (p.margin.last > 0) expect(points.first.dx, 1000);
        for (var i = 0; i < 6; i++) {
          final restored =
              domain.$2 - points[i].dy / 300 * (domain.$2 - domain.$1);
          expect(restored, closeTo(i == 0 ? 0 : p.margin[i - 1], .00001));
        }
      }
      final preview = sidePathPreview(b);
      expect(preview.every((p) => identical(b.paths[p.ordinal], p)), isTrue);
      expect(preview.map(pathSide).toSet(), containsAll(PathSide.values));
      // Equal final scores can have different routes there; never a fabricated triangle.
      final groups = <int, List<ExplorerPath>>{};
      for (final path in b.paths) {
        groups.putIfAbsent(path.margin.last, () => []).add(path);
      }
      final pair = groups.values.firstWhere(
        (paths) => paths.map((p) => p.margin.toString()).toSet().length > 1,
      );
      expect(
        pair
            .skip(1)
            .any(
              (p) =>
                  sidePathPoints(p, field, domain).toString() !=
                  sidePathPoints(pair.first, field, domain).toString(),
            ),
        isTrue,
      );
    },
  );


  test('next scheduled week is used only with its own saved paths', () async {
    final b = await leadBundle(), next = await nextWeekFixture();
    final now = DateTime.utc(2026, 9, 19);
    WeekGames select(List<ExplorerBundle> available, List<LiveScore> scores) =>
        WeekGames.select(
          available: available,
          scores: scores,
          current: b,
          now: now,
        );
    expect(
      select([b], [score(next)]).bundles.single.snapshotKey,
      b.snapshotKey,
    );
    expect(select([b], [score(next)]).upcoming, isFalse);
    expect(
      select([b, next], [score(next)]).bundles.single.snapshotKey,
      next.snapshotKey,
    );
    expect(select([b, next], [score(next)]).upcoming, isTrue);
    expect(select([b, next], [score(next, week: 3)]).upcoming, isFalse);
    expect(
      select([b, next], [score(next, phase: GamePhase.finalScore)]).upcoming,
      isFalse,
    );
    expect(
      select(
        [b, next],
        [score(next, kickoff: now.subtract(const Duration(days: 1)))],
      ).upcoming,
      isFalse,
    );
    expect(
      select(
        [b],
        [score(b, phase: GamePhase.finalScore)],
      ).results([score(b, phase: GamePhase.finalScore)]),
      [b],
    );
  });



  testWidgets(
    'the week block is the feed\'s entry, and a final in it opens its settlement',
    (tester) async {
      final b = await leadBundle();
      final feed = LiveFeedRepository(
        clock: () => DateTime.utc(2026, 9, 19, 12),
      );
      feed.accept({
        'object': 'QuantlayLiveFeedV1',
        'healthy': true,
        'freshForSeconds': 120,
        'lastSuccessAt': '2026-09-19T12:00:00Z',
        'reports': [],
        'prices': [],
        'scores': [
          {
            'gameId': leadGameId,
            'season': 2026,
            'away': 'DEN',
            'home': 'KC',
            'awayScore': 21,
            'homeScore': 28,
            'phase': 'finalScore',
            'status': 'Final',
            'source': 'Test fixture',
            'url': 'https://example.org/result',
            'updatedAt': '2026-09-19T12:00:00Z',
          },
        ],
        'week': {
          'object': 'QuantlayWeekEntryV1',
          'season': 2026,
          'week': 1,
          'state': 'in_play',
          'finals': {'linked': 0, 'of': 1},
          'could_not_link': 0,
          'games': [
            {
              'gameId': b.member.gameId,
              'kickoff': '2026-09-15T00:15:00Z',
              'state': 'linking',
              'saved': true,
              'final': true,
            },
          ],
        },
      });
      String? settled;
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: QuantlayLiveScope(
            repository: feed,
            child: Scaffold(
              body: WeekGamesSection(
                entry: feed.week!,
                onOpenGame: (_) {},
                onSettlementGame: (id) => settled = id,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // The feed's entry, as it is: no reading of the page's own.
      expect(find.byKey(const ValueKey('week-cutover-strip')), findsOneWidget);
      expect(find.text('FROM SCORES'), findsNothing);
      expect(find.text('1 linking'), findsOneWidget);
      expect(find.text('One final.'), findsOneWidget);
      expect(
        find.text('Final 21–28 — waiting for the forecast to be linked'),
        findsOneWidget,
      );
      await tester.tap(find.text('What happened →'));
      expect(settled, b.member.gameId);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      feed.dispose();
    },
  );
}
