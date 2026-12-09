import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_page.dart';
import 'package:quantlay/features/explorer/game_switcher.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final f in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(f.$1)..addFont(rootBundle.load(f.$2))).load();
    }
    await TeamMedia.load();
  });
  for (final variant in [
    'desktop',
    'light',
    'phone',
    'analyst',
    'analyst_desktop',
    'player',
  ]) {
    testWidgets('selected workspace $variant', (tester) async {
      final mobile =
          variant == 'phone' || variant == 'analyst' || variant == 'player';
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(mobile ? 390 : 1600, mobile ? 844 : 1550);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final c = ExplorerController(repository: testExplorerRepository());
      await c.load('2026_01_NE_SEA');
      c.choose(ExplorerQuestion.homeWin);
      const key = ValueKey('workspace-golden');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: variant == 'light'
                ? QuantlayTheme.light
                : QuantlayTheme.dark,
            home: ExplorerPage(controller: c),
          ),
        ),
      );
      await tester.runAsync(() async {
        final context = tester.element(find.byType(ExplorerPage));
        for (final media in TeamMedia.cached!.teams.values) {
          for (final kind in ['logo', 'logoDark']) {
            final path = media[kind]?['path'] as String?;
            if (path != null && context.mounted) {
              await precacheImage(AssetImage(path), context);
            }
          }
        }
      });
      await tester.pumpAndSettle();
      if (variant.startsWith('analyst')) {
        await tester.tap(find.byKey(const ValueKey('game-tool-chat')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('workspace-composer')),
          'Show Seattle wins',
        );
        await tester.pump();
        await tester.tap(find.byTooltip('Send question'));
        await tester.pumpAndSettle();
      }
      if (variant == 'player') {
        final handle = tester.ensureSemantics();
        final player = find.bySemanticsLabel(
          'View Jaxon Smith-Njigba, 185 recorded targets in 2025',
        );
        await tester.ensureVisible(player);
        await tester.pumpAndSettle();
        await tester.tap(player);
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          for (final element in find.byType(Image).evaluate()) {
            await precacheImage((element.widget as Image).image, element);
          }
        });
        await tester.pumpAndSettle();
        handle.dispose();
      }
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/workspace_$variant.png'),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
    });
  }
}
