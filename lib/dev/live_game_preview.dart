import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../features/live/game_result.dart';
import '../features/live/live_feed.dart';
import '../features/picks/picks.dart';
import '../features/picks/picks_tracker.dart';
import '../features/reading/game_read_view.dart';
import '../features/reading/game_reading.dart';
import '../features/reading/live_tab.dart';
import '../features/week_analysis/week_analysis.dart';
import '../platform/preferences_service.dart';
import '../theme.dart';
import 'live_game_fixture.dart';

/// Isolated visual fixture of the live game surfaces (the Live tab, saved
/// picks counted live with the ticket and the hold-or-cash-out check, the
/// Report tab's versions), never connected to the app-owned feed: its own
/// feed and live files are the contract's fixtures (live_game_fixture.dart,
/// from test/fixtures/live), served from memory. Three sample picks on
/// 2026_04_ATL_NO; nothing is stored.
class LiveGamePreview extends StatefulWidget {
  const LiveGamePreview({super.key});
  @override
  State<LiveGamePreview> createState() => _LiveGamePreviewState();
}

class _LiveGamePreviewState extends State<LiveGamePreview> {
  static const game = '2026_04_ATL_NO';
  late final feed = LiveFeedRepository(
    client: MockClient(_serve),
    clock: () => DateTime.utc(2026, 10, 5, 18, 42),
  );
  final picks = ReaderPicks(preferences: MemoryPreferencesService());
  GameReading? reading;
  String? error;
  bool finished = false;
  String? asOf;

  static Future<http.Response> _serve(http.Request request) async {
    final path = request.url.path;
    final rel = path.startsWith('/live/') ? path.substring(6) : path;
    if (rel == '$game/118.bin') {
      return http.Response.bytes(base64Decode(liveFixtureColumns), 200);
    }
    final text = liveFixtureFiles[rel];
    return text == null
        ? http.Response('', 404)
        : http.Response.bytes(utf8.encode(text), 200);
  }

  @override
  void initState() {
    super.initState();
    publish();
    for (final p in _samplePicks()) {
      picks.pick(p);
    }
    rootBundle
        .loadString('assets/reading/$game.json')
        .then(
          (text) => GameReading.decode(
            jsonDecode(text) as Map<String, dynamic>,
            gameId: game,
          ),
        )
        .then(
          (r) => mounted ? setState(() => reading = r) : null,
          onError: (Object e) => mounted ? setState(() => error = '$e') : null,
        );
  }

  /// Each snapshot a second after the last, so the feed takes it.
  var _published = 0;

  /// The fixture feed, in play or at its final.
  void publish() {
    final data = jsonDecode(liveFixtureFeed) as Map<String, dynamic>;
    data['lastSuccessAt'] = DateTime.utc(
      2026,
      10,
      5,
      18,
      41,
      40 + _published++,
    ).toIso8601String();
    if (finished) {
      final live = (data['live'] as Map)[game] as Map;
      live['phase'] = 'final';
      live['stateRevision'] = 181;
      data['scores'] = [];
      data['finals'] = {
        game: [20, 27, 'Final'],
      };
    }
    feed.accept(data);
  }

  static List<Pick> _samplePicks() {
    final at = DateTime.utc(2026, 10, 5, 16);
    Pick board(
      PickMarket market,
      String propId,
      String words,
      double line,
      int chance, {
      String? team,
    }) => Pick(
      gameId: game,
      away: 'ATL',
      home: 'NO',
      propId: propId,
      player: team ?? '',
      words: words,
      line: line,
      binary: false,
      side: PickSide.over,
      chance: chance,
      at: at,
      market: market,
      team: team,
    );
    return [
      Pick(
        gameId: game,
        away: 'ATL',
        home: 'NO',
        propId: 'PASS_TOUCHDOWNS:00-0039917',
        player: 'Michael Penix Jr.',
        words: 'touchdown passes',
        line: 1.5,
        binary: false,
        side: PickSide.under,
        chance: 66,
        at: at,
      ),
      // A leg picked during the game: it keeps its live count and clock.
      board(
        PickMarket.spread,
        'SPREAD',
        'spread',
        -2.5,
        55,
        team: 'NO',
      ).pickedLive(chance: 80, at: (stateRevision: 104, clock: 'Q3 10:11')),
      board(PickMarket.total, 'TOTAL', 'total points', 47.5, 44),
    ];
  }

  @override
  void dispose() {
    feed.dispose();
    picks.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = reading;
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    Widget heading(String text) =>
        Text(text, style: context.qlText.labelMedium);
    return QuantlayLiveScope(
      repository: feed,
      child: PicksScope(
        picks: picks,
        child: PicksLauncher(
          open: () {},
          child: Scaffold(
            appBar: AppBar(title: const Text('Live game preview')),
            body: r == null
                ? Center(child: Text(error ?? 'Reading the fixture game…'))
                : ListenableBuilder(
                    listenable: feed,
                    builder: (context, _) => ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Text(
                          'Sample data · Isolated preview · the live contract’s '
                          'fixtures on 64 seeded paths',
                          style: context.qlText.labelMedium,
                        ),
                        const SizedBox(height: 12),
                        SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(value: false, label: Text('In play')),
                            ButtonSegment(value: true, label: Text('Final')),
                          ],
                          selected: {finished},
                          onSelectionChanged: (v) {
                            setState(() => finished = v.first);
                            publish();
                          },
                        ),
                        const SizedBox(height: 24),
                        if (!finished) ...[
                          heading('Live tab'),
                          const SizedBox(height: 12),
                          LiveTab(
                            reading: r,
                            wide: wide,
                            result: GameResult.of(feed, game),
                            onOpenProp: (_) {},
                            onShow: (_) {},
                          ),
                          const SizedBox(height: 32),
                        ],
                        heading('Saved picks'),
                        const SizedBox(height: 12),
                        PicksTracker(
                          readingOf: (_) async => r,
                          onOpenGame: (_) {},
                        ),
                        const SizedBox(height: 32),
                        heading('Report tab'),
                        const SizedBox(height: 12),
                        GameReadTab(
                          reading: r,
                          repository: WeekAnalysisRepository(
                            assets: rootBundle,
                          ),
                          onOpenProp: (_) {},
                          onOpenPlayer: (_) {},
                          onNumbers: () {},
                          asOf: asOf,
                          onChoose: (v) => setState(() => asOf = v),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
