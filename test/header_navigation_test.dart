import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/model/masthead_motion.dart';
import 'package:quantlay/layout/compact_layout.dart';
import 'package:quantlay/model/navigation_destinations.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/navigation.dart';
import 'package:quantlay/widgets/navigation_rule.dart';
import 'package:quantlay/widgets/quantlay_header.dart';

void main() {
  setUpAll(() async {
    await (FontLoader(
      'Archivo',
    )..addFont(rootBundle.load('assets/fonts/Archivo.ttf'))).load();
    await MastheadScene.load();
  });

  // The destination whose name is longest: the one that must still fit.
  final longest = quantlayDestinations.reduce(
    (a, b) => a.label.length >= b.label.length ? a : b,
  );
  final other = quantlayDestinations.firstWhere((d) => d != longest);
  final marks = quantlayDestinations.length;

  Future<List<int>> pumpHeader(
    WidgetTester tester, {
    required double width,
    double height = 900,
    double scale = 1,
    int selected = 1,
    ThemeData? theme,
    double? progress,
    bool bottomNavigation = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, height);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final taps = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? QuantlayTheme.light,
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          maxScaleFactor: scale,
          child: bottomNavigation
              ? QCompactDockPresence(miniBar: true, child: child!)
              : child!,
        ),
        home: Scaffold(
          body: Padding(
            padding: EdgeInsets.symmetric(horizontal: width >= 1200 ? 40 : 24),
            child: Align(
              alignment: Alignment.topCenter,
              child: QuantlayHeader(
                expanded: false,
                selected: selected,
                onSelect: taps.add,
                progress: progress,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return taps;
  }

  testWidgets(
    'the desktop header keeps every mark through its former hamburger widths',
    (tester) async {
      for (final theme in [QuantlayTheme.light, QuantlayTheme.dark]) {
        for (final width in [1512.0, 1100.0, 1024.0, 900.0, 840.0, 820.0]) {
          final taps = await pumpHeader(
            tester,
            width: width,
            theme: theme,
            selected: longest.section,
          );
          expect(find.byIcon(Icons.menu), findsNothing);
          expect(find.byKey(const ValueKey('nav-sections')), findsNothing);
          expect(find.text(longest.label), findsOneWidget);
          for (final destination in quantlayDestinations) {
            final target = find.byKey(ValueKey('nav-${destination.section}'));
            expect(target, findsOneWidget);
            final bounds = tester.getRect(target);
            expect(bounds.left, greaterThanOrEqualTo(24));
            expect(bounds.right, lessThanOrEqualTo(width - 24));
            expect(bounds.width, greaterThanOrEqualTo(44));
            expect(bounds.height, greaterThanOrEqualTo(44));
          }
          if (width < 900) {
            expect(
              tester
                  .widget<NavigationField>(find.byType(NavigationField))
                  .enabled,
              isFalse,
            );
          }
          await tester.tap(find.byKey(ValueKey('nav-${other.section}')));
          expect(taps, [other.section]);
          expect(
            tester.takeException(),
            isNull,
            reason: '$width ${theme.brightness}',
          );
        }
      }
    },
  );

  testWidgets('a short window keeps every mark instead of a menu', (
    tester,
  ) async {
    await pumpHeader(tester, width: 1024, height: 480);
    expect(find.byType(ShapeMark), findsNWidgets(marks));
    expect(find.byIcon(Icons.menu), findsNothing);
    expect(find.text('Games'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'large text uses the active mark and name and retains the destinations in its list',
    (tester) async {
      final taps = await pumpHeader(tester, width: 1024, scale: 3);
      final trigger = find.byKey(const ValueKey('nav-sections'));
      expect(trigger, findsOneWidget);
      expect(find.text('Games'), findsOneWidget);
      expect(find.byIcon(Icons.menu), findsNothing);
      await tester.tap(trigger);
      await tester.pumpAndSettle();
      for (final destination in quantlayDestinations) {
        final item = find.byKey(ValueKey('nav-section-${destination.section}'));
        expect(
          find.descendant(of: item, matching: find.byType(ShapeMark)),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: item,
            matching: find.text(destination.label),
          ),
          findsOneWidget,
        );
      }
      // Games is current; the list still opens every other destination.
      final first = quantlayDestinations.first;
      await tester.tap(find.byKey(ValueKey('nav-section-${first.section}')));
      await tester.pumpAndSettle();
      expect(taps, [first.section]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'the full current name fits at enlarged text without hiding utilities',
    (tester) async {
      await pumpHeader(
        tester,
        width: 840,
        scale: 4.5,
        selected: longest.section,
      );
      final trigger = find.byKey(const ValueKey('nav-sections'));
      expect(trigger, findsOneWidget);
      final label = find.descendant(
        of: trigger,
        matching: find.text(longest.label),
      );
      final text = tester.renderObject<RenderBox>(label);
      final target = tester.getRect(trigger);
      expect(tester.getRect(label).left, greaterThanOrEqualTo(target.left));
      expect(tester.getRect(label).right, lessThanOrEqualTo(target.right));
      expect(text.size.height, greaterThan(50));
      expect(
        text.getMaxIntrinsicWidth(double.infinity),
        lessThanOrEqualTo(text.size.width + .1),
      );
      expect(find.byKey(const ValueKey('support-work-entry')), findsOneWidget);
      expect(find.byKey(const ValueKey('account-entry')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('the compact header keeps its marks even with a bottom dock', (
    tester,
  ) async {
    await pumpHeader(tester, width: 390, bottomNavigation: true);
    expect(find.byType(QuantlayNavigation), findsOneWidget);
    expect(find.byType(ShapeMark), findsNWidgets(marks));
    expect(find.byIcon(Icons.menu), findsNothing);
    expect(find.byKey(const ValueKey('account-entry')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a standalone compact page always retains the navigation row', (
    tester,
  ) async {
    for (final width in [320.0, 390.0, 600.0, 819.0]) {
      final taps = await pumpHeader(
        tester,
        width: width,
        selected: longest.section,
      );
      expect(find.byType(ShapeMark), findsNWidgets(marks));
      expect(find.byIcon(Icons.menu), findsNothing);
      expect(find.text(longest.label), findsOneWidget);
      await tester.tap(find.byKey(ValueKey('nav-${other.section}')));
      expect(taps, [other.section]);
      expect(tester.takeException(), isNull, reason: '$width');
    }
  });

  testWidgets('the masthead transition never swaps marks for a hamburger', (
    tester,
  ) async {
    for (final progress in [.25, .7, .95]) {
      await pumpHeader(tester, width: 840, progress: progress);
      expect(find.byType(ShapeMark), findsNWidgets(marks));
      expect(find.byIcon(Icons.menu), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });
}
