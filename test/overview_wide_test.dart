// The game page's numbers on a desktop (owner 2026-10-22: the card under the hero "is unnecessarily wide … look at
// the overall layout and improve it"): the calls beside the verdict, and the Overview's sections in rows that start
// level, rather than columns that run to different depths.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/landing/hero_card.dart' show HeroCardReading;
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/reading/game_tabs.dart';
import 'package:quantlay/theme.dart';

GameReading _reading() => GameReading.decode(
  jsonDecode(File('test/fixtures/live/reading_2026_04_ATL_NO.json').readAsStringSync()) as Map<String, dynamic>,
);

Future<void> _pump(WidgetTester tester, Widget child, {required Size size}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: QuantlayTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(padding: const EdgeInsets.all(16), child: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final reading = _reading();

  testWidgets('beside, the strongest calls stand to the right of who wins, their kickers level', (tester) async {
    await _pump(tester, HeroCardReading(reading: reading, beside: true), size: const Size(1280, 900));
    final wins = find.text('Who wins');
    final calls = find.text('Strongest calls');
    if (calls.evaluate().isEmpty) return; // a reading with no calls has only the numbers
    expect(tester.getTopLeft(calls).dx, greaterThan(tester.getTopRight(wins).dx + 300));
    expect(tester.getTopLeft(calls).dy, closeTo(tester.getTopLeft(wins).dy, 1));
  });

  testWidgets('stacked (the landing, a phone), the calls under the numbers', (tester) async {
    await _pump(tester, HeroCardReading(reading: reading), size: const Size(420, 900));
    final calls = find.text('Strongest calls');
    if (calls.evaluate().isEmpty) return;
    expect(tester.getTopLeft(calls).dy, greaterThan(tester.getBottomLeft(find.text('Who wins')).dy + 40));
  });

  testWidgets('wide, the Overview reads in rows whose sections start level', (tester) async {
    await _pump(
      tester,
      OverviewTab(reading: reading, wide: true, onOpenProp: (_) {}, onShow: (_) {}),
      size: const Size(1312, 3200),
    );
    double top(String kicker) => tester.getTopLeft(find.text(kicker)).dy;
    double left(String kicker) => tester.getTopLeft(find.text(kicker)).dx;
    for (final (a, b) in const [
      ('Where the edge is', 'Where the points come from'),
      ('Tipping points', 'How it might go'),
      ('Also in the model', 'Watch list'),
    ]) {
      expect(top(a), closeTo(top(b), 1), reason: '$a and $b on one row');
      expect(left(b), greaterThan(left(a)), reason: '$b beside $a');
    }
    // The rows run in reading order: why, how it might go, the props, what else the model knows.
    expect(top('Tipping points'), greaterThan(top('Where the edge is')));
    expect(top('Props to watch'), greaterThan(top('Tipping points')));
    expect(top('Also in the model'), greaterThan(top('Props to watch')));
    expect(tester.takeException(), isNull);
  });
}
