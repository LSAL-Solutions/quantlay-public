import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/reading/game_tabs.dart';
import 'package:quantlay/theme.dart';

import 'support/marginal_forecast_fixture.dart';

/// The Players tab shows only the players the sims give something to do,
/// grouped by position (owner 2026-10-16: "show only players with usage and
/// also like group by position").
void main() {
  /// The fixture's quarterback with a side around him: his backup the books
  /// still list but the sims never play, two backs, a pass rusher (no
  /// workload of his own) and a visiting receiver.
  GameReading reading() {
    final json = marginalFixture();
    final players = json['players'] as Map<String, dynamic>;
    final props = json['props'] as List;
    void player(String id, String name, String team, String position) =>
        players[id] = {
          'id': id,
          'name': name,
          'team': team,
          'position': position,
          'nodeId': 'player:$id',
        };
    void range(String target, String stat, String id, double middle) =>
        props.add({
          'id': '$target:$id',
          'target': target,
          'stat': stat,
          'playerId': id,
          'range': {
            'middle': middle,
            'likely': [middle, middle + 2],
            'range': [middle, middle + 6],
          },
          'probability': null,
          'source': {
            'ordinal': props.length,
            'status': 'available',
            'trainingSupport': 32,
            'rangeProjection': 'none',
          },
        });
    player('backup', 'Backup Quarterback', 'BAL', 'QB');
    player('lead-back', 'Lead Back', 'BAL', 'RB');
    player('change-back', 'Change Back', 'BAL', 'RB');
    player('rusher', 'Pass Rusher', 'BAL', 'LB');
    player('receiver', 'Visiting Receiver', 'TEN', 'WR');
    range('passing_attempts', 'PASS_ATTEMPTS', 'player-1', 33);
    range('passing_attempts', 'PASS_ATTEMPTS', 'backup', 0);
    range('rushing_attempts', 'RUSH_ATTEMPTS', 'change-back', 4);
    range('rushing_attempts', 'RUSH_ATTEMPTS', 'lead-back', 14);
    range('receptions', 'RECEPTIONS', 'lead-back', 3);
    range('sacks', 'SACKS', 'rusher', 0);
    range('receptions', 'RECEPTIONS', 'receiver', 4);
    json['propsCount'] = props.length;
    return GameReading.decode(json);
  }

  Future<void> show(WidgetTester tester, GameReading r) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 2000);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(size: Size(390, 2000), disableAnimations: true),
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: PlayersTab(reading: r, onOpen: (_) {}),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }

  test('a workload is the middles of his dropbacks, carries and catches', () {
    final work = reading().workloads();
    expect(work, {
      'player-1': 33,
      'backup': 0,
      'change-back': 4,
      'lead-back': 17,
      'receiver': 4,
    });
  });

  testWidgets('only the players with a workload, each position together', (
    tester,
  ) async {
    await show(tester, reading());
    for (final name in ['Test Quarterback', 'Lead Back', 'Change Back', 'Visiting Receiver']) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    // The backup the books still list, and the defender with no workload.
    expect(find.text('Backup Quarterback'), findsNothing);
    expect(find.text('Pass Rusher'), findsNothing);
    expect(find.text('Baltimore Ravens · 3'), findsNothing);
    // Each side's positions in order, each under its own heading.
    final qb = find.byKey(const ValueKey('players-BAL-QB'));
    final rb = find.byKey(const ValueKey('players-BAL-RB'));
    expect(qb, findsOneWidget);
    expect(rb, findsOneWidget);
    expect(find.byKey(const ValueKey('players-TEN-WR')), findsOneWidget);
    expect(find.byKey(const ValueKey('players-BAL-LB')), findsNothing);
    double top(Finder f) => tester.getTopLeft(f).dy;
    expect(top(qb), lessThan(top(find.text('Test Quarterback'))));
    expect(top(find.text('Test Quarterback')), lessThan(top(rb)));
    // The back with the most to do leads his group.
    expect(top(rb), lessThan(top(find.text('Lead Back'))));
    expect(top(find.text('Lead Back')), lessThan(top(find.text('Change Back'))));
    expect(find.descendant(of: rb, matching: find.text('RB · 2')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a reading that reads no workload keeps everyone', (tester) async {
    final json = marginalFixture();
    expect(GameReading.decode(json).workloads(), isEmpty);
    await show(tester, GameReading.decode(json));
    expect(find.text('Test Quarterback'), findsOneWidget);
    expect(find.byKey(const ValueKey('players-BAL-QB')), findsOneWidget);
  });
}
