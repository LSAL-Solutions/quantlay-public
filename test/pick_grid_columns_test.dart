import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/picks/pick_sides.dart';
import 'package:quantlay/theme.dart';

// The pick chips on every phone (owner 2026-10-03: "make sure that all compact have same formatting ... make it fit
// 2 column like pro max"): two equal columns at an iPhone SE, 16 and 16 Pro Max width, a long side shrunk to its
// column rather than stacked or cut.
const labels = ['PIT −3 · 34 in 100', 'CLE +3 · 62 in 100', 'PIT to win · 43 in 100', 'CLE to win · 57 in 100',
    'Over 38 · 54 in 100', 'Under 38 · 46 in 100'];

void main() {
  setUpAll(() async {
    await (FontLoader('Archivo')..addFont(rootBundle.load('assets/fonts/Archivo.ttf'))).load();
    await (FontLoader('Newsreader')..addFont(rootBundle.load('assets/fonts/Newsreader.ttf'))).load();
  });

  Future<void> pump(WidgetTester tester, double screen) async {
    tester.view.physicalSize = Size(screen, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: QuantlayTheme.dark,
      home: Scaffold(
        body: Padding(
          // the page's 16 and the card's 24 on each side, as the Props tab lays the grid
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: PickGrid(
            labels: labels,
            chip: (i, label) => FilterChip(key: ValueKey('chip-$i'), label: label, selected: false, showCheckmark: false, onSelected: (_) {}),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  for (final screen in [375.0, 393.0, 440.0]) {
    testWidgets('two equal columns on a $screen-wide phone, pairs side by side', (tester) async {
      await pump(tester, screen);
      final grid = screen - 80;
      final half = (grid - PickGrid.gap) / 2;
      for (var pair = 0; pair < 3; pair++) {
        final left = tester.getRect(find.byKey(ValueKey('chip-${pair * 2}')));
        final right = tester.getRect(find.byKey(ValueKey('chip-${pair * 2 + 1}')));
        expect(left.top, right.top, reason: 'pair $pair on one row');
        expect(left.width, moreOrLessEquals(half, epsilon: .5));
        expect(right.left - left.right, moreOrLessEquals(PickGrid.gap, epsilon: .5));
      }
      expect(tester.takeException(), isNull);
      // A side shrinks only as much as its column asks: never below 80% of its size at these widths.
      for (final box in tester.widgetList<FittedBox>(find.byType(FittedBox))) {
        expect(box.fit, BoxFit.scaleDown);
      }
      // One type size across the grid: every side shrinks by the same factor, never below 80%.
      final scales = {
        for (final element in find.byType(FittedBox).evaluate())
          ((element.renderObject! as RenderBox).size.width /
                  tester.getSize(find.descendant(of: find.byWidget(element.widget), matching: find.byType(SizedBox)).first).width)
              .toStringAsFixed(3),
      };
      expect(scales, hasLength(1), reason: 'every side at one size: $scales');
      expect(double.parse(scales.single), greaterThanOrEqualTo(.8));
    });
  }

  testWidgets('a wide screen whose columns cannot hold a side still stacks it whole', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: QuantlayTheme.dark,
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 260,
            child: PickGrid(
              labels: labels,
              chip: (i, label) => FilterChip(key: ValueKey('chip-$i'), label: label, selected: false, showCheckmark: false, onSelected: (_) {}),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(const ValueKey('chip-0'))).width, moreOrLessEquals(260, epsilon: .5));
  });
}
