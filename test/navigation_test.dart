import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'dart:ui' show PointerDeviceKind, Tristate;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/model/navigation_destinations.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/navigation.dart';
import 'package:quantlay/widgets/navigation_rule.dart';

/// Pumps the navigation on its own so each interaction state can be inspected.
Future<List<int>> pumpNavigation(
  WidgetTester tester, {
  int selected = 0,
  QuantlayNavigationPlacement placement = QuantlayNavigationPlacement.tray,
  double width = 1440,
  double textScale = 1,
  bool animate = false,
  ThemeData? theme,
}) async {
  final taps = <int>[];
  tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: !animate);
  addTearDown(
    tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
  );
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 800);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme ?? QuantlayTheme.dark,
      home: Builder(
        builder: (context) => MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: QuantlayNavigation(
                selected: selected,
                onSelect: taps.add,
                placement: placement,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return taps;
}

/// The destination in position [index] of the list; its key carries its
/// section, which is not its position once a section retires.
Finder navAt(int index) =>
    find.byKey(ValueKey('nav-${quantlayDestinations[index].section}'));

ShapeMark markAt(WidgetTester tester, int index) => tester.widget<ShapeMark>(
  find.descendant(of: navAt(index), matching: find.byType(ShapeMark)),
);

ShapeDecoration silhouetteAt(WidgetTester tester, int index) =>
    tester
            .widget<Container>(
              find.descendant(
                of: navAt(index),
                matching: find.byKey(const ValueKey('shape-mark-silhouette')),
              ),
            )
            .decoration!
        as ShapeDecoration;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
      'Archivo',
    )..addFont(rootBundle.load('assets/fonts/Archivo.ttf'))).load();
  });

  testWidgets('every destination shows its label and its own silhouette', (
    tester,
  ) async {
    await pumpNavigation(tester);
    for (final destination in quantlayDestinations) {
      expect(find.text(destination.label), findsOneWidget);
    }
    final shapes = {
      for (final (index, _) in quantlayDestinations.indexed)
        silhouetteAt(tester, index).shape.runtimeType,
    };
    expect(shapes.length, quantlayDestinations.length);
  });

  testWidgets('the compact bar keeps the order, shapes and short labels', (
    tester,
  ) async {
    await pumpNavigation(
      tester,
      placement: QuantlayNavigationPlacement.bar,
      width: 390,
    );
    for (final (index, destination) in quantlayDestinations.indexed) {
      expect(find.text(destination.compactLabel), findsOneWidget);
      expect(markAt(tester, index).destination.route, destination.route);
    }
  });

  testWidgets('exactly one destination is selected, and selection follows it', (
    tester,
  ) async {
    final last = quantlayDestinations.last;
    for (final (current, destination) in quantlayDestinations.indexed) {
      final taps = await pumpNavigation(
        tester,
        selected: destination.section,
      );
      final filled = [
        for (final (index, _) in quantlayDestinations.indexed)
          if (markAt(tester, index).selected) index,
      ];
      expect(filled, [current]);
      // One signal for one state: every mark keeps its outline and nothing
      // fills; the current one differs only in its stroke's colour.
      final other = current == 0 ? 1 : 0;
      final mine = (silhouetteAt(tester, current).shape as OutlinedBorder).side;
      final theirs = (silhouetteAt(tester, other).shape as OutlinedBorder).side;
      expect(silhouetteAt(tester, current).color, Colors.transparent);
      expect(silhouetteAt(tester, other).color, Colors.transparent);
      expect(mine.width, 2);
      expect(theirs.width, 2);
      expect(mine.color, isNot(theirs.color));
      expect(find.byType(NavigationField), findsOneWidget);
      expect(
        tester.widget<NavigationField>(find.byType(NavigationField)).selected,
        destination.section,
      );
      await tester.tap(find.byKey(ValueKey('nav-${last.section}')));
      expect(taps, [last.section]);
    }
  });

  testWidgets('the whole destination is a target of at least 48 by 48', (
    tester,
  ) async {
    for (final placement in QuantlayNavigationPlacement.values) {
      final taps = await pumpNavigation(
        tester,
        placement: placement,
        width: placement == QuantlayNavigationPlacement.bar ? 320 : 1440,
      );
      for (final (index, _) in quantlayDestinations.indexed) {
        final size = tester.getSize(navAt(index));
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      }
      // The label, not just the shape, activates the destination.
      final last = quantlayDestinations.last;
      await tester.tap(
        find.text(
          placement == QuantlayNavigationPlacement.bar
              ? last.compactLabel
              : last.label,
        ),
      );
      expect(taps, [last.section]);
    }
  },
      // Nothing to target or activate while the navigation has no
      // destinations (Games left it 2026-09-30).
      skip: quantlayDestinations.isEmpty);

  testWidgets('hover and keyboard focus are visible without moving selection', (
    tester,
  ) async {
    await pumpNavigation(tester, selected: 0);
    final nav = QuantlayTheme.dark.extension<QuantlayNavigationColors>()!;
    Color labelColour(int index) => tester
        .widget<Text>(
          find.descendant(of: navAt(index), matching: find.byType(Text)),
        )
        .style!
        .color!;
    BoxDecoration outline(int index) =>
        tester
                .widgetList<Container>(
                  find.descendant(
                    of: navAt(index),
                    matching: find.byType(Container),
                  ),
                )
                .firstWhere((box) => box.foregroundDecoration != null)
                .foregroundDecoration!
            as BoxDecoration;

    expect(labelColour(1), nav.inactive);
    expect(outline(1).border!.top.color, Colors.transparent);

    final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.addPointer(location: tester.getCenter(navAt(1)));
    addTearDown(pointer.removePointer);
    await tester.pumpAndSettle();
    expect(
      labelColour(1),
      QuantlayTheme.dark.colorScheme.onSurface,
      reason: 'hover uses neutral ink; clay still names the selected page',
    );
    expect(markAt(tester, 0).selected, isTrue, reason: 'selection unchanged');
    expect(markAt(tester, 1).selected, isFalse);

    final focusNode = tester
        .widget<InkWell>(
          find.descendant(
            of: navAt(quantlayDestinations.length - 1),
            matching: find.byType(InkWell),
          ),
        )
        .focusNode;
    expect(focusNode, isNull, reason: 'InkWell owns its focus node');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final focused = [
      for (final (index, _) in quantlayDestinations.indexed)
        if (outline(index).border!.top.color == nav.focus) index,
    ];
    expect(focused.length, 1, reason: 'one visible focus outline');
    expect(
      markAt(tester, 0).selected,
      isTrue,
      reason: 'focus is not selection',
    );
  });

  testWidgets('enter activates the focused destination', (tester) async {
    final taps = await pumpNavigation(tester, selected: 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(taps, isNotEmpty);
  },
      // Nothing to target or activate while the navigation has no
      // destinations (Games left it 2026-09-30).
      skip: quantlayDestinations.isEmpty);

  testWidgets('a screen reader hears the destination and its state once', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final last = quantlayDestinations.last;
    await pumpNavigation(
      tester,
      selected: last.section,
      placement: QuantlayNavigationPlacement.bar,
      width: 390,
    );
    expect(find.bySemanticsLabel(last.label), findsOneWidget);
    final node = tester.getSemantics(navAt(quantlayDestinations.length - 1));
    expect(node.flagsCollection.isSelected, Tristate.isTrue);
    expect(node.flagsCollection.isButton, isTrue);
    expect(
      tester.getSemantics(navAt(0)).flagsCollection.isSelected,
      Tristate.isFalse,
    );
    handle.dispose();
  });

  testWidgets('reduced motion removes the press and selection animation', (
    tester,
  ) async {
    await pumpNavigation(tester);
    expect(
      tester
          .widget<AnimatedScale>(
            find.descendant(
              of: find.byKey(const ValueKey('nav-0')),
              matching: find.byType(AnimatedScale),
            ),
          )
          .duration,
      Duration.zero,
    );
    await pumpNavigation(tester, animate: true);
    final scale = tester.widget<AnimatedScale>(
      find.descendant(
        of: find.byKey(const ValueKey('nav-0')),
        matching: find.byType(AnimatedScale),
      ),
    );
    // The press follows the theme's motion token, not a literal.
    expect(
      scale.duration,
      tester.element(find.byKey(const ValueKey('nav-0'))).qlMotion,
    );
    expect(scale.scale, 1);
  });

  testWidgets('large text opens the current mark and name as a dropdown', (
    tester,
  ) async {
    final taps = await pumpNavigation(tester, textScale: 4.5, selected: 1);
    final trigger = find.byKey(const ValueKey('nav-sections'));
    expect(trigger, findsOneWidget);
    expect(find.text('Games'), findsOneWidget);
    expect(find.byIcon(Icons.menu), findsNothing);
    expect(find.byIcon(Icons.expand_more), findsOneWidget);
    expect(
      tester.widget<ShapeMark>(find.byType(ShapeMark)).destination,
      quantlayDestinations[1],
    );
    await tester.tap(trigger);
    await tester.pumpAndSettle();
    for (final destination in quantlayDestinations) {
      final row = find.byKey(ValueKey('nav-section-${destination.section}'));
      expect(row, findsOneWidget);
      expect(
        find.descendant(of: row, matching: find.text(destination.label)),
        findsOneWidget,
      );
      expect(
        tester
            .widget<ShapeMark>(
              find.descendant(of: row, matching: find.byType(ShapeMark)),
            )
            .destination,
        destination,
      );
    }
    // The first destination is not the current one (Games is).
    final first = quantlayDestinations.first;
    final row = find.byKey(ValueKey('nav-section-${first.section}'));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(taps, [first.section]);
    expect(row, findsNothing);
    await tester.tap(trigger);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('nav-section-0')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the tail goes first, then inactive labels, never the marks', (
    tester,
  ) async {
    for (final width in [
      1440.0,
      900.0,
      899.0,
      760.0,
      759.0,
      600.0,
      599.0,
      390.0,
      320.0,
    ]) {
      for (
        var selected = 0;
        selected < quantlayDestinations.length;
        selected++
      ) {
        final taps = await pumpNavigation(
          tester,
          width: width,
          selected: quantlayDestinations[selected].section,
        );
        expect(
          find.byKey(const ValueKey('nav-sections')),
          findsNothing,
          reason: 'every mark fits at $width, selected $selected',
        );
        expect(
          tester.widget<NavigationField>(find.byType(NavigationField)).enabled,
          width >= 900,
        );
        for (final (i, destination) in quantlayDestinations.indexed) {
          final target = navAt(i);
          expect(target, findsOneWidget);
          expect(markAt(tester, i).destination, destination);
          expect(tester.getSize(target).width, greaterThanOrEqualTo(44));
          expect(tester.getSize(target).height, greaterThanOrEqualTo(44));
          expect(
            find.text(destination.label),
            width >= 760 || selected == i ? findsOneWidget : findsNothing,
          );
          expect(find.bySemanticsLabel(destination.label), findsOneWidget);
        }
        if (width < 600) expect(markAt(tester, selected).extent, 22);
        final next = (selected + 1) % quantlayDestinations.length;
        await tester.tap(navAt(next));
        expect(taps, [quantlayDestinations[next].section]);
        expect(
          tester.takeException(),
          isNull,
          reason: '$width, selected $selected',
        );
      }
    }
  });

  testWidgets('resizing keeps keyboard focus on the same destination', (
    tester,
  ) async {
    final taps = await pumpNavigation(tester, selected: 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final focused = FocusManager.instance.primaryFocus;
    expect(focused, isNotNull);
    for (final width in [840.0, 390.0, 1440.0]) {
      tester.view.physicalSize = Size(width, 800);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(focused));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(taps.last, 0);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('the phone bar keeps its labels and never draws a tail', (
    tester,
  ) async {
    for (final width in [320.0, 390.0, 599.0]) {
      await pumpNavigation(
        tester,
        placement: QuantlayNavigationPlacement.bar,
        width: width,
      );
      expect(find.byType(NavigationField), findsNothing);
      expect(find.byKey(const ValueKey('nav-sections')), findsNothing);
      for (final destination in quantlayDestinations) {
        expect(find.text(destination.compactLabel), findsOneWidget);
        expect(find.bySemanticsLabel(destination.label), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'new navigation inherits responsive geometry from either site theme',
    (tester) async {
      for (final scheme in [QuantlayColors.light, QuantlayColors.dark]) {
        final geometry = const QuantlayNavigationLayout().copyWith(
          tailFrom: 1600,
          allLabelsFrom: 1500,
          smallMarksBelow: 1450,
          smallMarkExtent: 24,
        );
        final last = quantlayDestinations.length - 1;
        await pumpNavigation(
          tester,
          selected: quantlayDestinations[last].section,
          theme: QuantlayTheme.build(scheme, navigation: geometry),
        );
        expect(
          tester.widget<NavigationField>(find.byType(NavigationField)).enabled,
          isFalse,
        );
        expect(find.text(quantlayDestinations[last].label), findsOneWidget);
        expect(find.text(quantlayDestinations.first.label), findsNothing);
        expect(markAt(tester, last).extent, 24);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('the hover highlight is the destination own silhouette', (
    tester,
  ) async {
    await pumpNavigation(tester, animate: true);
    ShapeDecoration highlightAt(int index) =>
        tester
                .widgetList<AnimatedContainer>(
                  find.descendant(
                    of: navAt(index),
                    matching: find.byType(AnimatedContainer),
                  ),
                )
                // The highlight is listed before the mark, so it paints behind it.
                .first
                .decoration!
            as ShapeDecoration;
    for (final (index, destination) in quantlayDestinations.indexed) {
      expect(
        highlightAt(index).shape.runtimeType,
        silhouetteAt(tester, index).shape.runtimeType,
        reason: '${destination.label} lights its own shape',
      );
      expect(
        highlightAt(index).color,
        Colors.transparent,
        reason: 'nothing is lit until a pointer arrives',
      );
    }
    // A pointer on one destination lights that one, and only that one.
    final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.addPointer(location: Offset.zero);
    addTearDown(pointer.removePointer);
    await pointer.moveTo(tester.getCenter(navAt(1)));
    await tester.pumpAndSettle();
    expect(highlightAt(1).color, isNot(Colors.transparent));
    expect(highlightAt(0).color, Colors.transparent);
    // And it never moves a label: the highlight is positioned, not laid out.
    final label = find.descendant(
      of: navAt(1),
      matching: find.text(quantlayDestinations[1].label),
    );
    final before = tester.getRect(label);
    await pointer.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(tester.getRect(label), before);
    expect(tester.takeException(), isNull);
  });
}
