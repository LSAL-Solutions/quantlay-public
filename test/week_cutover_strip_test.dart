import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/features/review/placement.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/week_cutover_strip.dart';

/// The sixteen games of 2026 week 3, in kickoff order.
const _week3 = [
  ('ATL_GB', '2026-09-25T00:15:00.000Z'),
  ('CAR_CLE', '2026-09-27T17:00:00.000Z'),
  ('CIN_PIT', '2026-09-27T17:00:00.000Z'),
  ('HOU_IND', '2026-09-27T17:00:00.000Z'),
  ('KC_MIA', '2026-09-27T17:00:00.000Z'),
  ('LAC_BUF', '2026-09-27T17:00:00.000Z'),
  ('NE_JAX', '2026-09-27T17:00:00.000Z'),
  ('NYJ_DET', '2026-09-27T17:00:00.000Z'),
  ('SEA_WAS', '2026-09-27T17:00:00.000Z'),
  ('TEN_NYG', '2026-09-27T17:00:00.000Z'),
  ('ARI_SF', '2026-09-27T20:05:00.000Z'),
  ('MIN_TB', '2026-09-27T20:05:00.000Z'),
  ('BAL_DAL', '2026-09-27T20:25:00.000Z'),
  ('LV_NO', '2026-09-27T20:25:00.000Z'),
  ('LA_DEN', '2026-09-28T00:20:00.000Z'),
  ('PHI_CHI', '2026-09-29T00:15:00.000Z'),
];
String _id(String pair) => '2026_03_$pair';

/// A week entry as the feed serves it (QuantlayWeekEntryV1,
/// scripts/week_entry.mjs): [states] names each game's state in kickoff
/// order, the rest to come.
Map<String, dynamic> entry({
  String state = 'ahead',
  List<String> states = const [],
  int saved = 16,
  int linked = 0,
  int couldNotLink = 0,
  Map<String, dynamic>? hero,
}) => {
  'object': 'QuantlayWeekEntryV1',
  'season': 2026,
  'week': 3,
  'state': state,
  'finals': {'linked': linked, 'of': 16 - couldNotLink},
  'could_not_link': couldNotLink,
  'unlinked_since': null,
  'ceiling_at': '2026-10-02T00:15:00.000Z',
  'next': {'season': 2026, 'week': 4, 'state': 'none', 'saved': 0, 'of': 16},
  'previous': {'season': 2026, 'week': 1},
  'headline': _id('LA_DEN'),
  'hero':
      hero ??
      {
        'label': 'tonight',
        'gameId': _id('ATL_GB'),
        'kickoff': '2026-09-25T00:15:00.000Z',
        'saved': true,
      },
  'games': [
    for (final (i, (pair, kickoff)) in _week3.indexed)
      {
        'gameId': _id(pair),
        'kickoff': kickoff,
        'state': i < states.length ? states[i] : 'to_come',
        'saved': i < saved,
        'final': i < states.length &&
            ['linking', 'settled', 'could_not_link'].contains(states[i]),
        'label': i == 0 ? 'tonight' : 'next_up',
      },
  ],
  'asOf': '2026-09-24T09:30:00.000Z',
};

WeekEntry parsed(Map<String, dynamic> json) => WeekEntry.tryParse(json)!;

void main() {
  test('the entry parses as the feed serves it, and nothing else does', () {
    final e = parsed(entry(state: 'in_play', states: ['linking', 'in_play']));
    expect((e.season, e.week, e.state), (2026, 3, WeekEntryState.inPlay));
    expect(e.games, hasLength(16));
    expect(e.games.first.state, WeekGameState.linking);
    expect(e.games.first.isFinal, isTrue);
    expect(e.live, 1);
    expect(e.hero!.label, HeroLabel.tonight);
    expect(e.next!.week, 4);
    expect(e.next!.none, isTrue);
    expect(e.previous, (2026, 1));
    expect(e.ceilingAt, DateTime.utc(2026, 10, 2, 0, 15));
    expect(WeekEntry.tryParse({'object': 'SomethingElse'}), isNull);
    expect(WeekEntry.tryParse(entry()..['state'] = 'maybe'), isNull);
    expect(
      WeekEntry.tryParse(
        entry()
          ..['games'] = [
            {'gameId': 'not a game', 'state': 'to_come'},
          ],
      ),
      isNull,
    );
    expect(WeekEntry.tryParse(null), isNull);
  });

  test('the strip says the week in words, only what is on it', () {
    String say(Map<String, dynamic> j) => WeekCutoverStrip.sentence(parsed(j));
    expect(say(entry()), 'Sixteen saved forecasts, none played.');
    final mixed = entry(
      state: 'in_play',
      states: [
        ...List.filled(6, 'linking'),
        ...List.filled(4, 'in_play'),
      ],
    );
    expect(say(mixed), 'Six final, four in play, six to come.');
    expect(WeekCutoverStrip.tag(parsed(mixed)).$1, '4 live');
    expect(WeekCutoverStrip.title(parsed(mixed)), 'In play');
    expect(
      say(
        entry(
          state: 'in_play',
          linked: 9,
          states: [
            ...List.filled(9, 'settled'),
            ...List.filled(7, 'linking'),
          ],
        ),
      ),
      'Sixteen final.',
    );
    // Everything played, the week waits on links: the tag says how many.
    expect(
      WeekCutoverStrip.tag(
        parsed(
          entry(
            state: 'in_play',
            linked: 9,
            states: [
              ...List.filled(9, 'settled'),
              ...List.filled(7, 'linking'),
            ],
          ),
        ),
      ).$1,
      '7 linking',
    );
    final whole = entry(
      state: 'settled',
      linked: 16,
      states: List.filled(16, 'settled'),
    );
    expect(say(whole), 'All sixteen settled. The recap exists.');
    expect(WeekCutoverStrip.tag(parsed(whole)).$1, 'All final');
    expect(WeekCutoverStrip.title(parsed(whole)), 'What happened');
    expect(
      say(
        entry(
          state: 'settled',
          linked: 14,
          couldNotLink: 2,
          states: [
            ...List.filled(14, 'settled'),
            ...List.filled(2, 'could_not_link'),
          ],
        ),
      ),
      'Fourteen settled, two could not link. The recap exists.',
    );
    expect(
      say(
        entry(
          state: 'settled',
          couldNotLink: 16,
          states: List.filled(16, 'could_not_link'),
        ),
      ),
      'Sixteen could not link.',
    );
    // Before the week starts, the card is named for the week and its tag
    // is the first kickoff.
    expect(WeekCutoverStrip.title(parsed(entry())), 'Week 3');
    expect(WeekCutoverStrip.tag(parsed(entry())).$1, 'Thu 8:15 PM');
    // Some saved: the line counts the forecasts there are.
    expect(say(entry(saved: 8)), 'Eight saved forecasts, none played.');
  });

  test('next week up: the week the slate moved on to, named for itself', () {
    final e = parsed(entry(state: 'next_week_up'));
    expect(e.state, WeekEntryState.nextWeekUp);
    expect(WeekCutoverStrip.title(e), 'Week 3');
    expect(WeekCutoverStrip.tag(e).$1, 'Week 3');
    expect(
      WeekCutoverStrip.sentence(e),
      'Sixteen new forecasts, none played.',
    );
  });

  testWidgets('a measured outlier reads as one, in the bar and beneath', (
    tester,
  ) async {
    final e = parsed(
      entry(
        state: 'in_play',
        linked: 1,
        states: ['settled'],
        hero: {
          'label': 'just_settled',
          'gameId': _id('ATL_GB'),
          'kickoff': '2026-09-25T00:15:00.000Z',
          'saved': true,
        },
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        home: Scaffold(
          body: WeekCutoverStrip(
            entry: e,
            placements: {_id('ATL_GB'): Placement.outside},
            onOpen: (_) {},
            onSettlement: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Final · Outside nine in ten'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.label ==
                'ATL at GB, final, settled, outside nine in ten',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  test('the hero slot is named for the game in it', () {
    final e = parsed(entry());
    expect(slateHeroName(e, _id('ATL_GB')), 'Tonight');
    expect(slateHeroName(e, _id('LA_DEN')), 'Next up');
    expect(slateHeroName(null, _id('LA_DEN')), 'Game of the week');
    expect(
      slateHeroLine(e, _id('ATL_GB'), DateTime.utc(2026, 9, 24, 10, 15)),
      'Thu 8:15 PM ET · in 14 hours',
    );
    expect(
      slateHeroLine(e, _id('LA_DEN'), DateTime.utc(2026, 9, 24, 10, 15)),
      'Sun 8:20 PM ET · in 4 days',
    );
    final live = parsed(
      entry(
        state: 'in_play',
        states: ['in_play'],
        hero: {
          'label': 'in_play',
          'gameId': _id('ATL_GB'),
          'kickoff': '2026-09-25T00:15:00.000Z',
          'saved': true,
        },
      ),
    );
    expect(slateHeroName(live, _id('ATL_GB')), 'In play');
    expect(slateHeroLine(live, _id('ATL_GB'), DateTime.utc(2026, 9, 25)), isNull);
  });

  for (final width in [360.0, 1280.0]) {
    testWidgets('a bar is a game: read it, open it or its settlement ($width)', (
      tester,
    ) async {
      final opened = <String>[], settled = <String>[];
      final e = parsed(
        entry(
          state: 'in_play',
          saved: 8,
          states: ['linking', 'in_play'],
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: WeekCutoverStrip(
                  entry: e,
                  onOpen: opened.add,
                  onSettlement: settled.add,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('In play'), findsOneWidget);
      expect(find.text('1 live'), findsOneWidget);
      expect(
        find.text('One final, one in play, fourteen to come.'),
        findsOneWidget,
      );
      // The slate's hero is read first: tonight's game, now final.
      expect(
        find.text('Final — waiting for the forecast to be linked'),
        findsOneWidget,
      );
      await tester.tap(find.text('What happened →'));
      expect(settled, [_id('ATL_GB')]);
      Finder bar(String pair) => find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            (w.properties.label ?? '').startsWith(
              '${pair.split('_').first} at ${pair.split('_').last}',
            ),
      );
      // A tap on a bar opens its game: a game to come with a saved
      // forecast opens on the Games page (CAR_CLE is the one in play), and
      // the readout names it.
      await tester.tap(bar('CIN_PIT'));
      await tester.pumpAndSettle();
      expect(opened, [_id('CIN_PIT')]);
      expect(find.text('Sun 1:00 PM ET · Saved forecast'), findsOneWidget);
      // Nothing saved, nothing to open: the tap reads the game instead.
      await tester.tap(bar('PHI_CHI'));
      await tester.pumpAndSettle();
      expect(opened, [_id('CIN_PIT')]);
      expect(find.text('Mon 8:15 PM ET · No saved forecast'), findsOneWidget);
      expect(find.text('Open game →'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
