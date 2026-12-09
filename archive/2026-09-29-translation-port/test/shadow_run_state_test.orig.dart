import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'dart:typed_data';

import 'package:quantlay/features/published_week/game_path_delivery.dart';
import 'package:quantlay/features/published_week/path_delivery_readout.dart';
import 'package:quantlay/features/shadow_run/shadow_run_state.dart';
import 'package:quantlay/features/shadow_run/shadow_slate_line.dart';

Map<String, Object?> state({
  int done = 6,
  String? current = '2026_03_LA_DEN',
  String updated = '2026-09-24T06:12:04Z',
  bool publish = false,
  Map<String, Object?>? games,
  Map<String, Object?>? paths,
}) => {
  'run': 'week3_shadow_v1',
  'kind': 'shadow',
  'unit': 'games',
  'done': done,
  'target': 16,
  'current': current,
  'games':
      games ??
      {
        '2026_03_ATL_GB': 'ready',
        '2026_03_LA_DEN': 'building',
        '2026_03_CIN_PIT': 'converging',
      },
  'updated': updated,
  'publish': publish,
  'paths': ?paths,
};

const week = ['2026_03_ATL_GB', '2026_03_LA_DEN', '2026_03_CIN_PIT'];

void main() {
  final now = DateTime.utc(2026, 9, 24, 6, 20);

  test('the queue file parses, and its statuses are the trajectory words', () {
    final s = ShadowRunState.parse(
      state(paths: {'2026_03_LA_DEN': [512, 1536]}),
      now: now,
    );
    expect(s.done, 6);
    expect(s.target, 16);
    expect(s.current, '2026_03_LA_DEN');
    expect(s.statusOf('2026_03_ATL_GB'), ShadowGameStatus.ready);
    expect(s.statusOf('2026_03_CIN_PIT'), ShadowGameStatus.converging);
    expect(s.paths['2026_03_LA_DEN'], (512, 1536));
    expect(s.sentence, 'Paths saved for 6 of 16 games.');
    expect(s.belongsTo(week), isTrue);
    expect(s.belongsTo(['2026_01_DEN_KC']), isFalse);
    expect(s.complete, isFalse);
  });

  test('a published run, a bad count, an unknown status or a future time is refused whole', () {
    ShadowRunState parse(Map<String, Object?> j) =>
        ShadowRunState.parse(j, now: now);
    expect(() => parse(state(publish: true)), throwsFormatException);
    expect(() => parse(state(done: 17)), throwsFormatException);
    expect(
      () => parse(state(paths: {'2026_03_LA_DEN': [2000, 1536]})),
      throwsFormatException,
    );
    expect(
      () => parse(state(games: {'2026_03_ATL_GB': 'unavailable'})),
      throwsFormatException,
    );
    expect(
      () => parse(state(updated: '2026-09-24T07:00:00Z')),
      throwsFormatException,
    );
    expect(parse(state(current: null, games: {})).named, isEmpty);
  });

  test('the value steps only when a read lands, and a stale file shows nothing', () async {
    var body = jsonEncode(state());
    var clock = now;
    var reads = 0;
    final repo = ShadowRunRepository(
      endpoint: Uri.parse('http://feed.test/'),
      client: MockClient((request) async {
        reads++;
        expect(request.url.path, '/shadow_state.json');
        return http.Response(body, 200);
      }),
      clock: () => clock,
    );
    var notified = 0;
    repo.addListener(() => notified++);
    await repo.refresh();
    expect(repo.value?.done, 6);
    expect(reads, 1);
    expect(notified, 1);
    body = jsonEncode(state(done: 7));
    clock = now.add(const Duration(seconds: 30));
    expect(repo.value?.done, 6, reason: 'nothing moves between reads');
    await repo.refresh();
    expect(repo.value?.done, 7);
    await repo.refresh();
    expect(notified, 2, reason: 'the same file again announces nothing');
    clock = now.add(const Duration(minutes: 16));
    await repo.refresh();
    expect(repo.value, isNull, reason: 'older than fifteen minutes shows nothing');
    repo.dispose();
  });

  test('an absent or unreadable file shows nothing', () async {
    var status = 404;
    final repo = ShadowRunRepository(
      endpoint: Uri.parse('http://feed.test/'),
      client: MockClient((_) async => http.Response('{"error":"none"}', status)),
      clock: () => now,
    );
    await repo.refresh();
    expect(repo.value, isNull);
    status = 200;
    await repo.refresh();
    expect(repo.value, isNull, reason: 'not a state file');
    repo.dispose();
  });

  testWidgets('the slate line counts the run and belongs to its week only', (tester) async {
    final repo = ShadowRunRepository(
      endpoint: Uri.parse('http://feed.test/'),
      client: MockClient((_) async => http.Response(jsonEncode(state()), 200)),
      clock: () => now,
    );
    await repo.refresh();
    Widget page(List<String> rail) => MaterialApp(
      home: ShadowRunScope(
        repository: repo,
        child: Scaffold(
          body: Builder(
            builder: (context) =>
                ShadowSlateLine.forRail(context, rail) ??
                const Text('nothing to show'),
          ),
        ),
      ),
    );
    await tester.pumpWidget(page(week));
    expect(
      find.textContaining('Paths saved for 6 of 16 games.'),
      findsOneWidget,
    );
    await tester.pumpWidget(page(const ['2026_01_DEN_KC']));
    expect(find.text('nothing to show'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    repo.dispose();
  });

  test('a run fills only a card with no published fan', () async {
    GamePathDelivery delivery(Map<String, Object?> paths) {
      final d = GamePathDelivery(
        '2026_03_LA_DEN',
        (_) async => Uint8List(0),
        restore: (_) => null,
        persist: (_, _) => true,
      );
      addTearDown(d.dispose);
      return d;
    }

    final run = ShadowRunState.parse(
      state(paths: {'2026_03_LA_DEN': [512, 1536]}),
      now: now,
    );
    final none = delivery({});
    expect(none.state, PathState.loading);
    await none.accept({
      'gameId': '2026_03_LA_DEN',
      'summary': null,
      'paths': {'status': 'none', 'count': 0, 'target': null},
    });
    expect(none.state, PathState.unavailable);
    final reading = pathReading(none, run);
    expect(reading.state, PathState.building);
    expect((reading.count, reading.target), (512, 1536));
    expect(pathReading(none, null).state, PathState.unavailable);
  });
}
