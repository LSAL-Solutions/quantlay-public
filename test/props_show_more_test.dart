import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/reading/game_markets.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/reading/prop_groups.dart';
import 'package:quantlay/theme.dart';

/// The Props tab's touchdown scorers (owner 2026-10-14: "for anytime td do
/// in descending order and show top 6 with a show more"), its passing
/// ("only show starting qb … same for all passing") and its rushing
/// ("show players with actual probability").
void main() {
  late GameReading reading;
  setUpAll(() {
    reading = GameReading.decode(
      jsonDecode(File('assets/reading/2026_04_KC_LV.json').readAsStringSync())
          as Map<String, dynamic>,
    );
  });

  ReadingProp scorer(int i, int per100) => ReadingProp(
    id: 'ANYTIME_TD:p$i',
    stat: 'ANYTIME_TD',
    words: 'anytime touchdown',
    line: null,
    books: 0,
    booksOf: 0,
    player: ReadingPlayer(id: 'p$i', name: 'Player $i', team: 'KC', position: 'RB'),
    lean: null,
    reasons: const [],
    flip: const [],
    together: const [],
    byScript: const {},
    isMarginal: true,
    probability: per100 / 100,
  );

  Future<void> show(WidgetTester t, MarketSection section) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 2400);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 2400),
            disableAnimations: true,
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              child: MarketSectionCard(
                section: section,
                reading: reading,
                onOpenProp: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('a scorers card shows six, then the rest on "show more"', (t) async {
    final section = MarketSection('Anytime TD')
      ..top = tdScorersShown
      ..props.addAll([for (var i = 0; i < 9; i++) scorer(i, 40 - i)]);
    await show(t, section);
    expect(find.byType(PropRow), findsNWidgets(6));
    expect(find.text('Show 3 more'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('market-show-more')));
    await t.pumpAndSettle();
    expect(find.byType(PropRow), findsNWidgets(9));
    expect(find.text('Show fewer'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('market-show-more')));
    await t.pumpAndSettle();
    expect(find.byType(PropRow), findsNWidgets(6));
  });

  testWidgets('a card within its top has no "show more"', (t) async {
    final section = MarketSection('Anytime TD')
      ..top = tdScorersShown
      ..props.addAll([for (var i = 0; i < 6; i++) scorer(i, 40 - i)]);
    await show(t, section);
    expect(find.byType(PropRow), findsNWidgets(6));
    expect(find.byKey(const ValueKey('market-show-more')), findsNothing);
  });

  test('every list files highest probability first; scorers begin with six', () {
    final filed = GameMarkets.fromRows(reading, const []);
    for (final subs in filed.sections.values) {
      for (final s in subs) {
        final chances = [for (final p in s.props) shownChance(p)];
        final shown = [for (final c in chances) ?c];
        expect(shown, [...shown]..sort((a, b) => b.compareTo(a)), reason: s.label);
        // Rows with no probability follow those that have one.
        final firstNone = chances.indexOf(null);
        if (firstNone >= 0) {
          expect(chances.skip(firstNone).every((c) => c == null), isTrue, reason: s.label);
        }
      }
    }
    for (final s in filed.sections[PropGroup.tdScorers] ?? const <MarketSection>[]) {
      expect(s.top, tdScorersShown);
    }
  });

  test('passing lists one quarterback a side, rushing no zero lines', () {
    final filed = GameMarkets.fromRows(reading, const []);
    final passers = <String>{};
    for (final s in filed.sections[PropGroup.passing] ?? const <MarketSection>[]) {
      for (final p in s.props) {
        passers.add('${p.player.team}|${p.player.id}');
      }
    }
    final perTeam = <String, int>{};
    for (final id in passers) {
      perTeam.update(id.split('|').first, (n) => n + 1, ifAbsent: () => 1);
    }
    expect(perTeam.values.every((n) => n == 1), isTrue, reason: '$perTeam');
    for (final s in filed.sections[PropGroup.rushing] ?? const <MarketSection>[]) {
      for (final p in s.props) {
        expect(
          p.per100 != null || p.lean != null || (p.range?.middle ?? 0) >= .5,
          isTrue,
          reason: '${p.player.name} ${p.stat}',
        );
      }
    }
  });
}
