import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/reading/finder_props.dart';
import 'package:quantlay/features/reading/game_markets.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/theme.dart';

MarketDefinition _definition(
  GameReading r,
  MarketFamily family,
  String entity,
  String species,
  double line,
) => MarketDefinition(
  gameId: r.gameId,
  family: family,
  period: MarketPeriod.fullGame,
  entity: entity,
  subject: entity,
  species: species,
  comparator: MarketComparator.over,
  line: line,
);

MarketLadder _ladder(
  GameReading r,
  MarketFamily family,
  String entity,
  String species,
  double line,
  int per100,
) {
  final d = _definition(r, family, entity, species, line);
  return MarketLadder(
    id: '${family.name}-$entity',
    kind: MarketKind.ladder,
    title: family.name,
    definition: d,
    lines: [(line: line, per100: per100, definition: d)],
  );
}

/// The game's lines as a sportsbook's board sets them (owner 2026-10-11):
/// each market a box on the card, "vs" between the two sides.
void main() {
  final reading = GameReading.decode(
    jsonDecode(
          File('test/fixtures/live/reading_2026_04_ATL_NO.json')
              .readAsStringSync(),
        )
        as Map<String, dynamic>,
  );
  final ladders = [
    _ladder(reading, MarketFamily.spread, 'A', 'SPREAD', 1.5, 43),
    _ladder(reading, MarketFamily.spread, 'H', 'SPREAD', -1.5, 57),
    _ladder(reading, MarketFamily.total, 'G', 'TOTAL', 46.5, 57),
  ];

  for (final width in [390.0, 1280.0]) {
    testWidgets('each market is a box, the sides apart by vs at $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          home: Scaffold(
            body: SingleChildScrollView(
              child: GameLinesTable(reading: reading, ladders: ladders),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      for (final h in ['Spread', 'Win', 'Total']) {
        expect(find.text(h), findsOneWidget);
      }
      expect(find.text('vs'), findsOneWidget);
      // The board sits on the hero card's paper.
      final board = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('game-lines-table')),
      );
      expect(
        (board.decoration as BoxDecoration).color,
        QuantlaySurfaces.of(
          tester.element(find.byKey(const ValueKey('game-lines-table'))),
        ).paper,
      );
      for (final code in [reading.away, reading.home]) {
        final boxes = [
          for (final market in ['spread', 'win', 'total'])
            find.byKey(ValueKey('game-lines-$market-$code')),
        ];
        for (final b in boxes) {
          expect(b, findsOneWidget);
          // The box is the hero card's tile, with its rounded corner, from
          // the surface tokens.
          final box = tester.widget<DecoratedBox>(b).decoration as BoxDecoration;
          final surfaces = QuantlaySurfaces.of(tester.element(b));
          expect(box.color, surfaces.tile);
          expect(
            box.borderRadius,
            BorderRadius.circular(QuantlaySurfaces.tileRadius),
          );
        }
        // A side's boxes stand level and the same height.
        final tops = {for (final b in boxes) tester.getTopLeft(b).dy};
        final heights = {for (final b in boxes) tester.getSize(b).height};
        expect(tops, hasLength(1), reason: code);
        expect(heights, hasLength(1), reason: code);
      }
      // The away side is read first, "vs" between them.
      expect(
        tester.getTopLeft(find.text('vs')).dy,
        allOf(
          greaterThan(
            tester.getTopLeft(find.byKey(ValueKey('game-lines-win-${reading.away}'))).dy,
          ),
          lessThan(
            tester.getTopLeft(find.byKey(ValueKey('game-lines-win-${reading.home}'))).dy,
          ),
        ),
      );
      Finder inBox(String market, String code, String words) => find.descendant(
        of: find.byKey(ValueKey('game-lines-$market-$code')),
        matching: find.text(words),
      );
      expect(inBox('spread', reading.away, '43 in 100'), findsOneWidget);
      expect(inBox('total', reading.away, 'O ${lineWords(46.5)}'), findsOneWidget);
      expect(inBox('total', reading.home, 'U ${lineWords(46.5)}'), findsOneWidget);
      expect(inBox('win', reading.away, reading.away), findsOneWidget);
    });
  }
}
