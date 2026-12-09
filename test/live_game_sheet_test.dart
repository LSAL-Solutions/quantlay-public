import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/live/espn_game_sheet.dart';
import 'package:quantlay/features/reading/live_game_sheet.dart';
import 'package:quantlay/theme.dart';

EspnGameSheet _sheet() => EspnGameSheet.parse(
  '401872995',
  jsonDecode(File('test/fixtures/live/espn_summary_live.json').readAsStringSync()),
)!;

Future<void> _pump(WidgetTester tester, EspnGameSheet sheet) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 2600);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: QuantlayTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: LiveGameSheet(gameId: '2026_06_SEA_DEN', sheet: sheet),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('a game in play reads as its box score', (tester) async {
    final s = _sheet();
    await _pump(tester, s);
    expect(tester.takeException(), isNull);
    // Where it stands, and the score by quarter with the ball marked.
    expect(find.text('Live · Box score'), findsOneWidget);
    expect(find.text('1:43 - 2nd'), findsOneWidget);
    final line = find.byKey(const ValueKey('live-game-line-score'));
    expect(find.descendant(of: line, matching: find.text('SEA')), findsOneWidget);
    expect(find.descendant(of: line, matching: find.text('DEN')), findsOneWidget);
    expect(find.descendant(of: line, matching: find.text('14')), findsWidgets);
    expect(find.byKey(const ValueKey('live-game-ball-SEA')), findsOneWidget);
    expect(find.byKey(const ValueKey('live-game-ball-DEN')), findsNothing);
    // Not yet played: a dash.
    expect(find.descendant(of: line, matching: find.text('–')), findsWidgets);
    // The drive, ESPN's highlight, the scoring, the stats and the leaders.
    expect(find.text('SEA ball'), findsOneWidget);
    expect(find.byKey(const ValueKey('live-game-last-play')), findsOneWidget);
    expect(find.text('Highlights'), findsOneWidget);
    expect(find.text('Nix finds Sutton for a 31-yard score'), findsOneWidget);
    expect(find.text('0:42'), findsOneWidget);
    expect(find.text('Scoring'), findsOneWidget);
    for (final p in s.scoring) {
      expect(find.text(p.text), findsOneWidget);
    }
    expect(find.text('Team stats'), findsOneWidget);
    expect(find.text('Total Yards'), findsOneWidget);
    expect(find.text('Leaders'), findsOneWidget);
    for (final l in s.leaders) {
      expect(find.text(l.label), findsOneWidget, reason: l.category);
    }
    expect(find.text('From ESPN'), findsOneWidget);
  });

  testWidgets('the box leads with eight team stats and opens to all of them', (
    tester,
  ) async {
    final s = _sheet();
    await _pump(tester, s);
    final table = find.byKey(const ValueKey('live-game-team-stats'));
    int rows() => tester.widget<Table>(table).children.length - 1;
    expect(rows(), EspnGameSheet.leading.length);
    await tester.tap(find.byKey(const ValueKey('live-game-all-stats')));
    await tester.pump();
    expect(rows(), s.stats.length);
    expect(find.text('Fewer stats'), findsOneWidget);
  });

  testWidgets('what ESPN has not served is left out', (tester) async {
    final j = jsonDecode(
      File('test/fixtures/live/espn_summary_live.json').readAsStringSync(),
    ) as Map<String, dynamic>
      ..remove('videos')
      ..remove('scoringPlays')
      ..remove('drives');
    await _pump(tester, EspnGameSheet.parse('401872995', j)!);
    expect(tester.takeException(), isNull);
    expect(find.text('Highlights'), findsNothing);
    expect(find.text('Scoring'), findsNothing);
    expect(find.text('SEA ball'), findsNothing);
    expect(find.byKey(const ValueKey('live-game-line-score')), findsOneWidget);
  });
}
