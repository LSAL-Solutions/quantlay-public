import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/reading/alternates_heat.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/reading/player_lines.dart';
import 'package:quantlay/features/reading/prop_detail.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';

/// A prop's lines as a heat map (owner 2026-10-18, "colour is the rate; the
/// cell still has to say how much is behind it"): the shade the over in 100,
/// the cell its line, count and books; a line one book offers, dashed.
void main() {
  late GameReading reading;
  late ReadingProp deep;
  setUpAll(() {
    reading = GameReading.decode(
      jsonDecode(File('assets/reading/2026_04_KC_LV.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    deep = reading.props.reduce(
      (a, b) => a.alternates.length >= b.alternates.length ? a : b,
    );
  });

  Future<void> show(WidgetTester tester, Widget child, {double width = 390}) async {
    tester.view.physicalSize = Size(width, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: child,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  test('a prop\'s lines, lowest first, the main one marked', () {
    final lines = heatLinesOf(deep);
    expect(lines, hasLength(deep.alternates.length + 1));
    for (var i = 1; i < lines.length; i++) {
      expect(lines[i].line, greaterThan(lines[i - 1].line));
    }
    final main = lines.singleWhere((l) => l.main);
    expect(main.line, deep.line);
    expect(main.over, deep.lean!.over);
  });

  test('a row names a player as it has room to', () {
    expect(AlternatesHeatMap.short('Patrick Mahomes'), 'P. Mahomes');
    expect(AlternatesHeatMap.short('Kenneth Walker III'), 'K. Walker III');
    expect(AlternatesHeatMap.short('Mahomes'), 'Mahomes');
  });

  testWidgets('a prop\'s card shows twelve lines about the main one, every '
      'line behind "All N lines", and a cell reads its line', (tester) async {
    await show(tester, AlternatesLadder(prop: deep));
    final rows = heatLinesOf(deep);
    final cells = find.descendant(
      of: find.byKey(const ValueKey('alternates-heat')),
      matching: find.byType(HeatCell),
    );
    expect(cells, findsNWidgets(12));
    // The main line is among them, ringed.
    final main = tester.widgetList<HeatCell>(cells).where((c) => c.line.main);
    expect(main, hasLength(1));
    expect(main.single.selected, isTrue);
    await tester.tap(find.byKey(const ValueKey('alternates-all')));
    await tester.pumpAndSettle();
    expect(cells, findsNWidgets(rows.length));
    // A cell is a way to read its line.
    await tester.tap(find.byKey(const ValueKey('alternates-heat-0')));
    await tester.pump();
    expect(
      tester.widget<HeatCell>(find.byKey(const ValueKey('alternates-heat-0'))).selected,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a game\'s map: a row per prop with lines beside the main one, '
      'the strongest lean first, its lines from two below to two above', (tester) async {
    await show(tester, AlternatesHeatMap(reading: reading));
    final props = AlternatesHeatMap.propsOf(reading);
    expect(props, isNotEmpty);
    for (var i = 1; i < props.length; i++) {
      expect(props[i].lean!.per100, lessThanOrEqualTo(props[i - 1].lean!.per100));
    }
    for (final p in props) {
      final row = find.byKey(ValueKey('alternates-heat-row-${p.id}'));
      expect(row, findsOneWidget);
      final cells = tester.widgetList<HeatCell>(
        find.descendant(of: row, matching: find.byType(HeatCell)),
      );
      expect(cells.length, lessThanOrEqualTo(5));
      expect(cells.where((c) => c.line.main), hasLength(1));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a long call and its count share the card without running past '
      'its edge', (tester) async {
    final phiChi = GameReading.decode(
      jsonDecode(File('assets/reading/2026_03_PHI_CHI.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    final prop = phiChi.props.firstWhere((p) => p.id == 'PASS_TOUCHDOWNS:00-0028986');
    final explorer = ExplorerController(repository: testExplorerRepository());
    addTearDown(explorer.dispose);
    await show(
      tester,
      PropDetail(reading: phiChi, prop: prop, explorer: explorer, showPlayer: false),
      width: 320,
    );
    expect(tester.takeException(), isNull);
  });
}
