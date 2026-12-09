import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/model/navigation_destinations.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/progress.dart';

Future<void> pumpProgress(
  WidgetTester tester, {
  double? value,
  double extent = 96,
  String label = 'Loading',
  bool animate = true,
}) async {
  tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: !animate);
  addTearDown(
    tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
  );
  await tester.pumpWidget(
    MaterialApp(
      theme: QuantlayTheme.dark,
      home: Scaffold(
        body: Center(
          child: QuantlayProgress(value: value, extent: extent, label: label),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 16));
}

/// The painter currently on screen.
CustomPainter painterOf(WidgetTester tester) => tester
    .widget<CustomPaint>(
      find.descendant(
        of: find.byType(QuantlayProgress),
        matching: find.byType(CustomPaint),
      ),
    )
    .painter!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
      'Archivo',
    )..addFont(rootBundle.load('assets/fonts/Archivo.ttf'))).load();
  });

  testWidgets('the ring turns while indeterminate and the mark cycles', (
    tester,
  ) async {
    await pumpProgress(tester);
    final first = painterOf(tester);
    // A shape from the navigation vocabulary is on screen.
    expect(find.byType(DecoratedBox), findsWidgets);
    await tester.pump(const Duration(milliseconds: 400));
    expect(painterOf(tester), isNot(equals(first)), reason: 'the arc advances');
    // Across one mark period every silhouette appears.
    final seen = <Type>{};
    for (var step = 0; step < 24; step++) {
      for (final box in tester.widgetList<DecoratedBox>(
        find.descendant(
          of: find.byType(QuantlayProgress),
          matching: find.byType(DecoratedBox),
        ),
      )) {
        seen.add((box.decoration as ShapeDecoration).shape.runtimeType);
      }
      await tester.pump(const Duration(milliseconds: 140));
    }
    expect(seen.length, quantlayDestinations.length);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a determinate ring holds still at its value', (tester) async {
    await pumpProgress(tester, value: .4);
    final first = painterOf(tester);
    await tester.pump(const Duration(milliseconds: 700));
    expect(
      painterOf(tester),
      equals(first),
      reason: 'a known value does not sweep',
    );
    await pumpProgress(tester, value: 0);
    expect(tester.takeException(), isNull);
    await pumpProgress(tester, value: 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion holds the ring and the mark still', (
    tester,
  ) async {
    await pumpProgress(tester, animate: false);
    final first = painterOf(tester);
    await tester.pump(const Duration(milliseconds: 900));
    expect(painterOf(tester), equals(first));
    // One silhouette, not a cross-fade.
    expect(
      find.descendant(
        of: find.byType(QuantlayProgress),
        matching: find.byType(DecoratedBox),
      ),
      findsOneWidget,
    );
    // pumpAndSettle is only possible because nothing repeats.
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a small ring drops the mark and keeps its size', (tester) async {
    await pumpProgress(tester, extent: 24);
    expect(tester.getSize(find.byType(QuantlayProgress)), const Size(24, 24));
    expect(
      find.descendant(
        of: find.byType(QuantlayProgress),
        matching: find.byType(DecoratedBox),
      ),
      findsNothing,
    );
    await pumpProgress(tester, extent: 120);
    expect(tester.getSize(find.byType(QuantlayProgress)), const Size(120, 120));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a screen reader hears what is loading and how far', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpProgress(tester, label: 'Loading the retained game');
    final node = tester.getSemantics(find.byType(QuantlayProgress));
    expect(node.label, 'Loading the retained game');
    expect(node.value, isEmpty, reason: 'no value while indeterminate');
    await pumpProgress(tester, value: .42, label: 'Loading the retained game');
    expect(tester.getSemantics(find.byType(QuantlayProgress)).value, '42%');
    expect(
      tester
          .getSemantics(find.byType(QuantlayProgress))
          .flagsCollection
          .isSelected,
      Tristate.none,
    );
    handle.dispose();
  });

  testWidgets('it stops its tickers when it leaves the tree', (tester) async {
    await pumpProgress(tester);
    await tester.pumpWidget(
      MaterialApp(theme: QuantlayTheme.dark, home: const SizedBox.shrink()),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
