import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/backend/backend_readings.dart';
import 'package:quantlay/features/landing/hero_card.dart';
import 'package:quantlay/features/reading/prop_detail.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/reading/game_markets.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/reading/prop_groups.dart';
import 'package:quantlay/features/reading/reading_sections.dart';
import 'package:quantlay/features/reading/reading_charts.dart';
import 'package:quantlay/features/reading/reading_marks.dart';
import 'package:quantlay/theme.dart';

import 'support/backend_datastore.dart';
import 'support/explorer_fixture.dart';

/// The Props tab lists only the players the books price, and the long receiving lists (receiving yards, receptions)
/// show their five most likely first with the rest behind "Show more" (owner 2026-10-14).
void main() {
  const game = '2026_05_BAL_ATL';

  /// The fixture's game with four more receivers the books price at receiving yards (eight in all).
  Future<GameReading> reading() async {
    final backend = BackendStandIn.fixture(game);
    final distribution = backend.rows('distributions').firstWhere((d) => d['target'] == 'receiving_yards');
    final readout = backend.rows('line_readouts').firstWhere((r) => r['target'] == 'receiving_yards' && r['main'] == true);
    final player = backend.rows('forecast_players').first;
    Map<String, dynamic> chance(double p) =>
        {'point': p, 'lower': p, 'upper': p, 'status': 'available', 'method': 'engine_value_counts_v1'};
    final extra = [for (var i = 1; i <= 4; i++) '00-009990$i'];
    backend.put('forecast_players', [
      ...backend.rows('forecast_players'),
      for (final (i, id) in extra.indexed) {...player, 'player_id': id, 'name': 'Receiver $i', 'position': 'WR'},
    ]);
    backend.put('distributions', [
      ...backend.rows('distributions'),
      for (final id in extra) {...distribution, 'player_id': id},
    ]);
    backend.put('line_readouts', [
      ...backend.rows('line_readouts'),
      for (final (i, id) in extra.indexed)
        {...readout, 'player_id': id, 'market_id': 'extra-$i', 'yes': chance(.60 + i / 100), 'no': chance(.40 - i / 100)},
    ]);
    final readings = BackendGameReadings(datastore: backend.datastore);
    return readings.loadProps(await readings.load(game));
  }

  test('only the priced players are filed, and receiving yards lists its most likely first, five of them', () async {
    final r = await reading();
    final filed = GameMarkets.fromLines(r);
    final shown = [for (final s in filed.sections.values.expand((x) => x)) ...s.props];
    expect(shown, isNotEmpty);
    expect(shown.every((p) => p.line != null), isTrue);                       // nobody without a line
    expect(r.props.where((p) => p.line == null), isNotEmpty);                 // though the reading has them
    expect(shown.where((p) => p.stat == 'RECEPTIONS'), isEmpty);              // receptions here are unpriced
    final receiving = filed.sections[PropGroup.of(shown.firstWhere((p) => p.stat == 'RECEIVING_YARDS'))]!
        .singleWhere((s) => s.props.isNotEmpty && s.props.first.stat == 'RECEIVING_YARDS');
    expect(receiving.top, 5);
    expect(receiving.props.length, greaterThan(5));
    // Highest probability first, the number each row shows.
    final chances = [for (final p in receiving.props) shownChance(p)!];
    expect(chances, [...chances]..sort((a, b) => b.compareTo(a)));
  });

  test('a lean reads its words by its count, and the strongest calls are leans at a line, strongest first', () async {
    expect([for (final n in [92, 70, 69, 55, 54]) ReadingLean.wordsFor(n)],
        ['Strong lean', 'Strong lean', 'Lean', 'Lean', 'Close call']);
    final r = await reading();
    final leans = [for (final p in r.props) ?p.lean];
    expect(leans, isNotEmpty);
    expect(leans.every((l) => l.words == ReadingLean.wordsFor(l.per100)), isTrue);   // never the empty words
    final calls = HeroGameCard.calls(r);
    expect(calls, isNotEmpty);
    // A prop with no chance at a line is never a call (owner 2026-10-15).
    expect(calls.every((p) => p.lean != null && p.line != null && !p.binary), isTrue);
    final rest = [for (final p in calls) if (!r.game.featured.contains(p.id)) p.lean!.per100];
    expect(rest, [...rest]..sort((a, b) => b.compareTo(a)));
  });

  testWidgets('a backend prop reads as the old card and rows did: the lean badge, the dots, no x in 100', (tester) async {
    final r = (await tester.runAsync(reading))!;
    final prop = r.props.firstWhere((p) => p.lean != null && !p.binary);
    await tester.pumpWidget(MaterialApp(
      theme: QuantlayTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: Column(children: [
            PropCard(prop: prop, onOpen: () {}),
            PropRow(prop: prop, onOpen: () {}),
          ]),
        ),
      ),
    ));
    expect(find.byType(LeanMark), findsNWidgets(2));        // the card's and the row's
    expect(find.byType(DotStrip), findsOneWidget);          // the card's twenty dots
    expect(find.textContaining('/100'), findsNothing);
    expect(find.textContaining('in 100'), findsNothing);
  });

  testWidgets('a backend prop opens on the old call card: the lean badge, its dots, no stub for what it has not got', (tester) async {
    final r = (await tester.runAsync(reading))!;
    final prop = r.props.firstWhere((p) => p.lean != null && !p.binary);
    final explorer = ExplorerController(repository: testExplorerRepository());
    addTearDown(explorer.dispose);
    await tester.pumpWidget(MaterialApp(
      theme: QuantlayTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: PropDetail(reading: r, prop: prop, explorer: explorer),
        ),
      ),
    ));
    expect(find.byType(LeanMark), findsOneWidget);                     // the badge, with its words
    expect(find.textContaining('in 100 sims'), findsOneWidget);        // the count beside it
    expect(find.textContaining('simulated games'), findsOneWidget);    // "Over 66.5 in 76 of 100 simulated games."
    // The dots the engine counted (the range plot draws its own knots as dots where it sent no count).
    expect(find.byType(QuantileDotPlot), findsOneWidget);
    // No drag-to-count (it counts in a population the backend never hands over) and no What if… stub.
    expect(find.textContaining('Drag the line'), findsNothing);
    expect(find.text('What if…'), findsNothing);
    expect(find.text('Not available for this forecast.'), findsNothing);
  });

  testWidgets('a capped section shows its first five and the rest behind "Show more"', (tester) async {
    final r = (await tester.runAsync(reading))!;
    final section = GameMarkets.fromLines(r).sections.values.expand((x) => x)
        .singleWhere((s) => s.props.isNotEmpty && s.props.first.stat == 'RECEIVING_YARDS');
    final hidden = section.props.length - 5;
    await tester.pumpWidget(MaterialApp(
      theme: QuantlayTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: MarketSectionCard(section: section, reading: r, onOpenProp: (_) {}),
        ),
      ),
    ));
    expect(find.byType(PropRow), findsNWidgets(5));
    expect(find.text('Show $hidden more'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('market-show-more')));
    await tester.pumpAndSettle();
    expect(find.byType(PropRow), findsNWidgets(section.props.length));
    expect(find.text('Show fewer'), findsOneWidget);
    // a prop the reader chose stays in view even when it sits past the first five
    await tester.pumpWidget(MaterialApp(
      theme: QuantlayTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: MarketSectionCard(
            key: const ValueKey('chosen'),
            section: section,
            reading: r,
            onOpenProp: (_) {},
            chosenPropId: section.props.last.id,
          ),
        ),
      ),
    ));
    expect(find.byType(PropRow), findsNWidgets(section.props.length));
    expect(find.byKey(const ValueKey('market-show-more')), findsNothing);
  });
}
