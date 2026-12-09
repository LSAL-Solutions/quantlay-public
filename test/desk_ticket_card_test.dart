import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/design_system.dart';
import 'package:quantlay/features/chat/chat_events.dart';
import 'package:quantlay/features/chat/desk_cards.dart';
import 'package:quantlay/features/chat/desk_tracker.dart';
import 'package:quantlay/features/picks/picks.dart';
import 'package:quantlay/features/reading/game_reading_repository.dart';
import 'package:quantlay/platform/preferences_service.dart';

import 'support/explorer_fixture.dart';

const _game = '2026_04_PIT_CLE';

/// The Desk's ticket part for the reader's 2026-10-01 Caesars photo, as the
/// gateway draws it from `ticket_register` (counts of 8,192 sims).
Map<String, Object?> _leg(String text, String propId, String side, double? line, int count) => {
  'text': text,
  'prop_id': propId,
  'game_id': _game,
  'market': propId.startsWith('ANYTIME_TD') ? 'anytime_td' : 'player_prop',
  'side': side,
  'line': ?line,
  'count': count,
  'support': 8192,
};

final _ticket = UiTree.fromJson({
  'root': [
    {
      r'$type': 'Ticket',
      r'$key': 'c:1',
      'ticket_id': 'ticket:9f0c',
      'legs': [
        _leg('Quinshon Judkins Player to Score a Touchdown', 'ANYTIME_TD:00-0040784', 'yes', null, 3772),
        _leg('Under 29.5 Deshaun Watson Total Rushing Yards', 'RUSH_YARDS:00-0033537', 'under', 29.5, 7225),
        _leg('Over 2.5 Denzel Boston Total Receptions', 'RECEPTIONS:00-0041037', 'over', 2.5, 5491),
        _leg('Over 0.5 Deshaun Watson Total Passing Touchdowns', 'PASS_TOUCHDOWNS:00-0033537', 'over', 0.5, 6325),
        _leg('Under 75.5 Jaylen Warren Total Rushing Yards', 'RUSH_YARDS:00-0037228', 'under', 75.5, 5505),
      ],
      'joint': {'count': 1272, 'support': 8192},
      'refused': [
        {
          'leg': {'text': 'Exactly 4 Cleveland Browns Quarters Won', 'game_id': _game},
          'refusal': 'MARKET_NOT_SIMULATED',
          'detail': 'exact-number markets are not simulated',
        },
      ],
    },
  ],
});

void main() {
  test('a ticket leg becomes the line a tracked card saves', () {
    String? why;
    expect(
      ticketLegAsLine(_leg('Under 29.5 Deshaun Watson Total Rushing Yards', 'RUSH_YARDS:00-0033537', 'under', 29.5, 7225)),
      {'game_id': _game, 'market': 'RUSH_YARDS:00-0033537', 'side': 'under', 'line': 29.5, 'per100': 88},
    );
    expect(ticketLegAsLine({'prop_id': 'SPREAD:CLE', 'game_id': _game, 'side': 'home', 'line': 2.5, 'count': 4100, 'support': 8192})!['side'], 'CLE');
    expect(ticketLegAsLine({'prop_id': 'TOTAL:G', 'game_id': _game, 'side': 'over', 'line': 40.5})!['market'], 'total');
    expect(ticketLegAsLine({'prop_id': 'TEAM_TOTAL:CLE', 'game_id': _game, 'side': 'over', 'line': 20.5}, why: (w) => why = w), isNull);
    expect(why, contains('team’s points'));
  });

  testWidgets('Track saves the ticket’s legs as picks from a ticket, and says what it could not', (tester) async {
    final picks = ReaderPicks(preferences: MemoryPreferencesService());
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: PicksScope(
            picks: picks,
            child: SingleChildScrollView(
              child: DeskCards(
                trees: [_ticket],
                hooks: DeskCardHooks(readings: GameReadingRepository(assets: ExplorerTestAssets())),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Ticket · 5 legs tracked'), findsOneWidget);
    expect(find.text('Under 29.5 Deshaun Watson Total Rushing Yards'), findsOneWidget);
    expect(find.text('88 in 100'), findsOneWidget);
    expect(find.text('16 in 100'), findsOneWidget, reason: 'all five together: 1,272 of 8,192');
    expect(find.textContaining('Not tracked: Exactly 4 Cleveland Browns Quarters Won'), findsOneWidget);
    expect(picks.isEmpty, isTrue, reason: 'nothing is saved before Track');

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('ticket-track')));
      for (var i = 0; i < 40 && find.textContaining('Tracked ·').evaluate().isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await tester.pump();
    // the four props the game's reading settles are saved; the anytime TD is not settled there yet
    expect(find.text('Tracked · 4 of 5 in Saved picks'), findsOneWidget);
    expect(find.textContaining('Quinshon Judkins Player to Score a Touchdown: the game’s reading doesn’t settle this market yet'), findsOneWidget);
    expect(picks.all.map((p) => p.propId).toSet(), {
      'RUSH_YARDS:00-0033537',
      'RECEPTIONS:00-0041037',
      'PASS_TOUCHDOWNS:00-0033537',
      'RUSH_YARDS:00-0037228',
    });
    expect(picks.all.every((p) => p.source == PickSource.ticket), isTrue);
    final warren = picks.of(_game, 'RUSH_YARDS:00-0037228')!;
    expect((warren.line, warren.side, warren.chance), (75.5, PickSide.under, 67), reason: 'the ticket’s line, not the reading’s 76.5');
  });
}
