import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/homepage/slate_schedule.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/reading/alternates_heat.dart' show AlternatesHeatMap;
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/reading/game_reading_repository.dart';
import 'package:quantlay/features/reading/reading_sections.dart' show EdgeList;
import 'package:quantlay/features/week/week_board.dart';
import 'package:quantlay/features/week/week_field.dart' show WeekField;
import 'package:quantlay/features/week/week_page.dart';
import 'package:quantlay/layout/compact_layout.dart' show QCompactInfoButton;
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/team_crest.dart' show QCrestMark;

import 'live_feed_test.dart' show envelope, score;

/// The repo's own published files, as the site serves them.
class _RepoAssets extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    final f = File(key);
    if (!f.existsSync()) throw StateError('Missing asset: $key');
    return ByteData.sublistView(Uint8List.fromList(f.readAsBytesSync()));
  }
}

/// This week (owner 2026-10-05, the board's "This week: the games feed"),
/// on the repo's week 4: its schedule and its published readings.
void main() {
  late List<ExplorerMember> members;

  setUpAll(() {
    final schedule = jsonDecode(
      File('assets/explorer/schedule.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    members = [
      for (final g in schedule['games'] as List)
        if ((g as Map)['week'] == 4)
          ExplorerMember.scheduled(
            ScheduleGame.fromJson(Map<String, dynamic>.from(g)),
            currentMatchup: true,
          ),
    ];
  });

  test('a game on the week: who wins, the total against its line', () {
    final r = GameReading.decode(
      jsonDecode(File('assets/reading/2026_04_KC_LV.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    final s = WeekGameSummary.of(r);
    final lead = r.game.win[r.away]! > r.game.win[r.home]! ? r.away : r.home;
    expect(s.favourite, lead);
    expect(s.favouriteWin, r.game.win[lead]);
    expect(s.line, r.game.board?.total);
    // Each of the twenty dots is 5 of 100 sims: those past the line.
    final dots = r.game.total!.dots!;
    expect(s.over, dots.where((d) => d > s.line!).length * 5);
    expect(s.lines, r.propsRef?.lines?.props ?? r.props.length);
  });

  // Owner 2026-10-15 ("why 404 props?"): the backend's summary carries no rows, so the card counted every forecast
  // prop and called every game's strongest call 0 in 100. It counts the priced props (the Props tab's list) and reads
  // the strong calls from the summary's leans at those lines.
  test("a backend summary: the priced props and the leans at their lines", () {
    final r = GameReading.decode(
      jsonDecode(File('assets/reading/2026_04_KC_LV.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    final summary = GameReading(
      gameId: r.gameId, season: r.season, week: r.week, home: r.home, away: r.away, sims: r.sims,
      populationSha256: r.populationSha256, game: r.game, props: const [], teams: r.teams, record: r.record,
      gaps: r.gaps, propsCount: 404,
      propsRef: const ReadingPropsRef(key: 'f', forecastDigest: 'd', horizon: 'fullGame', propsCount: 404,
          lines: LineCoverage(players: 44, props: 211, leans: [55, 70, 92, 100, 64])),
    );
    final s = WeekGameSummary.of(summary);
    expect(s.lines, 211);
    expect(s.strong, 3);
    expect(s.strongest, 100);
  });

  Future<void> show(
    WidgetTester tester, {
    double width = 400,
    LiveFeedRepository? feed,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 2400);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 2400),
            disableAnimations: true,
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Builder(
                builder: (context) {
                  final page = WeekPage(
                    week: WeekOnPage(
                      season: 2026,
                      week: 4,
                      featured: '2026_04_KC_LV',
                      members: members,
                    ),
                    readings: GameReadingRepository(assets: _RepoAssets()),
                    onOpenGame: opened.add,
                    onPastWeeks: () {},
                  );
                  return feed == null
                      ? page
                      : QuantlayLiveScope(repository: feed, child: page);
                },
              ),
            ),
          ),
        ),
      ),
    );
    // The summaries come one game at a time.
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }
  }

  Finder rowOf(String id) => find.byKey(ValueKey('week-row-$id'));

  testWidgets('on a phone the week is a field: turf down the page\'s edge, '
      'edge to edge, each kickoff a yard line', (tester) async {
    await show(tester);
    expect(find.byType(WeekField), findsOneWidget);
    expect(find.byKey(const ValueKey('week-scene')), findsNothing);
    // Out of the page's margins to the screen's edge.
    final first = find.byKey(const ValueKey('week-field-0'));
    expect(tester.getRect(first).left, 0);
    expect(tester.getSize(first).width, 400);
    expect(find.text('Week 4'), findsOneWidget);
    // One yard line per kickoff, in kickoff order.
    final kickoffs = {
      for (final m in members)
        if (m.kickoff case final at?) SlateSchedule.slotLabel(at),
    };
    expect(
      find.byWidgetPredicate((w) => '${w.key}'.contains("'week-field-")),
      findsNWidgets(kickoffs.length),
    );
    // What the week holds, under its title.
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('week-words'))).data,
      startsWith('${members.length} games'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a game under way or over keeps its kickoff on the field, in '
      'time order, the one in play marked', (tester) async {
    final first = ([...members]..sort((a, b) => a.kickoff!.compareTo(b.kickoff!))).first;
    final now = first.kickoff!.add(const Duration(minutes: 40));
    final feed = LiveFeedRepository(clock: () => now);
    addTearDown(feed.dispose);
    // The scoreboard holds the first game in play, with no kickoff of its own.
    feed.accept(envelope(at: now.toIso8601String(), scores: [
      {
        ...score(),
        'gameId': first.gameId,
        'away': first.awayCode,
        'home': first.homeCode,
        'updatedAt': now.toIso8601String(),
      },
    ]));
    await show(tester, feed: feed);
    final kickoffs = {
      for (final m in members)
        if (m.kickoff case final at?) SlateSchedule.slotLabel(at),
    };
    expect(
      find.byWidgetPredicate((w) => '${w.key}'.contains("'week-field-")),
      findsNWidgets(kickoffs.length),
    );
    // The first kickoff still leads, under its day, and says it is live.
    final local = SlateSchedule.local(first.kickoff!);
    final time = SlateSchedule.timeLabel(local);
    final lead = find.byKey(const ValueKey('week-field-0'));
    expect(find.descendant(of: lead, matching: find.text(time)), findsOneWidget);
    expect(find.descendant(of: lead, matching: find.text('LIVE')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide, the same timeline, its games side by side under the editorial title and the help '
      '(owner 2026-10-22: the redesign "was for both mobile and desktop"; the desktop "needs a better layout")', (
    tester,
  ) async {
    await show(tester, width: 1200);
    expect(find.byType(WeekField), findsOneWidget);
    expect(find.text('Week 4'), findsOneWidget);
    expect(find.byType(QCompactInfoButton), findsOneWidget);
    // The games at one kickoff share a line, none stretched across the page.
    final rows = [for (final m in members) rowOf(m.gameId)];
    final tops = [for (final row in rows) tester.getTopLeft(row).dy];
    expect(tops.toSet().length, lessThan(tops.length), reason: 'a kickoff\'s games side by side');
    for (final row in rows) {
      expect(tester.getSize(row).width, lessThan(600), reason: 'a card, not a row across the page');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('every game on one scroll, by kickoff, the featured one too', (
    tester,
  ) async {
    await show(tester);
    expect(find.text('Week 4'), findsOneWidget);
    // Nothing is in play: no status pills (owner 2026-10-06).
    expect(find.byKey(const ValueKey('week-filter')), findsNothing);
    // The kicker is the way to earlier weeks, as a game page's is.
    expect(find.byKey(const ValueKey('week-earlier')), findsOneWidget);
    // No Game of the week of its own (owner 2026-10-15: "remove the game of
    // the week make it the same as the others").
    expect(find.byKey(const ValueKey('week-game-of-the-week')), findsNothing);
    expect(find.text('GAME OF THE WEEK'), findsNothing);
    // Every game is a compact row: its two teams' crests, the bar between
    // them in their colours.
    for (final m in members) {
      expect(rowOf(m.gameId), findsOneWidget, reason: m.gameId);
      expect(
        find.descendant(of: rowOf(m.gameId), matching: find.byType(QCrestMark)),
        findsNWidgets(2),
        reason: m.gameId,
      );
      expect(
        find.descendant(of: rowOf(m.gameId), matching: find.text(m.awayCode)),
        findsOneWidget,
        reason: m.gameId,
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('the week\'s featured game is a row like the others', (
    tester,
  ) async {
    await show(tester);
    expect(rowOf('2026_04_KC_LV'), findsOneWidget);
    expect(find.byKey(const ValueKey('week-gotw-why')), findsNothing);
    expect(find.byKey(const ValueKey('week-gotw-badge')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('quick look on a row: opens at the edge, switches, folds', (
    tester,
  ) async {
    await show(tester);
    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump();
      }
    }

    final id = members.first.gameId;
    final row = rowOf(id);
    Finder inRow(Finder f) => find.descendant(of: row, matching: f);
    Finder look(String name) => find.byKey(ValueKey('week-quick-$id-$name'));
    // Closed on load: nothing of the quick look is on the row.
    expect(inRow(find.byKey(const ValueKey('week-quick-switch'))), findsNothing);
    expect(look('edge'), findsNothing);
    // A tap opens the edge on the row's own card, the toggle and the way into
    // the game at its head.
    await tester.tap(inRow(find.byType(InkWell)).first);
    await settle();
    expect(inRow(find.byKey(const ValueKey('week-quick-switch'))), findsOneWidget);
    expect(inRow(find.byKey(const ValueKey('week-quick-open'))), findsOneWidget);
    expect(look('edge'), findsOneWidget);
    expect(inRow(find.byType(EdgeList)), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('week-quick-tipping')));
    await tester.pump();
    // The other look crossfades in over the last (owner 2026-10-17), which
    // has gone once its fade is out.
    expect(look('tipping'), findsOneWidget);
    expect(look('edge'), findsOneWidget);
    await tester.pump(QuantlayMotion.reveal);
    expect(look('tipping'), findsOneWidget);
    expect(look('edge'), findsNothing);
    // The game's props at their other lines, as a heat map (owner
    // 2026-10-18).
    await tester.tap(find.byKey(const ValueKey('week-quick-lines')));
    await tester.pump();
    await tester.pump(QuantlayMotion.reveal);
    expect(look('lines'), findsOneWidget);
    expect(inRow(find.byType(AlternatesHeatMap)), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('week-quick-tipping')));
    await tester.pump();
    await tester.pump(QuantlayMotion.reveal);
    // The chosen tab again folds it: the quick look leaves the row once it
    // has folded.
    await tester.tap(find.byKey(const ValueKey('week-quick-tipping')));
    await tester.pump();
    await tester.pump(QuantlayMotion.reveal);
    expect(look('tipping'), findsNothing);
    expect(inRow(find.byKey(const ValueKey('week-quick-switch'))), findsNothing);
    // And the chevron folds it too.
    await tester.tap(inRow(find.byType(InkWell)).first);
    await settle();
    expect(look('edge'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('week-quick-fold')));
    await tester.pump();
    await tester.pump(QuantlayMotion.reveal);
    expect(look('edge'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
