import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/features/homepage/featured_game_hero.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/calculations/forecast_population_address.dart';

import 'support/explorer_fixture.dart';

import 'package:quantlay/features/homepage/slate_schedule.dart';
import 'package:quantlay/features/live/week_entry.dart';
import 'package:quantlay/features/published_week/game_path_delivery.dart';
import 'package:quantlay/features/published_week/published_week_assets.dart';
import 'package:quantlay/features/state/state_words.dart';

class DeliveryFixture {
  DeliveryFixture() {
    final index = jsonDecode(
      File('assets/explorer/index.json').readAsStringSync(),
    ) as Map;
    member = Map<String, dynamic>.from(index['games'][0] as Map);
    full = jsonDecode(
      File('assets/explorer/${member['path']}').readAsStringSync(),
    ) as Map<String, dynamic>;
    summary = seal({
      ...full,
      'object': 'QuantlayExplorerSummaryV1',
      'sourceBundleSha256': member['sha256'],
      'paths': [],
      'display': 0,
    });
  }
  late Map<String, dynamic> member, full;
  late Map<String, String> summary;
  final files = <String, Uint8List>{};
  int reads = 0;
  Map<String, String> seal(Object data) {
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(data)));
    final hash = sha256.convert(bytes).toString(),
        path = 'current_week/data/${sha256.convert(bytes)}.json';
    files[path] = bytes;
    return {'sha256': hash, 'path': path};
  }

  Future<Uint8List> read(String p) async {
    reads++;
    return files[p]!;
  }

  Map<String, dynamic> entry(
    String status,
    int count, {
    int target = 8,
    List? paths,
  }) {
    final ref = count == 0
        ? null
        : seal({
            'object': 'QuantlayExplorerPathsV1',
            'gameId': member['gameId'],
            'sourceBundleSha256': member['sha256'],
            'summarySha256': summary['sha256'],
            'paths': paths ?? (full['paths'] as List).take(count).toList(),
          });
    return {
      'gameId': member['gameId'],
      'member': member,
      'summary': summary,
      'paths': {
        'status': status,
        'count': count,
        'target': target,
        'digest': ref?['sha256'],
        'path': ref?['path'],
      },
    };
  }

  GamePathDelivery state() => GamePathDelivery(member['gameId'], read);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'the existing card figure grows in place and keeps its printed forecast',
    (tester) async {
      final f = DeliveryFixture(),
          c = ExplorerController(repository: testExplorerRepository());
      final game = f.member['gameId'] as String;
      c.registerDeliveries({game: f.entry('none', 0)}, f.read);
      await c.load(game);
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: AnimatedBuilder(
                animation: c,
                builder: (context, _) => FeaturedOutcomeField(controller: c),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      final plot = find.byKey(const ValueKey('featured-outcome-field'));
      final initial = tester.renderObject(plot);
      final answer = find.byKey(const ValueKey('featured-answer-column'));
      List<String> printed() => tester
          .widgetList<Text>(
            find.descendant(of: answer, matching: find.byType(Text)),
          )
          .map((t) => t.data ?? t.textSpan!.toPlainText())
          .toList();
      final before = printed();
      expect(c.bundle!.paths, isEmpty);
      await c.pathDelivery!.accept(f.entry('building', 4));
      await tester.pump();
      expect(tester.renderObject(plot), same(initial));
      expect(printed(), before);
      expect(c.bundle!.paths.length, 4);
      await c.pathDelivery!.accept(f.entry('ready', 8));
      await tester.pump();
      expect(tester.renderObject(plot), same(initial));
      expect(printed(), before);
      expect(c.bundle!.paths.length, 8);
      expect(find.textContaining('Paths  '), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );
  test(
    'worker addresses use the same catalog bytes and refuse unrelated URLs',
    () async {
      final f = DeliveryFixture();
      final a = PublishedWeekAssets(fallback: rootBundle, read: f.read);
      const key = 'assets/markets/2026_01_ARI_LAC.json';
      a.activate({key: f.summary});
      final address = a.publicAssetPath(key)!;
      expect(forecastPopulationAddress(address, f.summary['sha256']!), address);
      expect((await a.load(key)).lengthInBytes, f.files[address]!.length);
      expect(
        forecastPopulationAddress('2026_01_ARI_LAC.json', 'f' * 64),
        'assets/assets/markets/2026_01_ARI_LAC.json',
      );
      for (final bad in [
        'https://example.com/data.json',
        '../secret.json',
        'current_week/data/${'a' * 64}.json',
      ]) {
        expect(
          () => forecastPopulationAddress(bad, f.summary['sha256']!),
          throwsFormatException,
        );
      }
      a.activate({});
      expect(a.publicAssetPath(key), isNull);
    },
  );
  test(
    'unavailable current game clears another game read and stale market',
    () async {
      final f = DeliveryFixture(),
          c = ExplorerController(repository: testExplorerRepository());
      addTearDown(c.dispose);
      final first = f.member['gameId'] as String;
      const missing = '2026_03_LA_DEN';
      c.registerDeliveries({
        first: f.entry('ready', 8),
        missing: {
          'gameId': missing,
          'member': null,
          'summary': null,
          'paths': {
            'status': 'none',
            'count': 0,
            'target': null,
            'digest': null,
            'path': null,
          },
        },
      }, f.read);
      await c.load(first);
      expect(c.bundle, isNotNull);
      c.choose(ExplorerQuestion.homeWin);
      c.selectedOrdinal = 0;
      c.pinnedOrdinal = 0;
      c.selectedCheckpoint = 3;
      await c.load(missing);
      expect(c.bundle, isNull);
      expect(c.market.population, isNull);
      expect(c.question, ExplorerQuestion.all);
      expect(c.selectedOrdinal, isNull);
      expect(c.pinnedOrdinal, isNull);
      expect(c.selectedCheckpoint, isNull);
      expect(c.loading, isFalse);
      expect(c.error, PathWords.unavailable);
    },
  );
  test(
    'manifest delivery honors an explicitly pinned source version',
    () async {
      final f = DeliveryFixture(),
          c = ExplorerController(repository: testExplorerRepository());
      addTearDown(c.dispose);
      final game = f.member['gameId'] as String;
      c.registerDeliveries({game: f.entry('ready', 8)}, f.read);
      await c.load(game, expectedDigest: 'f' * 64);
      expect(c.bundle, isNull);
      expect(c.error, contains('requested version'));
      expect(f.reads, 0);
      await c.load(game, expectedDigest: f.member['sha256'] as String);
      expect(c.bundle, isNotNull);
      expect(c.error, isNull);
    },
  );
  test('summary first; growing fan leaves every forecast count and source identity unchanged', () async {
    final f = DeliveryFixture();
    // One fixture authority for the entire growth sequence.
    final c = f.state();
    addTearDown(c.dispose);
    await c.accept(f.entry('none', 0));
    expect(c.bundle!.paths, isEmpty);
    final counts = [
      for (final q in ExplorerQuestion.values) c.bundle!.countFor(q),
    ];
    final key = c.bundle!.snapshotKey;
    final distributions = {
      for (final e in c.bundle!.distributions.entries)
        e.key.name: [
          for (final v in e.value) [v.value, v.count],
        ],
    };
    for (final n in [2, 4, 8]) {
      await c.accept(f.entry(n == 8 ? 'ready' : 'building', n));
      expect(c.error, isNull);
      expect(c.bundle!.paths.length, n);
      expect(c.bundle!.snapshotKey, key);
      expect(c.bundle!.populationCount, f.full['N']);
      expect([
        for (final q in ExplorerQuestion.values) c.bundle!.countFor(q),
      ], counts);
      expect({
        for (final e in c.bundle!.distributions.entries)
          e.key.name: [
            for (final v in e.value) [v.value, v.count],
          ],
      }, distributions);
    }
    expect(c.status, 'ready');
    expect(c.fanSeen, isTrue);
  });
  test(
    'visible gesture holds new geometry; offscreen arrivals need no hold',
    () async {
      final f = DeliveryFixture(), c = DeliveryFixture();
      final a = f.state(), b = c.state();
      addTearDown(a.dispose);
      addTearDown(b.dispose);
      await a.accept(f.entry('building', 2));
      a.interaction(onScreen: true, gesture: true);
      await a.accept(f.entry('building', 4));
      expect(a.held, true);
      expect(a.count, 2);
      expect(a.bundle!.paths.length, 2);
      b.interaction(onScreen: false, gesture: true);
      await b.accept(c.entry('ready', 8));
      expect(b.count, 8);
      expect(b.held, false);
      expect(a.count, 2);
      a.interaction(gesture: false);
      expect(a.count, 4);
      expect(a.held, false);
    },
  );
  test('offscreen transition releases held update and latest receipt supersedes an older hold', () async {
    final f = DeliveryFixture(), c = f.state();
    addTearDown(c.dispose);
    // This reader has the same immutable fixture bytes as fState.
    await c.accept(f.entry('building', 2));
    c.interaction(onScreen: true, gesture: true);
    await c.accept(f.entry('building', 4));
    await c.accept(f.entry('ready', 8));
    expect(c.count, 2);
    c.interaction(onScreen: false);
    expect(c.count, 8);
  });
  test(
    'fan never silently downgrades; invalidation is an explicit error',
    () async {
      final f = DeliveryFixture(), c = f.state();
      addTearDown(c.dispose);
      await c.accept(f.entry('ready', 8));
      final last = c.bundle;
      await c.accept(f.entry('none', 0));
      expect(c.status, 'error');
      expect(c.fanSeen, true);
      expect(c.bundle, same(last));
      expect(c.error, contains('regressed'));
      await c.accept(f.entry('error', 8));
      expect(c.status, 'error');
      expect(c.error, contains('invalidated'));
      expect(c.bundle, same(last));
    },
  );
  test(
    'existing path edits and changed summary cannot alter printed numbers',
    () async {
      final f = DeliveryFixture(), c = f.state();
      addTearDown(c.dispose);
      await c.accept(f.entry('building', 2));
      final last = c.bundle;
      final paths = jsonDecode(
        jsonEncode((f.full['paths'] as List).take(4).toList()),
      ) as List;
      paths[0]['overtime'] = !(paths[0]['overtime'] as bool);
      await c.accept(f.entry('building', 4, paths: paths));
      expect(c.error, contains('existing path changed'));
      expect(c.bundle, same(last));
      final changed = f.entry('ready', 8);
      changed['summary'] = {...f.summary, 'sha256': 'f' * 64};
      await c.accept(changed);
      expect(c.error, contains('summary changed'));
      expect(c.bundle, same(last));
    },
  );
  test(
    'missing or corrupt path file affects its game alone and can recover',
    () async {
      final f = DeliveryFixture(), c = f.state(), good = f.state();
      addTearDown(c.dispose);
      addTearDown(good.dispose);
      final entry = f.entry('ready', 8);
      final path = entry['paths']['path'] as String, bytes = f.files[path]!;
      f.files[path] = Uint8List.fromList([1, 2, 3]);
      await c.accept(entry);
      expect(c.status, 'error');
      expect(c.bundle!.paths, isEmpty);
      f.files[path] = bytes;
      await good.accept(entry);
      expect(good.count, 8);
      await c.accept(entry);
      expect(c.status, 'ready');
      expect(c.count, 8);
      final reads = f.reads;
      await c.accept(entry);
      expect(f.reads, reads);
    },
  );
  test('once a fan was shown, browser reload cannot downgrade it', () async {
    final f = DeliveryFixture(), prefs = <String, String>{};
    bool persist(String k, String v) {
      prefs[k] = v;
      return true;
    }

    final first = GamePathDelivery(
      f.member['gameId'],
      f.read,
      restore: (k) => prefs[k],
      persist: persist,
    );
    await first.accept(f.entry('ready', 8));
    first.dispose();
    final restored = GamePathDelivery(
      f.member['gameId'],
      f.read,
      restore: (k) => prefs[k],
      persist: persist,
    );
    addTearDown(restored.dispose);
    expect(restored.fanSeen, true);
    await restored.accept(f.entry('none', 0));
    expect(restored.status, 'error');
    expect(restored.bundle, isNotNull);
    await restored.accept(f.entry('ready', 8));
    expect(restored.status, 'ready');
    expect(restored.bundle!.paths.length, 8);
  });

  test(
    'data overlay uses immutable URLs and never falls back after removal',
    () async {
      final f = DeliveryFixture();
      final key = 'assets/explorer/index.json', ref = f.seal({'test': true});
      final b = PublishedWeekAssets(fallback: rootBundle, read: f.read);
      expect(b.activate(PublishedWeekAssets.admit({key: ref})), true);
      expect(jsonDecode(await b.loadString(key)), {'test': true});
      expect(b.activate(PublishedWeekAssets.admit({key: ref})), false);
      b.activate({});
      await expectLater(b.load(key), throwsFormatException);
      expect(
        () => PublishedWeekAssets.admit({'assets/../private.json': ref}),
        throwsFormatException,
      );
    },
  );
  test(
    'the bar\'s week is the entry\'s, never the clock\'s or the development menu\'s',
    () {
      final old = weekStateOverride.value;
      addTearDown(() => weekStateOverride.choose(old));
      ExplorerMember game(int week, String away, String home, String at) =>
          ExplorerMember.scheduled(
            ScheduleGame.fromJson({
              'gameId': '2026_0${week}_${away}_$home',
              'season': 2026,
              'week': week,
              'kickoff': at,
              'home': {'code': home, 'name': home},
              'away': {'code': away, 'name': away},
            }),
            currentMatchup: true,
          );
      final members = [
        game(1, 'DEN', 'KC', '2026-09-11T00:20:00Z'),
        game(3, 'ATL', 'GB', '2026-09-25T00:15:00Z'),
        game(3, 'LA', 'DEN', '2026-09-28T00:20:00Z'),
      ];
      WeekEntry entry(int week, Map<String, String> states) =>
          WeekEntry.tryParse({
            'object': 'QuantlayWeekEntryV1',
            'season': 2026,
            'week': week,
            'state': 'in_play',
            'finals': {'linked': 0, 'of': states.length},
            'games': [
              for (final MapEntry(:key, :value) in states.entries)
                {'gameId': key, 'state': value, 'saved': true},
            ],
          })!;
      final week1 = entry(1, {members[0].gameId: 'settled'});
      final week3 = entry(3, {
        members[1].gameId: 'linking',
        members[2].gameId: 'to_come',
      });
      List<String> ids(List<ExplorerMember> m) => [for (final g in m) g.gameId];
      for (final forced in [null, ...WeekPageState.values]) {
        weekStateOverride.choose(forced);
        for (final now in [DateTime.utc(2020), DateTime.utc(2030)]) {
          // No entry: the latest week the app holds forecasts for.
          expect(ids(SlateSchedule.currentWeek(members, const [], now)), [
            members[1].gameId,
            members[2].gameId,
          ]);
          // The entry's week, whatever the clock says.
          expect(
            ids(SlateSchedule.currentWeek(members, const [], now, entry: week1)),
            [members[0].gameId],
          );
          // The lead is the first game still to be played: in the entry's
          // states when it holds them, else the first the scoreboard does
          // not have over.
          final week = members.sublist(1);
          expect(
            SlateSchedule.leadingGame(week, const [], now, entry: week3),
            members[2].gameId,
          );
          expect(
            SlateSchedule.leadingGame(week, const [], now),
            members[1].gameId,
          );
        }
      }
    },
  );
}
