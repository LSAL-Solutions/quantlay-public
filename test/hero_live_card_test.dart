import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/landing/hero_card.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';

const _root = 'test/fixtures/live';

Map<String, dynamic> _json(String path) =>
    jsonDecode(File('$_root/$path').readAsStringSync()) as Map<String, dynamic>;

/// The landing card while its game is in play ("Live: the card the live app
/// shows, moving", 4b), on the live fixture's rerun 118 of ATL at NO.
void main() {
  late ExplorerBundle bundle;
  late GameReading reading;
  setUpAll(() async {
    bundle = await testExplorerRepository().load('2026_01_DEN_KC');
    reading = GameReading.decode(_json('reading_2026_04_ATL_NO.json'));
  });

  testWidgets('who wins now against the pregame count, the score, and what '
      'the last play did', (tester) async {
    final feed = LiveFeedRepository(
      client: MockClient((request) async {
        final path = request.url.path;
        if (!path.startsWith('/live/')) return http.Response('', 404);
        final f = File('$_root/${path.substring('/live/'.length)}');
        return f.existsSync()
            ? http.Response.bytes(f.readAsBytesSync(), 200)
            : http.Response('', 404);
      }),
      clock: () => DateTime.utc(2026, 10, 5, 18, 42),
    )..accept(_json('feed_live.json'));
    addTearDown(feed.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(460, 1000);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(460, 1000),
            disableAnimations: true,
          ),
          child: QuantlayLiveScope(
            repository: feed,
            child: Scaffold(
              body: SingleChildScrollView(
                child: HeroGameCard(
                  reading: reading,
                  bundle: bundle,
                  assets: ExplorerTestAssets(),
                  started: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    // The summary arrives over the (mock) network.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();

    final summary = _json('2026_04_ATL_NO/118.summary.json');
    final win = summary['win'] as Map;
    final score = (summary['state'] as Map)['score'] as Map;
    expect(find.text('Who wins now'), findsOneWidget);
    expect(find.text('Who wins · Before kickoff'), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('hero-live-win'))).data,
      '${win['home']}',
    );
    expect(
      find.textContaining(
        'pregame ${(summary['pregame'] as Map)['win']['home']}',
      ),
      findsOneWidget,
    );
    // The score at each side's inner edge of the header.
    expect(
      tester
          .widget<Text>(
            find.byKey(ValueKey('game-hero-score-${bundle.homeCode}')),
          )
          .data,
      '${score['home']}',
    );
    expect(
      tester
          .widget<Text>(
            find.byKey(ValueKey('game-hero-score-${bundle.awayCode}')),
          )
          .data,
      '${score['away']}',
    );
    // The play, and the engine's own words for what it did to the chance.
    expect(
      find.textContaining('Penix to London, 12 yards', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('Saints win 80 → 81', findRichText: true),
      findsOneWidget,
    );
    expect(find.textContaining('Live · '), findsOneWidget);
    // Three calls, as the other cards list: the reading's strongest, each
    // with its live count beside the pregame one.
    expect(find.text('Strongest calls · Live'), findsOneWidget);
    for (final p in HeroGameCard.calls(reading)) {
      expect(find.byKey(ValueKey('hero-card-call-${p.id}')), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
}
