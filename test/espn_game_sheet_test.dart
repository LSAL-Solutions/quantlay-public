import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quantlay/features/live/espn_game_sheet.dart';

/// ESPN's summary of SEA at DEN as it stood in the second quarter (trimmed to
/// what the sheet reads), with one highlight in ESPN's shape added: ESPN had
/// posted none yet.
Map<String, dynamic> _live() =>
    jsonDecode(File('test/fixtures/live/espn_summary_live.json').readAsStringSync())
        as Map<String, dynamic>;

void main() {
  test('reads a game in play: its line, its state, the drive', () {
    final s = EspnGameSheet.parse('401872995', _live())!;
    expect(s.live, isTrue);
    expect(s.over, isFalse);
    expect(s.detail, '1:43 - 2nd');
    expect(s.away.code, 'SEA');
    expect(s.home.code, 'DEN');
    expect(s.away.score, 3);
    expect(s.home.score, 14);
    expect(s.away.quarters, ['3', '0']);
    expect(s.home.quarters, ['0', '14']);
    expect(s.possession?.code, 'SEA');
    expect(s.drive, isNotNull);
    expect(s.lastPlay, isNotNull);
  });

  test('the box: both teams side by side, the leaders each side', () {
    final s = EspnGameSheet.parse('401872995', _live())!;
    final names = [for (final x in s.stats) x.name];
    for (final name in EspnGameSheet.leading) {
      expect(names, contains(name), reason: name);
    }
    final yards = s.stats.firstWhere((x) => x.name == 'totalYards');
    expect(yards.label, 'Total Yards');
    expect(int.tryParse(yards.away), isNotNull);
    expect(int.tryParse(yards.home), isNotNull);
    // Passing, rushing and receiving, in that order; tackles and sacks left
    // to ESPN's own page.
    expect([for (final l in s.leaders) l.category], EspnGameSheet.leaderCategories);
    for (final l in s.leaders) {
      expect(l.away?.name ?? l.home?.name, isNotNull, reason: l.category);
    }
  });

  test('the scoring, in order, with the score after each', () {
    final s = EspnGameSheet.parse('401872995', _live())!;
    expect(s.scoring, hasLength(3));
    final last = s.scoring.last;
    expect((last.away, last.home), (3, 14));
    expect(last.period, isNotNull);
    expect(last.team, anyOf('SEA', 'DEN'));
  });

  test('highlights: only an https link is kept', () {
    final s = EspnGameSheet.parse('401872995', _live())!;
    expect(s.highlights, hasLength(1));
    expect(s.highlights.single.headline, 'Nix finds Sutton for a 31-yard score');
    expect(s.highlights.single.seconds, 42);
    expect(s.highlights.single.url, startsWith('https://'));
  });

  test('a summary that is not a game reads as nothing, never an error', () {
    expect(EspnGameSheet.parse('x', null), isNull);
    expect(EspnGameSheet.parse('x', {'header': {}}), isNull);
    expect(EspnGameSheet.parse('x', {'header': {'competitions': [{}]}}), isNull);
    // Missing parts are left out, the rest stands.
    final bare = _live()
      ..remove('boxscore')
      ..remove('leaders')
      ..remove('scoringPlays')
      ..remove('videos')
      ..remove('drives');
    final s = EspnGameSheet.parse('401872995', bare)!;
    expect(s.stats, isEmpty);
    expect(s.leaders, isEmpty);
    expect(s.scoring, isEmpty);
    expect(s.highlights, isEmpty);
    expect(s.drive, isNull);
    expect(s.away.score, 3);
  });

  test('ESPN\'s LAR and WSH are LA and WAS', () {
    final j = _live();
    final competitors =
        ((j['header'] as Map)['competitions'] as List).first['competitors']
            as List;
    (competitors[0]['team'] as Map)['abbreviation'] = 'LAR';
    (competitors[1]['team'] as Map)['abbreviation'] = 'WSH';
    final s = EspnGameSheet.parse('1', j)!;
    expect({s.away.code, s.home.code}, {'LA', 'WAS'});
  });

  testWidgets('the builder reads at once, then again while in play; final rests', (
    tester,
  ) async {
    var reads = 0;
    var state = 'in';
    EspnGameSheet sheet() {
      final j = _live();
      ((((j['header'] as Map)['competitions'] as List).first as Map)['status']
              as Map)['type']
          ['state'] = state;
      return EspnGameSheet.parse('401872995', j)!;
    }

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: EspnGameSheetBuilder(
          gameId: '2026_06_SEA_DEN',
          every: const Duration(seconds: 30),
          read: (_) async {
            reads++;
            return sheet();
          },
          builder: (context, s) => Text(s == null ? 'waiting' : '${s.away.code} ${s.state}'),
        ),
      ),
    );
    expect(find.text('waiting'), findsOneWidget);
    await tester.pump();
    expect(find.text('SEA in'), findsOneWidget);
    expect(reads, 1);
    await tester.pump(const Duration(seconds: 30));
    expect(reads, 2);
    // Final: one more read shows it, and then the builder rests.
    state = 'post';
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    expect(find.text('SEA post'), findsOneWidget);
    final settled = reads;
    await tester.pump(const Duration(seconds: 90));
    expect(reads, settled);
    await tester.pumpWidget(const SizedBox());
  });

  group('the game\'s ESPN event, found on ESPN\'s scoreboard', () {
    Map<String, dynamic> event(String id, String away, String home) => {
      'id': id,
      'competitions': [
        {
          'competitors': [
            {'homeAway': 'home', 'team': {'abbreviation': home}},
            {'homeAway': 'away', 'team': {'abbreviation': away}},
          ],
        },
      ],
    };
    setUp(EspnGameSource.forget);

    test('by its week and its two teams, LA and WAS as ESPN writes them', () async {
      final asked = <Uri>[];
      final client = MockClient((request) async {
        asked.add(request.url);
        return http.Response(
          jsonEncode({
            'events': [
              event('401872995', 'SEA', 'DEN'),
              event('401873004', 'ARI', 'LAR'),
              event('401873008', 'WSH', 'SF'),
            ],
          }),
          200,
        );
      });
      expect(await EspnGameSource.eventFor('2026_06_SEA_DEN', client: client), '401872995');
      expect(await EspnGameSource.eventFor('2026_06_ARI_LA', client: client), '401873004');
      expect(await EspnGameSource.eventFor('2026_06_WAS_SF', client: client), '401873008');
      expect(await EspnGameSource.eventFor('2026_06_NE_BUF', client: client), isNull);
      // The week is read once.
      expect(asked, hasLength(1));
      expect(asked.single.queryParameters, {'dates': '2026', 'seasontype': '2', 'week': '6'});
    });

    test('a playoff week asks ESPN\'s postseason; a failed read is asked again', () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        if (calls == 1) return http.Response('busy', 503);
        expect(request.url.queryParameters['seasontype'], '3');
        expect(request.url.queryParameters['week'], '1');
        return http.Response(jsonEncode({'events': [event('9', 'BUF', 'KC')]}), 200);
      });
      expect(await EspnGameSource.eventFor('2026_19_BUF_KC', client: client), isNull);
      expect(await EspnGameSource.eventFor('2026_19_BUF_KC', client: client), '9');
      expect(calls, 2);
    });

    test('an id that is not a game asks nothing', () async {
      final client = MockClient((_) async => fail('asked'));
      expect(await EspnGameSource.eventFor('not-a-game', client: client), isNull);
    });
  });
}
