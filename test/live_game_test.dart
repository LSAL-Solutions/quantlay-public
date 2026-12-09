import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quantlay/features/chat/desk_tracker.dart';
import 'package:quantlay/features/chat/elements/line_tracker.dart';
import 'package:quantlay/features/live/live_counts.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/live/live_game.dart';
import 'package:quantlay/features/live/live_now.dart';
import 'package:quantlay/features/live/live_population.dart';
import 'package:quantlay/features/picks/live_picks.dart';
import 'package:quantlay/features/picks/pick_sides.dart';
import 'package:quantlay/features/picks/picks.dart';
import 'package:quantlay/features/picks/picks_tracker.dart';
import 'package:quantlay/features/reading/game_markets.dart';
import 'package:quantlay/features/reading/game_read_view.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/reading/live_tab.dart';
import 'package:quantlay/features/reading/reading_model.dart';
import 'package:quantlay/features/live/game_result.dart';
import 'package:quantlay/features/week_analysis/week_analysis.dart';
import 'package:quantlay/platform/preferences_service.dart';
import 'package:quantlay/theme.dart';

/// The live game surfaces against the contract's fixtures
/// (test/fixtures/live, written by a seeded generator that also counts the
/// expected answers on its own, outside the app's kernel).
const _root = 'test/fixtures/live';
const _game = '2026_04_ATL_NO';

Map<String, dynamic> _json(String path) =>
    jsonDecode(File('$_root/$path').readAsStringSync()) as Map<String, dynamic>;

final _expected = _json('expected.json');
final _reading = GameReading.decode(_json('reading_$_game.json'));

/// Serves `/live/…` from the fixture folder; anything else is missing.
/// [missing] names files that are not written yet.
MockClient _server({Set<String> missing = const {}, List<String>? asked}) =>
    MockClient((request) async {
      final path = request.url.path;
      asked?.add(path);
      if (!path.startsWith('/live/')) return http.Response('', 404);
      final rel = path.substring('/live/'.length);
      final f = File('$_root/$rel');
      if (missing.contains(rel) || !f.existsSync()) {
        return http.Response('', 404);
      }
      return http.Response.bytes(f.readAsBytesSync(), 200);
    });

LiveFeedRepository _feed(http.Client client, {Map<String, dynamic>? data}) {
  final feed = LiveFeedRepository(
    client: client,
    clock: () => DateTime.utc(2026, 10, 5, 18, 42),
  );
  feed.accept(data ?? _json('feed_live.json'));
  return feed;
}

Pick _penixUnder() => Pick(
  gameId: _game,
  away: 'ATL',
  home: 'NO',
  propId: 'PASS_TOUCHDOWNS:00-0039917',
  player: 'Michael Penix Jr.',
  words: 'touchdown passes',
  line: 1.5,
  binary: false,
  side: PickSide.under,
  chance: 66,
  at: DateTime.utc(2026, 10, 5, 16),
);

Pick _noSpread() => Pick(
  gameId: _game,
  away: 'ATL',
  home: 'NO',
  propId: 'SPREAD',
  player: 'NO',
  words: 'spread',
  line: -2.5,
  binary: false,
  side: PickSide.over,
  chance: 55,
  at: DateTime.utc(2026, 10, 5, 16),
  market: PickMarket.spread,
  team: 'NO',
);

Pick _over() => Pick(
  gameId: _game,
  away: 'ATL',
  home: 'NO',
  propId: 'TOTAL',
  player: '',
  words: 'total points',
  line: 47.5,
  binary: false,
  side: PickSide.over,
  chance: 44,
  at: DateTime.utc(2026, 10, 5, 16),
  market: PickMarket.total,
);

ReaderPicks _picks(List<Pick> picks) {
  final reader = ReaderPicks(preferences: MemoryPreferencesService());
  for (final p in picks) {
    reader.pick(p);
  }
  return reader;
}

Future<LivePopulation> _population() => LivePopulation.decode(
  header: File('$_root/$_game/118.json').readAsBytesSync(),
  headerSha256:
      (_json('$_game/118.summary.json')['population'] as Map)['sha256']
          as String,
  binary: File('$_root/$_game/118.bin').readAsBytesSync(),
  gameId: _game,
  stateRevision: 118,
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Widget _host({
  required LiveFeedRepository feed,
  required ReaderPicks picks,
  required Widget child,
  ThemeData? theme,
  bool launcher = true,
}) => MaterialApp(
  theme: theme ?? QuantlayTheme.dark,
  home: QuantlayLiveScope(
    repository: feed,
    child: PicksScope(
      picks: picks,
      // A phone's shell opens the saved picks; a desktop has no launcher.
      child: launcher
          ? PicksLauncher(open: () {}, child: _page(child))
          : _page(child),
    ),
  ),
);

/// A widget whose own Semantics carries [label] (inside a button the
/// semantics tree merges it into the row's).
Finder _labelled(String label) => find.byWidgetPredicate(
  (w) => w is Semantics && w.properties.label == label,
);

Widget _page(Widget child) => Scaffold(
  body: SingleChildScrollView(padding: const EdgeInsets.all(16), child: child),
);

void main() {
  group('the contract', () {
    test('the feed reads its live map into a state per game', () {
      final feed = _feed(_server());
      addTearDown(feed.dispose);
      final entry = feed.live[_game]!;
      expect(entry.stateRevision, 118);
      expect(entry.phase, LivePhase.live);
      expect(entry.inPlay, isTrue);
      expect(entry.possession, 'AWAY');
      expect(entry.folder, '/live/$_game/');
      // A malformed entry is left out, never the whole feed with it.
      final data = _json('feed_live.json');
      (data['live'] as Map)['2026_04_X_Y'] = {'phase': 'live'};
      data['lastSuccessAt'] = '2026-10-05T18:41:50Z';
      feed.accept(data);
      expect(feed.live.keys, [_game]);
      // Everything else is read as before.
      expect(feed.scores.single.phase, GamePhase.live);
      expect(GameResult.of(feed, _game).live, isTrue);
    });

    test('the summary, a report and the final state decode', () {
      final s = LiveSummary.decode(
        _json('$_game/118.summary.json'),
        gameId: _game,
        stateRevision: 118,
      );
      expect(s.engine.name, 'hypervolume');
      expect(s.engine.provisional, isTrue);
      expect(s.winHome, _expected['winHome']);
      expect(s.state.box['00-0039917']!['PASS_TOUCHDOWNS'], 1);
      expect(s.history.first.home, 57);
      expect(s.since!.changes, hasLength(3));
      expect(
        () => LiveSummary.decode(
          _json('$_game/118.summary.json'),
          stateRevision: 119,
        ),
        throwsFormatException,
      );
      final half = LiveQuarterReport.decode(_json('$_game/reports/half.json'));
      expect(half.version, ReportVersion.half);
      expect(half.moved, hasLength(3));
      final end = LiveObservedState.decode(_json('$_game/state.json'));
      expect(end.phase, LivePhase.finalScore);
      expect(end.home, 27);
    });

    // Production 2026-10-04, IND at WAS: the live box carries no longest
    // rush, longest reception, longest completion or interceptions, so the
    // engine publishes those props with null counts and its reason; one such
    // prop threw the whole rerun away and the Live tab said none was
    // published.
    test('a prop the live box cannot count is left out, not the rerun', () {
      final json = _json('$_game/118.summary.json');
      final props = json['props'] as Map;
      final counted = props.keys.first as String;
      props['LONGEST_RUSH:00-0000000'] = {
        'line': 11.5,
        'over': null,
        'under': null,
        'soFar': null,
        'reason': 'LIVE_BOX_LACKS_LONGEST_RUSH',
      };
      final s = LiveSummary.decode(json, gameId: _game, stateRevision: 118);
      expect(s.props.containsKey('LONGEST_RUSH:00-0000000'), isFalse);
      expect(s.props.containsKey(counted), isTrue);
      expect(s.props, hasLength(props.length - 1));
      // A count that is there but is not a count in 100 still refuses.
      props['LONGEST_RUSH:00-0000000'] = {'line': 11.5, 'over': 140, 'under': 0};
      expect(
        () => LiveSummary.decode(json, gameId: _game, stateRevision: 118),
        throwsFormatException,
      );
    });

    test('words for the clock, the down and the ball', () {
      expect(
        livePeriodWords(phase: LivePhase.live, period: 3, clockSeconds: 374),
        'Q3 · 6:14',
      );
      expect(livePeriodWords(phase: LivePhase.halftime), 'Halftime');
      expect(
        downWords(
          down: 2,
          toGo: 7,
          yardline100: 66,
          offense: 'ATL',
          defense: 'NO',
        ),
        '2nd & 7 at ATL 34',
      );
      expect(
        downWords(
          down: 1,
          toGo: 6,
          yardline100: 6,
          offense: 'NO',
          defense: 'ATL',
        ),
        '1st & goal at ATL 6',
      );
      expect(possessionTeam('AWAY', home: 'NO', away: 'ATL'), 'ATL');
      expect(LiveBand.of(39), LiveBand.atRisk);
      expect(LiveBand.of(40), LiveBand.even);
      expect(LiveBand.of(59), LiveBand.even);
      expect(LiveBand.of(60), LiveBand.strong);
    });
  });

  group('counting picks on the live paths', () {
    test('each leg and the ticket count on the same paths', () async {
      final p = await _population();
      expect(p.length, _expected['N']);
      int? one(Pick pick) => p.per100([pickClause(pick)!]);
      expect(one(_penixUnder()), _expected['penixUnder']);
      expect(one(_noSpread()), _expected['noSpread']);
      expect(one(_over()), _expected['over']);
      expect(
        p.per100([
          for (final x in [_penixUnder(), _noSpread(), _over()]) pickClause(x)!,
        ]),
        _expected['ticket3'],
      );
      expect(
        p.per100([pickClause(_penixUnder())!, pickClause(_noSpread())!]),
        _expected['ticket2'],
      );
      final atl = Pick(
        gameId: _game,
        away: 'ATL',
        home: 'NO',
        propId: 'MONEYLINE',
        player: 'ATL',
        words: 'to win',
        line: 0,
        binary: false,
        side: PickSide.over,
        chance: 42,
        at: DateTime.utc(2026),
        market: PickMarket.moneyline,
        team: 'ATL',
      );
      expect(one(atl), _expected['atlMoneyline']);
    });

    test('a population whose columns were altered is refused', () async {
      final binary = File('$_root/$_game/118.bin').readAsBytesSync();
      binary[40] ^= 1;
      expect(
        LivePopulation.decode(
          header: File('$_root/$_game/118.json').readAsBytesSync(),
          headerSha256:
              (_json('$_game/118.summary.json')['population'] as Map)['sha256']
                  as String,
          binary: binary,
          gameId: _game,
          stateRevision: 118,
        ),
        throwsFormatException,
      );
    });

    // Production 2026-10-04, ARI at NYG: the state was at revision 35 and the
    // last rerun (a score) at 32. Reruns come on possessions, scores and
    // quarters, so the state runs a few plays ahead between them; the summary
    // was read against the state's revision, refused as "another state", and
    // the Live tab flickered to "No live rerun is published".
    test('a rerun a few plays behind the state is read, not refused', () async {
      final data = _json('feed_live.json');
      ((data['live'] as Map)[_game] as Map)['stateRevision'] = 121;
      final asked = <String>[];
      final feed = _feed(_server(asked: asked), data: data);
      addTearDown(feed.dispose);
      final repo = feed.liveSummaries;
      final entry = feed.live[_game]!;
      expect(entry.stateRevision, 121);
      expect(entry.summaryRevision, 118);
      repo.want(entry);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(repo.summaryFailed(entry), isFalse);
      expect(repo.summaryOf(_game)!.stateRevision, 118);
      // The state moving on again doesn't fetch the same rerun twice.
      repo.want(entry);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(asked.where((p) => p.endsWith('118.summary.json')), hasLength(1));
    });

    test('the repository reads the summary, then the paths, once', () async {
      final asked = <String>[];
      final feed = _feed(_server(asked: asked));
      addTearDown(feed.dispose);
      final repo = feed.liveSummaries;
      final entry = feed.live[_game]!;
      repo.want(entry);
      repo.want(entry);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final summary = repo.summaryOf(_game)!;
      final picks = [_penixUnder(), _noSpread(), _over()];
      // The prop at its posted line counts from the summary; the rest wait
      // for the paths.
      var ticket = liveTicket(picks: picks, summary: summary, repository: repo);
      expect(ticket.legs.first.now, _expected['penixUnder']);
      expect(ticket.legs[1].counting, isTrue);
      expect(ticket.counting, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      ticket = liveTicket(picks: picks, summary: summary, repository: repo);
      expect(ticket.legs[1].now, _expected['noSpread']);
      expect(ticket.legs[2].now, _expected['over']);
      expect(ticket.now, _expected['ticket3']);
      expect(ticket.weakest!.pick.propId, 'TOTAL');
      expect(
        asked.where((p) => p.endsWith('.summary.json')),
        hasLength(1),
        reason: 'one read per revision',
      );
      expect(asked.where((p) => p.endsWith('118.bin')), hasLength(1));
    });

    test('a phone keeps the numbers and lets the paths go', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final asked = <String>[];
      final feed = _feed(_server(asked: asked));
      addTearDown(feed.dispose);
      final repo = feed.liveSummaries;
      repo.want(feed.live[_game]!);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final summary = repo.summaryOf(_game)!;
      final two = [_noSpread(), _over()];
      liveTicket(picks: two, summary: summary, repository: repo);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      var ticket = liveTicket(picks: two, summary: summary, repository: repo);
      expect(ticket.legs.first.now, _expected['noSpread']);
      expect(ticket.legs.last.now, _expected['over']);
      expect(asked.where((p) => p.endsWith('118.bin')), hasLength(1));
      // The same counts again are numbers: no read.
      ticket = liveTicket(picks: two, summary: summary, repository: repo);
      expect(asked.where((p) => p.endsWith('118.bin')), hasLength(1));
      // A new pick asks the paths once more.
      final three = [_penixUnder(), ...two];
      ticket = liveTicket(picks: three, summary: summary, repository: repo);
      expect(ticket.counting, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      ticket = liveTicket(picks: three, summary: summary, repository: repo);
      expect(ticket.now, _expected['ticket3']);
      expect(asked.where((p) => p.endsWith('118.bin')), hasLength(2));
    });

    test('check B: the offer as a share of the payout beside the sims', () {
      CashOutComparison? b(String offer, String payout, int sims) =>
          CashOutComparison.of(offer: offer, payout: payout, sims: sims);
      expect(b(r'$18.00', r'$100.00', 12)!.share, 18);
      expect(b(r'$18.00', r'$100.00', 12)!.words, 'above');
      expect(b('15', '100', 12)!.words, 'about the same as');
      expect(b('9', '100', 12)!.words, 'about the same as');
      expect(b('8', '100', 12)!.words, 'below');
      expect(b('16', '100', 12)!.words, 'above');
      expect(b('1,250', '10,000', 12)!.share, 13);
      expect(
        b('40', '100', 12)!.sentence,
        'The offer is above what the sims give this ticket.',
      );
      expect(b('', '100', 12), isNull);
      expect(b('10', '0', 12), isNull);
      expect(b('abc', '100', 12), isNull);
    });

    test('picks settle from the final score and the final box', () {
      final end = LiveObservedState.decode(_json('$_game/state.json'));
      final settlement = pickSettlement(finalState: end);
      expect(settlement!.home, 27);
      expect(settlement.periods, hasLength(4));
      // Penix threw 2: the under lost; the Saints won by 7: −2.5 covered;
      // 47 points: the over at 47.5 lost.
      expect(pickState(_penixUnder(), settlement), PickState.lost);
      expect(pickState(_noSpread(), settlement), PickState.won);
      expect(pickState(_over(), settlement), PickState.lost);
      // A player the box does not name waits for the reading's backstop.
      final kamara = Pick(
        gameId: _game,
        away: 'ATL',
        home: 'NO',
        propId: 'ANYTIME_TD:00-0033906',
        player: 'Alvin Kamara',
        words: 'touchdown',
        line: .5,
        binary: true,
        side: PickSide.over,
        chance: 40,
        at: DateTime.utc(2026),
      );
      expect(pickState(kamara, settlement), PickState.open);
    });
  });

  group('the Live tab', () {
    for (final (name, size, wide) in [
      ('phone', const Size(390, 2600), false),
      ('desktop', const Size(1280, 1600), true),
    ]) {
      testWidgets('reads the live summary on a $name', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final feed = _feed(_server());
        addTearDown(feed.dispose);
        final picks = _picks([_penixUnder(), _noSpread(), _over()]);
        await tester.pumpWidget(
          _host(
            feed: feed,
            picks: picks,
            launcher: !wide,
            child: LiveTab(
              reading: _reading,
              wide: wide,
              result: GameResult.of(feed, _game),
              onOpenProp: (_) {},
              onShow: (_) {},
            ),
          ),
        );
        await _settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('live-tab')), findsOneWidget);
        // The state header.
        expect(find.text('Live (provisional) · Q3 · 6:14'), findsOneWidget);
        expect(find.text('17'), findsWidgets);
        expect(find.text('10'), findsWidgets);
        expect(
          find.textContaining('Falcons ball', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('2nd & 7 at ATL 34', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.text('Last play: Penix to London, 12 yards.'),
          findsOneWidget,
        );
        expect(find.textContaining('Provisional until'), findsOneWidget);
        // Who wins now, with its history and before kickoff.
        expect(find.text('Who wins now'), findsOneWidget);
        expect(find.text('Saints, pulling away'), findsOneWidget);
        expect(
          find.bySemanticsLabel('${_expected['winHome']} in 100'),
          findsWidgets,
        );
        expect(
          find.textContaining('Before kickoff: Saints 57/100.'),
          findsOneWidget,
        );
        // The sims' lines now beside before kickoff.
        expect(find.text('Lines, re-simulated'), findsOneWidget);
        expect(find.text('NO −7'), findsOneWidget);
        expect(find.text('NO −2.5'), findsOneWidget);
        expect(find.text('47.5'), findsOneWidget);
        // The reader's picks counted live, and the ticket on the same paths.
        expect(find.text('Your picks in this game'), findsOneWidget);
        expect(
          find.bySemanticsLabel(
            RegExp('NO −2.5 spread: ${_expected['noSpread']} in 100 live sims'),
          ),
          findsOneWidget,
        );
        if (wide) {
          // No saved-picks sheet on a desktop: the ticket and the check are
          // here.
          expect(find.byKey(const ValueKey('live-ticket')), findsOneWidget);
          expect(
            find.byKey(const ValueKey('hold-or-cash-out')),
            findsOneWidget,
          );
        } else {
          expect(
            find.text(
              'Your 3-leg ticket wins in ${_expected['ticket3']}/100 live sims',
            ),
            findsOneWidget,
          );
          expect(find.byKey(const ValueKey('hold-or-cash-out')), findsNothing);
        }
        // What the last rerun moved; the Desk's latest report.
        expect(find.text('Since the last possession'), findsOneWidget);
        expect(find.text('Report · As of halftime'), findsOneWidget);
        expect(
          find.text('The light boxes held, and the Saints lead by 7'),
          findsOneWidget,
        );
        expect(find.textContaining('Next at the end of Q3'), findsOneWidget);
      });
    }

    testWidgets('waits on the pregame overview until a rerun is published', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final data = _json('feed_live.json')..remove('live');
      final feed = _feed(_server(), data: data);
      addTearDown(feed.dispose);
      await tester.pumpWidget(
        _host(
          feed: feed,
          picks: _picks(const []),
          child: LiveTab(
            reading: _reading,
            wide: false,
            result: GameResult.of(feed, _game),
            onOpenProp: (_) {},
            onShow: (_) {},
          ),
        ),
      );
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.textContaining('No live rerun is published'), findsOneWidget);
      // The pregame overview; its who wins hangs under the page's hero now
      // (owner 2026-10-11), outside this tab.
      expect(find.text('Where the edge is'), findsOneWidget);
    });
  });

  group('saved picks in a live game', () {
    testWidgets('count live, as a ticket, with the hold-or-cash-out check', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final feed = _feed(_server());
      addTearDown(feed.dispose);
      final picks = _picks([_penixUnder(), _noSpread(), _over()]);
      await tester.pumpWidget(
        _host(
          feed: feed,
          picks: picks,
          child: PicksTracker(
            readingOf: (_) async => _reading,
            onOpenGame: (_) {},
          ),
        ),
      );
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Live · Q3 · 6:14 · 10–17'), findsOneWidget);
      expect(find.byKey(const ValueKey('live-ticket')), findsOneWidget);
      expect(find.text('Ticket · 3 legs · Same game'), findsOneWidget);
      // A: win-only, the default.
      expect(
        find.textContaining(
          'Your ticket wins in ${_expected['ticket3']} of 100 live sims',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('What decides it:'), findsOneWidget);
      // B: the reader's offer, compared on the device.
      await tester.tap(find.text('With your offer'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('cash-out-offer')),
        '18',
      );
      await tester.enterText(
        find.byKey(const ValueKey('cash-out-payout')),
        '100',
      );
      await tester.pump();
      final t = _expected['ticket3'] as int;
      final words = (18 - t).abs() <= 3
          ? 'about the same as'
          : 18 > t
          ? 'above'
          : 'below';
      expect(
        find.text('The offer is $words what the sims give this ticket.'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('18 in 100'), findsOneWidget);
      // Nothing typed is kept: the stored picks carry no offer.
      expect(
        picks.all.map((p) => jsonEncode(p.toJson())).join(),
        isNot(contains('18')),
      );
    });

    testWidgets('settle the moment the game ends', (tester) async {
      tester.view.physicalSize = const Size(390, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final data = _json('feed_live.json');
      final live = (data['live'] as Map)[_game] as Map;
      live['phase'] = 'final';
      live['stateRevision'] = 181;
      data['scores'] = [];
      data['finals'] = {
        _game: [20, 27, 'Final'],
      };
      final feed = _feed(_server(), data: data);
      addTearDown(feed.dispose);
      final picks = _picks([_penixUnder(), _noSpread(), _over()]);
      await tester.pumpWidget(
        _host(
          feed: feed,
          picks: picks,
          child: PicksTracker(
            readingOf: (_) async => _reading,
            onOpenGame: (_) {},
          ),
        ),
      );
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Final 20–27'), findsOneWidget);
      expect(find.text('Won'), findsOneWidget);
      expect(find.text('Lost'), findsNWidgets(2));
    });
  });

  group('picks made during the game', () {
    test('a live pick keeps its revision and clock through storage', () {
      final live = _penixUnder().pickedLive(
        chance: 47,
        at: (stateRevision: 118, clock: 'Q3 6:14'),
      );
      expect(live.atWords, 'Picked live at Q3 6:14 · 47/100');
      expect(live.chanceWords, 'Picked live at Q3 6:14 · 47/100');
      final back = Pick.fromJson(jsonDecode(jsonEncode(live.toJson())))!;
      expect(back.liveAt, (stateRevision: 118, clock: 'Q3 6:14'));
      expect(back.chance, 47);
      // A pick saved before live picks, or with a damaged stamp, still
      // loads: made pregame.
      final old = _penixUnder().toJson()..remove('liveAt');
      expect(Pick.fromJson(old)!.liveAt, isNull);
      expect(Pick.fromJson(old)!.atWords, 'Picked at 66/100');
      final damaged = live.toJson()..['liveAt'] = {'clock': 3};
      expect(Pick.fromJson(damaged)!.liveAt, isNull);
    });

    test(
      'stamping takes the live count now, from the summary or the paths',
      () async {
        final feed = _feed(_server());
        addTearDown(feed.dispose);
        feed.liveSummaries.want(feed.live[_game]!);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        final ctxFree = LiveNow(
          entry: feed.live[_game]!,
          repository: feed.liveSummaries,
          summary: feed.liveSummaries.summaryOf(_game),
        );
        expect(ctxFree.clock, 'Q3 6:14');
        final prop = await ctxFree.stamp(_penixUnder());
        expect(prop.chance, _expected['penixUnder']);
        expect(prop.liveAt!.stateRevision, 118);
        final spread = await ctxFree.stamp(_noSpread());
        expect(spread.chance, _expected['noSpread']);
        expect(
          spread.atWords,
          'Picked live at Q3 6:14 · ${_expected['noSpread']}/100',
        );
      },
    );

    test(
      'a ticket mixing pregame and live legs keeps each leg its own',
      () async {
        final feed = _feed(_server());
        addTearDown(feed.dispose);
        final repo = feed.liveSummaries..want(feed.live[_game]!);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        final summary = repo.summaryOf(_game)!;
        final mixed = [
          _penixUnder(),
          _noSpread().pickedLive(
            chance: 80,
            at: (stateRevision: 104, clock: 'Q3 10:11'),
          ),
        ];
        liveTicket(picks: mixed, summary: summary, repository: repo);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        final t = liveTicket(picks: mixed, summary: summary, repository: repo);
        expect(t.now, _expected['ticket2']);
        expect(t.atPick, isNull, reason: 'no one count "when you made it"');
        expect(t.legs.first.atPick, 66);
        expect(t.legs.last.atPick, 80);
      },
    );

    testWidgets('a side picked while live keeps its live count', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final feed = _feed(_server());
      addTearDown(feed.dispose);
      final picks = _picks(const []);
      final prop = _reading.prop('PASS_TOUCHDOWNS:00-0039917')!;
      await tester.pumpWidget(
        _host(
          feed: feed,
          picks: picks,
          child: PickSides(reading: _reading, prop: prop),
        ),
      );
      await _settle(tester);
      final label = 'Under 1.5 · ${_expected['penixUnder']} in 100 live';
      expect(find.text(label), findsOneWidget);
      expect(
        find.textContaining('keeps its live count at Q3 6:14'),
        findsOneWidget,
      );
      await tester.tap(find.text(label));
      await _settle(tester);
      final saved = picks.of(_game, prop.id)!;
      expect(saved.liveAt, (stateRevision: 118, clock: 'Q3 6:14'));
      expect(saved.chance, _expected['penixUnder']);
    });

    testWidgets('pregame chips are as they were', (tester) async {
      final data = _json('feed_live.json')..remove('live');
      final feed = _feed(_server(), data: data);
      addTearDown(feed.dispose);
      final prop = _reading.prop('PASS_TOUCHDOWNS:00-0039917')!;
      await tester.pumpWidget(
        _host(
          feed: feed,
          picks: _picks(const []),
          child: PickSides(reading: _reading, prop: prop),
        ),
      );
      await _settle(tester);
      expect(
        find.text('Under 1.5 · ${prop.lean!.under} in 100'),
        findsOneWidget,
      );
      expect(find.textContaining('live'), findsNothing);
    });
  });

  group('the chat tracker card', () {
    Map<String, Object?> spreadPart() => {
      'id': 't1',
      'game_id': _game,
      'game_label': 'ATL at NO',
      'market': 'spread',
      'side': 'NO',
      'line': -2.5,
      'per100': 55,
      'status': 'saved',
    };
    Widget card(Map<String, Object?> p) => TrackedLineBuilder(
      props: p,
      accepted: true,
      readings: null,
      builder: (context, line) => LineTrackerCard(line: line, accepted: true),
    );

    testWidgets('shows the live count beside the count at proposal', (
      tester,
    ) async {
      final feed = _feed(_server());
      addTearDown(feed.dispose);
      await tester.pumpWidget(
        _host(
          feed: feed,
          picks: _picks([_noSpread()]),
          child: card(spreadPart()),
        ),
      );
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Live · Q3 6:14'), findsOneWidget);
      expect(
        _labelled(
          'Live, Q3 6:14: ${_expected['noSpread']} in 100 live sims, 55 in 100 when proposed',
        ),
        findsOneWidget,
      );
    });

    testWidgets('settles by the Saved picks path the moment the game ends', (
      tester,
    ) async {
      final data = _json('feed_live.json');
      final live = (data['live'] as Map)[_game] as Map;
      live['phase'] = 'final';
      live['stateRevision'] = 181;
      data['scores'] = [];
      data['finals'] = {
        _game: [20, 27, 'Final'],
      };
      final feed = _feed(_server(), data: data);
      addTearDown(feed.dispose);
      final prop = {
        'id': 't2',
        'game_id': _game,
        'game_label': 'ATL at NO',
        'market': 'PASS_TOUCHDOWNS:00-0039917',
        'player': 'Michael Penix Jr.',
        'words': 'touchdown passes',
        'side': 'under',
        'line': 1.5,
        'per100': 66,
        'status': 'kickoff',
      };
      await tester.pumpWidget(
        _host(
          feed: feed,
          picks: _picks([_noSpread(), _penixUnder()]),
          child: Column(children: [card(spreadPart()), card(prop)]),
        ),
      );
      await _settle(tester);
      expect(tester.takeException(), isNull);
      // NO won by 7: −2.5 won; Penix threw 2 in the final box: the under lost.
      expect(find.text('Won'), findsOneWidget);
      expect(find.text('Lost'), findsOneWidget);
    });
  });

  group('the Props tab while live', () {
    testWidgets('a line carries its live count and his number so far', (
      tester,
    ) async {
      final prop = _reading.prop('PASS_TOUCHDOWNS:00-0039917')!;
      final summary = LiveSummary.decode(_json('$_game/118.summary.json'));
      for (final live in [summary.props[prop.id], null]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: QuantlayTheme.dark,
            home: Scaffold(
              body: PropRow(prop: prop, onOpen: () {}, live: live),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        if (live != null) {
          expect(
            find.text('touchdown passes · 1.5 · so far 1'),
            findsOneWidget,
          );
          expect(find.text('live'), findsOneWidget);
          expect(_labelled('${live.under} in 100'), findsOneWidget);
        } else {
          // Before kickoff the row is the reading's alone.
          expect(find.text('touchdown passes · 1.5'), findsOneWidget);
          expect(find.text('live'), findsNothing);
        }
      }
    });

    testWidgets('the Live tab links to every prop, re-simulated', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final feed = _feed(_server());
      addTearDown(feed.dispose);
      GameTab? shown;
      await tester.pumpWidget(
        _host(
          feed: feed,
          picks: _picks(const []),
          child: LiveTab(
            reading: _reading,
            wide: false,
            result: GameResult.of(feed, _game),
            onOpenProp: (_) {},
            onShow: (t) => shown = t,
          ),
        ),
      );
      await _settle(tester);
      await tester.ensureVisible(find.byKey(const ValueKey('live-props-link')));
      await tester.tap(find.byKey(const ValueKey('live-props-link')));
      expect(shown, GameTab.props);
    });
  });

  group('the Report tab once the game is under way', () {
    testWidgets('offers the written versions and reads the newest', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final feed = _feed(_server());
      addTearDown(feed.dispose);
      String? asOf;
      await tester.pumpWidget(
        _host(
          feed: feed,
          picks: _picks(const []),
          child: StatefulBuilder(
            builder: (context, setState) => GameReadTab(
              reading: _reading,
              repository: WeekAnalysisRepository(
                assets: DefaultAssetBundle.of(context),
              ),
              onOpenProp: (_) {},
              onOpenPlayer: (_) {},
              onNumbers: () {},
              asOf: asOf,
              onChoose: (v) => setState(() => asOf = v),
            ),
          ),
        ),
      );
      await _settle(tester);
      expect(tester.takeException(), isNull);
      ChoiceChip chip(String name) => tester.widget<ChoiceChip>(
        find.byKey(ValueKey('report-version-$name')),
      );
      expect(chip('pregame').onSelected, isNotNull);
      expect(chip('q1').onSelected, isNotNull);
      expect(chip('half').selected, isTrue);
      expect(chip('q3').onSelected, isNull);
      expect(chip('finalScore').onSelected, isNull);
      expect(find.text('Q3 · soon'), findsOneWidget);
      expect(
        find.text('The light boxes held, and the Saints lead by 7'),
        findsOneWidget,
      );
      expect(find.text('What moved since kickoff'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('report-version-q1')));
      await _settle(tester);
      expect(
        find.text('A field goal each way, and the Saints a touch ahead'),
        findsOneWidget,
      );
    });
  });

  testWidgets('the ticket card and the bar draw on a phone in light', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ticket = LiveTicket(
      legs: [
        LiveLeg(pick: _penixUnder(), now: 81),
        LiveLeg(pick: _over(), now: 22),
      ],
      now: 12,
      atPick: 16,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              LivePickRow(
                leg: ticket.legs.first,
                soFar: 'touchdown passes: 1 so far',
              ),
              LiveTicketCard(ticket: ticket),
              HoldOrCashOut(ticket: ticket),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(
      find.text(
        'Your ticket wins in 12 of 100 live sims, down from 16 when you made it.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('12/100 when you made it'), findsNothing);
    expect(find.textContaining('16/100 when you made it'), findsOneWidget);
    expect(find.text('At risk'), findsOneWidget);
    expect(find.text('under 40'), findsOneWidget);
  });
}
