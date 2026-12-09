import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/design_system.dart';
import 'package:quantlay/features/picks/pick_sides.dart';

/// The board's six sides as the game page writes them (IND at WAS).
const _labels = [
  'IND −3.5 · 34 in 100',
  'WAS +3.5 · 66 in 100',
  'IND to win · 43 in 100',
  'WAS to win · 57 in 100',
  'Over 48.5 · 45 in 100',
  'Under 48.5 · 55 in 100',
];

Future<void> _pump(WidgetTester tester, double width, {int? chosen}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: QuantlayTheme.dark,
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: PickGrid(
            labels: _labels,
            chip: (i, label) => FilterChip(
              key: ValueKey('chip-$i'),
              label: label,
              selected: i == chosen,
              showCheckmark: false,
              onSelected: (_) {},
            ),
          ),
        ),
      ),
    ),
  );
}

Rect _rect(WidgetTester tester, int i) =>
    tester.getRect(find.byKey(ValueKey('chip-$i')));

void main() {
  setUpAll(() async {
    // The site's own faces, so widths are the phone's, not the test font's.
    await (FontLoader('Archivo')..addFont(rootBundle.load('assets/fonts/Archivo.ttf'))).load();
    await (FontLoader('Newsreader')..addFont(rootBundle.load('assets/fonts/Newsreader.ttf'))).load();
  });

  testWidgets('the sides sit in two equal columns with one gap between', (
    tester,
  ) async {
    await _pump(tester, 412, chosen: 3);
    expect(tester.takeException(), isNull);
    final widths = {for (var i = 0; i < 6; i++) _rect(tester, i).width};
    expect(widths, hasLength(1), reason: 'every chip is its column’s width');
    for (final row in [0, 2, 4]) {
      expect(_rect(tester, row).left, _rect(tester, 0).left);
      expect(_rect(tester, row + 1).left, _rect(tester, 1).left);
      expect(_rect(tester, row + 1).left - _rect(tester, row).right, PickGrid.gap);
      expect(_rect(tester, row).top, _rect(tester, row + 1).top);
    }
  });

  testWidgets('a 360 phone keeps two columns, the longest side shrunk but legible', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        home: Scaffold(
          body: Padding(
            // the page's 16 and the card's 24, as the Props tab lays it
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: PickGrid(
              labels: _labels,
              chip: (i, label) => FilterChip(
                key: ValueKey('chip-$i'),
                label: label,
                selected: false,
                showCheckmark: false,
                onSelected: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    for (var row = 0; row < 6; row += 2) {
      expect(_rect(tester, row).top, _rect(tester, row + 1).top);
    }
  });

  // Narrower than any phone holds the longest side legibly (owner's two
  // columns would take it under [PickGrid.minScale]): stacked whole instead.
  testWidgets('too narrow for two: one column at full width, nothing cut', (
    tester,
  ) async {
    await _pump(tester, 300);
    expect(tester.takeException(), isNull);
    for (var i = 1; i < 6; i++) {
      expect(_rect(tester, i).left, _rect(tester, 0).left);
      expect(_rect(tester, i).width, _rect(tester, 0).width);
      expect(_rect(tester, i).top, greaterThan(_rect(tester, i - 1).top));
    }
  });
}
