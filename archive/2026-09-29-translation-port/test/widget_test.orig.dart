import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/main.dart';
import 'package:quantlay/model/masthead_motion.dart';
import 'package:quantlay/page.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/week_games_section.dart';
import 'package:quantlay/widgets/week_cutover_strip.dart';
import 'package:quantlay/widgets/quantlay_header.dart';

import 'support/explorer_fixture.dart';

Future<void> openPage(
  WidgetTester tester,
  double width, {
  bool dev = false,
}) async {
  tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(
    tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
  );
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 1000);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    dev
        ? MaterialApp(
            theme: QuantlayTheme.dark,
            home: QuantlayPage(
              showDev: true,
              explorerRepository: testExplorerRepository(),
            ),
          )
        : QuantlayApp(
            explorerRepository: testExplorerRepository(),
          ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final loader = FontLoader('Archivo')
      ..addFont(rootBundle.load('assets/fonts/Archivo.ttf'));
    await loader.load();
    await MastheadScene.load();
  });
  testWidgets(
    'Material boundaries render without overflow and keep navigation accessible',
    (tester) async {
      await openPage(tester, 390);
      for (final width in [
        320,
        390,
        599,
        600,
        839,
        840,
        1199,
        1200,
        1599,
        1600,
        1920,
      ]) {
        tester.view.physicalSize = Size(width.toDouble(), 1000);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Layout at $width');
        expect(find.byKey(const ValueKey('brand-home')), findsOneWidget);
        if (find.byKey(const ValueKey('compact-dock')).evaluate().isNotEmpty) {
          // Compact: the dock is the one navigation; the masthead keeps the
          // brand, the theme and the account, and no row of marks.
          expect(find.byKey(const ValueKey('nav-0')), findsNothing);
          expect(find.byTooltip('Open navigation'), findsNothing);
          for (final tab in ['games', 'week', 'happened', 'more']) {
            expect(find.byKey(ValueKey('compact-tab-$tab')), findsOneWidget);
          }
          expect(find.byKey(const ValueKey('compact-tab-ask')), findsNothing);
          expect(find.byKey(const ValueKey('compact-ask')), findsOneWidget);
        } else if (find.byKey(const ValueKey('nav-0')).evaluate().isEmpty) {
          expect(find.byTooltip('Open navigation'), findsOneWidget);
        } else {
          for (var index = 0; index < 5; index++) {
            expect(find.byKey(ValueKey('nav-$index')), findsOneWidget);
          }
        }
        expect(
          tester.getSize(find.byType(QuantlayHeader)).width,
          lessThanOrEqualTo(width),
        );
      }
    },
  );

  testWidgets('the compact header stays fixed before and after scrolling', (
    tester,
  ) async {
    await openPage(tester, 1440);
    // The header stays still even when the rest of the app allows motion.
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: false);
    await tester.pumpAndSettle();
    final pageScroll = find.byKey(const ValueKey('page-scroll'));
    final header = find.byType(QuantlayHeader);
    final headerBounds = tester.getRect(header);
    final navBounds = tester.getRect(find.byKey(const ValueKey('nav-0')));
    expect(tester.widget<QuantlayHeader>(header).expanded, isFalse);
    for (final distance in [-400.0, -1200.0, 10000.0]) {
      await tester.drag(pageScroll, Offset(0, distance));
      await tester.pump();
      expect(tester.getRect(header), headerBounds);
      expect(tester.getRect(find.byKey(const ValueKey('nav-0'))), navBounds);
      await tester.pumpAndSettle();
      expect(tester.getRect(header), headerBounds);
      expect(tester.getRect(find.byKey(const ValueKey('nav-0'))), navBounds);
    }
    expect(tester.takeException(), isNull);
  });


  testWidgets('mobile navigation, the games band, and local questions work', (
    tester,
  ) async {
    await openPage(tester, 390);
    // The dock starts collapsed: the Ask pill opens it.
    await tester.tap(find.byKey(const ValueKey('compact-ask-survivor-action')));
    await tester.pumpAndSettle();
    // Games opens the explorer from the dock, the one navigation here.
    await tester.tap(find.byKey(const ValueKey('compact-tab-games')));
    await tester.pumpAndSettle();
    final explorerRoute = find.byKey(const ValueKey('workspace-scroll'));
    expect(explorerRoute, findsOneWidget);
    // A tap outside the open dock only closes it; it never lands on what
    // lies beneath, so the brand takes a second tap.
    await tester.tap(find.byKey(const ValueKey('brand-home')));
    await tester.pumpAndSettle();
    expect(explorerRoute, findsOneWidget);
    expect(find.byKey(const ValueKey('compact-dock-barrier')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('brand-home')));
    await tester.pumpAndSettle();
    expect(explorerRoute, findsNothing);
    // No feed here, so no week entry: the page claims no state for the week
    // and draws no week block of its own; the hero still holds its game.
    expect(find.byType(WeekGamesSection), findsNothing);
    expect(find.byType(WeekCutoverStrip), findsNothing);
    // What if sits behind More, whose tab wears the marks behind it.
    await tester.tap(find.byKey(const ValueKey('compact-ask-survivor-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('compact-tab-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('compact-more-2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('what-if-page')), findsOneWidget);
    expect(find.text('Build around\nyour team.'), findsOneWidget);
    expect(find.text('PRO / MAX'), findsOneWidget);
    // The dock stays open across the page change; its grabber closes it.
    await tester.tap(find.byKey(const ValueKey('compact-dock-grabber')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('compact-dock-barrier')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('game-tool-chat')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('what-if-composer')),
      'KC',
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Send question'));
    await tester.tap(find.byTooltip('Send question'));
    await tester.pumpAndSettle();
    expect(find.text('Kansas City · my view'), findsOneWidget);
    await tester.tap(find.byTooltip('Close chat'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('brand-home')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('what-if-page')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('preview uses its own Material window size', (tester) async {
    await openPage(tester, 1440, dev: true);
    await tester.tap(find.text('Preview sizes'));
    await tester.pumpAndSettle();
    expect(find.text('Responsive preview'), findsOneWidget);
    expect(find.textContaining('390 logical pixels'), findsOneWidget);
    expect(find.byType(QuantlayHeader), findsNWidgets(2));
    await tester.tap(find.text('Medium 768'));
    await tester.pumpAndSettle();
    expect(find.textContaining('768 logical pixels'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
