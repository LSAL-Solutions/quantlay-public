import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/landing/hero_call_card.dart';
import 'package:quantlay/features/landing/hero_card.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/reading/game_reading_repository.dart';
import 'package:quantlay/features/venue/game_hero_header.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';

/// The repo's own published files, as the site serves them.
class _RepoAssets extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    final f = File(key);
    if (!f.existsSync()) throw StateError('Missing asset: $key');
    return ByteData.sublistView(Uint8List.fromList(f.readAsBytesSync()));
  }
}

/// The landing hero's card: "The 1a hero card, without paths" (4a) and its
/// dark form (5a). Every figure is the published reading's.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExplorerBundle bundle;
  late GameReading reading;
  late Map<String, dynamic> raw;
  setUpAll(() async {
    bundle = await testExplorerRepository().load('2026_01_DEN_KC');
    raw = jsonDecode(
      File('assets/reading/2026_04_KC_LV.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    reading = GameReading.decode(raw);
  });

  Future<void> show(
    WidgetTester tester, {
    GameReading? r,
    bool dark = false,
    bool reduced = true,
    bool started = false,
    double width = 460,
    Duration settle = const Duration(seconds: 2),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? QuantlayTheme.dark : QuantlayTheme.light,
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 900),
            disableAnimations: reduced,
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              child: HeroGameCard(
                reading: r ?? reading,
                bundle: bundle,
                assets: ExplorerTestAssets(),
                started: started,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(settle);
  }

  for (final dark in [false, true]) {
    testWidgets('one number, one bar, the two tiles and three calls '
        '(${dark ? 'dark' : 'light'})', (tester) async {
      await show(tester, dark: dark);
      final r = reading;
      final away = r.game.win[r.away]!, home = r.game.win[r.home]!;
      final lead = away > home ? r.away : r.home;
      // The header: each side on its field colour with its crest, its name
      // and home or away (owner 2026-10-05).
      for (final code in [bundle.awayCode, bundle.homeCode]) {
        expect(find.byKey(ValueKey('game-hero-team-$code')), findsOneWidget);
        expect(find.byKey(ValueKey('game-hero-crest-$code')), findsOneWidget);
      }
      expect(find.text('AWAY'), findsOneWidget);
      expect(find.text('HOME'), findsOneWidget);
      expect(find.text('Who wins'), findsOneWidget);
      // In the header and as who wins.
      expect(find.text(r.teams[lead]!.name), findsNWidgets(2));
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('hero-card-win'))).data,
        '${r.game.win[lead]}',
      );
      expect(find.text('${r.teams[r.away]!.name} $away'), findsOneWidget);
      expect(find.text('$home ${r.teams[r.home]!.name}'), findsOneWidget);
      final scores = r.game.scoreMiddle;
      final first = scores[r.home]! >= scores[r.away]! ? r.home : r.away;
      final second = first == r.home ? r.away : r.home;
      expect(
        find.text(
          '$first ${scores[first]!.round()}–${scores[second]!.round()}',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('line ${r.game.board!.total}', findRichText: true),
        findsOneWidget,
      );
      final calls = HeroGameCard.calls(r);
      expect(calls, hasLength(3));
      for (final p in calls) {
        expect(find.byKey(ValueKey('hero-card-call-${p.id}')), findsOneWidget);
      }
      // The footnote is gone (owner 2026-10-05).
      expect(find.textContaining('Counted across'), findsNothing);
      // The card keeps the board's width, never the page's.
      expect(
        tester.getSize(find.byKey(const ValueKey('hero-game-card'))).width,
        lessThanOrEqualTo(HeroGameCard.width + 30),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the number counts in once, then stands', (tester) async {
    final win = find.byKey(const ValueKey('hero-card-win'));
    final lead = reading.game.win.values.reduce((a, b) => a > b ? a : b);
    int shown() => int.parse(tester.widget<Text>(win).data!);
    await show(
      tester,
      reduced: false,
      settle: const Duration(milliseconds: 600),
    );
    expect(shown(), inExclusiveRange(0, lead));
    await tester.pump(const Duration(seconds: 2));
    expect(shown(), lead);
    await tester.pumpWidget(const SizedBox());
    await show(tester, reduced: false, settle: Duration.zero);
    expect(shown(), lead, reason: 'Once a game per session');
  });

  testWidgets('after kickoff the card says it is the pregame reading', (
    tester,
  ) async {
    await show(tester, started: true);
    expect(find.text('Who wins · Before kickoff'), findsOneWidget);
    expect(find.text('Who wins'), findsNothing);
  });

  testWidgets('straight on a phone, and on a wider page by the scene token', (
    tester,
  ) async {
    BorderRadiusGeometry? corner() =>
        (tester
                    .widget<DecoratedBox>(
                      find.byKey(const ValueKey('hero-game-card')),
                    )
                    .decoration
                as BoxDecoration)
            .borderRadius;
    await show(tester);
    expect(corner(), BorderRadius.zero, reason: 'no curve on mobile');
    await show(tester, width: 1200);
    expect(
      corner(),
      BorderRadius.circular(const QuantlayHeroHeaderTheme().corner),
      reason: "a scene's corners, the hero header's token (owner 2026-10-08)",
    );
    expect(corner(), BorderRadius.zero);
  });

  testWidgets('in play the header carries the score and marks the ball', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 400);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: GameHeroHeader(
            bundle: bundle,
            assets: ExplorerTestAssets(),
            scene: false,
            awayScore: 10,
            homeScore: 17,
            possession: bundle.awayCode,
          ),
        ),
      ),
    );
    expect(
      find.byKey(ValueKey('game-hero-ball-${bundle.awayCode}')),
      findsOneWidget,
    );
    expect(
      find.byKey(ValueKey('game-hero-ball-${bundle.homeCode}')),
      findsNothing,
    );
    expect(
      tester
          .widget<Text>(find.byKey(ValueKey('game-hero-score-${bundle.homeCode}')))
          .data,
      '17',
    );
    expect(tester.takeException(), isNull);
  });

  test('a record counts the finals of the weeks before', () {
    LiveScore fin(String id, int a, int h) {
      final p = id.split('_');
      return LiveScore.fromJson({
        'gameId': id,
        'season': int.parse(p[0]),
        'away': p[2],
        'home': p[3],
        'awayScore': a,
        'homeScore': h,
        'phase': 'finalScore',
        'status': 'Final',
        'source': 'ESPN',
        'url': 'https://www.espn.com/nfl/scoreboard',
        'updatedAt': '2026-10-01T00:00:00Z',
      });
    }

    final finals = {
      for (final f in [
        fin('2026_01_DEN_KC', 10, 31),
        fin('2026_02_KC_BUF', 24, 20),
        fin('2026_03_LV_KC', 17, 17),
        fin('2026_04_KC_LV', 30, 27),
        fin('2025_18_KC_LV', 3, 40),
      ])
        f.gameId: f,
    };
    expect(teamRecordComingIn(finals, 'KC', '2026_04_KC_LV'), '2-0-1');
    expect(teamRecordComingIn(finals, 'KC', '2026_05_KC_JAX'), '3-0-1');
    expect(teamRecordComingIn(finals, 'LV', '2026_04_KC_LV'), '0-0-1');
    expect(
      teamRecordComingIn(finals, 'KC', '2026_01_DEN_KC'),
      isNull,
      reason: 'no games before its first',
    );
    // The record a game leaves a team with: the feed's own final of it, or,
    // before the feed keeps it, the points the page has.
    expect(
      teamRecordComingIn(finals, 'KC', '2026_04_KC_LV', through: true),
      '3-0-1',
      reason: 'the kept final of its own game counts once',
    );
    expect(
      teamRecordComingIn(finals, 'LV', '2026_04_KC_LV', through: true),
      '0-1-1',
    );
    expect(
      teamRecordComingIn(
        finals,
        'KC',
        '2026_05_KC_JAX',
        through: true,
        score: (away: 10, home: 20),
      ),
      '3-1-1',
      reason: 'a game the feed has not kept yet counts from its points',
    );
    expect(
      teamRecordComingIn(
        finals,
        'JAX',
        '2026_05_KC_JAX',
        through: true,
        score: (away: 10, home: 20),
      ),
      '1-0',
    );
  });

  group('the call, one at a time (4c)', () {
    Future<void> showCall(WidgetTester tester, {bool reduced = false}) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(460, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(460, 900),
              disableAnimations: reduced,
            ),
            child: Scaffold(body: HeroCallCard(reading: reading)),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
    }

    String count(WidgetTester tester) => tester
        .widget<Text>(find.byKey(const ValueKey('hero-call-count')))
        .data!;

    testWidgets('it turns to the next call on its own', (tester) async {
      await showCall(tester);
      final calls = HeroGameCard.calls(reading);
      expect(count(tester), 'The call · 1 of ${calls.length}');
      expect(find.text(calls.first.player.name), findsOneWidget);
      await tester.pump(HeroCallCard.every);
      await tester.pump(const Duration(milliseconds: 500));
      expect(count(tester), 'The call · 2 of ${calls.length}');
      expect(find.text(calls[1].player.name), findsOneWidget);
      // No team band on the call card (owner 2026-10-05).
      expect(
        find.byKey(ValueKey('hero-call-team-${reading.away}')),
        findsNothing,
      );
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('under reduced motion it stands on the call chosen', (
      tester,
    ) async {
      await showCall(tester, reduced: true);
      final calls = HeroGameCard.calls(reading);
      await tester.pump(HeroCallCard.every * 2);
      expect(count(tester), 'The call · 1 of ${calls.length}');
      // Its dots choose one.
      await tester.tap(find.byType(GestureDetector).last);
      await tester.pump();
      expect(count(tester), 'The call · ${calls.length} of ${calls.length}');
    });
  });

  group('the card turns between games', () {
    late List<ExplorerMember> others;
    setUp(() {
      final schedule = jsonDecode(
        File('assets/explorer/schedule.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      others = [
        for (final g in schedule['games'] as List)
          if (const {
            '2026_04_ATL_NO',
            '2026_04_DAL_HOU',
          }.contains((g as Map)['gameId']))
            ExplorerMember.scheduled(
              ScheduleGame.fromJson(Map<String, dynamic>.from(g)),
            ),
      ];
    });

    Future<void> showTurns(WidgetTester tester, {bool reduced = false}) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(460, 1000);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(460, 1000),
              disableAnimations: reduced,
            ),
            child: Scaffold(
              body: SingleChildScrollView(
                child: HeroRotation(
                  reading: reading,
                  bundle: bundle,
                  assets: ExplorerTestAssets(),
                  others: others,
                  readings: GameReadingRepository(assets: _RepoAssets()),
                ),
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump();
      }
    }

    testWidgets('it turns to the next game, and its dots choose one', (
      tester,
    ) async {
      await showTurns(tester);
      expect(
        find.byKey(ValueKey('hero-turn-${reading.gameId}')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('hero-turn-dot-2')), findsOneWidget);
      await tester.pump(HeroRotation.every);
      await tester.pump(HeroRotation.turn * 2);
      expect(
        find.byKey(ValueKey('hero-turn-${others.first.gameId}')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('hero-turn-dot-0')));
      await tester.pump(HeroRotation.turn * 2);
      expect(
        find.byKey(ValueKey('hero-turn-${reading.gameId}')),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a featured game under a roof waits a moment for a sky, '
        'then opens on what it has', (tester) async {
      final indoor = (await tester.runAsync(
        () => testExplorerRepository().load('2026_01_ARI_LAC'),
      ))!;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(460, 1000);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: MediaQuery(
            data: const MediaQueryData(size: Size(460, 1000)),
            child: Scaffold(
              body: SingleChildScrollView(
                child: HeroRotation(
                  reading: reading,
                  bundle: indoor,
                  assets: ExplorerTestAssets(),
                  others: others,
                  readings: GameReadingRepository(assets: _RepoAssets()),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      // A sky may still come (DAL at HOU's scene is not read yet).
      expect(find.byKey(const ValueKey('hero-turn-hold')), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      expect(find.byKey(const ValueKey('hero-turn-hold')), findsNothing);
      expect(
        find.byKey(ValueKey('hero-turn-${reading.gameId}')),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('under reduced motion it stands on the game chosen', (
      tester,
    ) async {
      await showTurns(tester, reduced: true);
      await tester.pump(HeroRotation.every * 2);
      expect(
        find.byKey(ValueKey('hero-turn-${reading.gameId}')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('hero-turn-dot-1')));
      await tester.pump();
      expect(
        find.byKey(ValueKey('hero-turn-${others.first.gameId}')),
        findsOneWidget,
      );
    });
  });

  testWidgets('the call card follows the hero: two calls of its game', (
    tester,
  ) async {
    final follow = ValueNotifier<GameReading?>(null);
    addTearDown(follow.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(460, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final other = GameReading.decode(
      jsonDecode(File('assets/reading/2026_04_ATL_NO.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(size: Size(460, 900)),
          child: Scaffold(
            body: HeroCallCard(reading: reading, follow: follow),
          ),
        ),
      ),
    );
    String count() => tester
        .widget<Text>(find.byKey(const ValueKey('hero-call-count')))
        .data!;
    // Alone, its own game's three.
    expect(count(), 'The call · 1 of 3');
    // The hero turns to another game: its first call, then its second
    // halfway through the hero's turn.
    follow.value = other;
    await tester.pump();
    final calls = HeroGameCard.calls(other);
    expect(count(), 'The call · ${other.away} @ ${other.home} · 1 of 2');
    expect(find.text(calls.first.player.name), findsOneWidget);
    await tester.pump(HeroCallCard.followed);
    await tester.pump(const Duration(milliseconds: 500));
    expect(count(), 'The call · ${other.away} @ ${other.home} · 2 of 2');
    expect(find.text(calls[1].player.name), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('a call is read by the surname, and the strongest fill in', () {
    expect(HeroGameCard.surname('Kenneth Walker III'), 'Walker');
    expect(HeroGameCard.surname('Patrick Mahomes'), 'Mahomes');
    expect(HeroGameCard.surname('Marvin Harrison Jr.'), 'Harrison');
    final json = jsonDecode(jsonEncode(raw)) as Map<String, dynamic>;
    (json['game'] as Map)['featured'] = <String>[];
    final r = GameReading.decode(json);
    final calls = HeroGameCard.calls(r);
    expect(calls, hasLength(3));
    final strongest = [
      for (final p in r.props)
        if (!p.binary) p.lean!.per100,
    ]..sort((a, b) => b.compareTo(a));
    expect(calls.map((p) => p.lean!.per100), strongest.take(3));
  });
}
