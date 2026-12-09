import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/highlights/highlight_cards.dart';
import 'package:quantlay/features/homepage/home_analysis.dart';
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
  });
  for (final returning in [false, true]) {
    for (final variant in ['desktop', 'phone', 'light']) {
      testWidgets('explore ${returning ? 'expanded' : 'collapsed'} $variant', (
        tester,
      ) async {
        final phone = variant == 'phone', width = phone ? 390.0 : 1280.0;
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, phone ? 2100 : 730);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final b = await leadBundle();
        final items = await HomepageRepository(assets: ExplorerTestAssets())
            .exploreExamples([b]);
        const key = ValueKey('analysis-golden');
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: variant == 'light'
                  ? QuantlayTheme.light
                  : QuantlayTheme.dark,
              home: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: QuantlayHighlights(items: items, onOpen: (_) {}),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (returning) {
          await tester.tap(find.text('Show more'));
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byKey(key),
          matchesGoldenFile(
            'goldens/explore_${returning ? 'expanded' : 'collapsed'}_$variant.png',
          ),
        );
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
}
