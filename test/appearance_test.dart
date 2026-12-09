import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/main.dart';
import 'package:quantlay/page.dart';
import 'package:quantlay/features/explorer/game_switcher.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/model/masthead_motion.dart';

import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final f in [
      ('Newsreader', 'assets/fonts/Newsreader.ttf'),
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(f.$1)..addFont(rootBundle.load(f.$2))).load();
    }
    await MastheadScene.load();
    await TeamMedia.load();
  });

  void viewport(WidgetTester tester, Size size) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
  }

  test('retired appearances migrate to the matching smooth scheme', () {
    expect(QuantlayAppearance.values.length, 3);
    expect(QuantlayAppearance.parse('plasterLight'), QuantlayAppearance.light);
    expect(QuantlayAppearance.parse('plasterDark'), QuantlayAppearance.dark);
  });

  testWidgets(
    'all three appearances preserve the mounted homepage and return to system',
    (tester) async {
      viewport(tester, const Size(1440, 1000));
      await tester.pumpWidget(
        QuantlayApp(
          explorerRepository: testExplorerRepository(),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(QuantlayPage))).brightness,
        Brightness.light,
      );
      final state = tester.state(find.byType(QuantlayPage));
      for (final value in [
        QuantlayAppearance.light,
        QuantlayAppearance.dark,
        QuantlayAppearance.system,
      ]) {
        await tester.ensureVisible(find.byTooltip('Appearance').first);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Appearance').first);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey('theme-${value.name}')));
        await tester.pumpAndSettle();
        expect(tester.state(find.byType(QuantlayPage)), same(state));
        final context = tester.element(find.byType(QuantlayPage));
        expect(QuantlayThemeMode.maybeOf(context)!.appearance, value);
        expect(context.qlScheme.surface.a, 1);
        expect(tester.takeException(), isNull);
      }
      tester.binding.platformDispatcher.platformBrightnessTestValue =
          Brightness.dark;
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(QuantlayPage))).brightness,
        Brightness.dark,
      );
      tester.binding.platformDispatcher.platformBrightnessTestValue =
          Brightness.light;
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(QuantlayPage))).brightness,
        Brightness.light,
      );
      tester.binding.platformDispatcher.clearPlatformBrightnessTestValue();
    },
  );
}
