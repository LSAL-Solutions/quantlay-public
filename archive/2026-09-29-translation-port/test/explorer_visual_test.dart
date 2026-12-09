import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/briefing/briefing_item.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_card.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_repository.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The quick questions ask at the game's own lines (support/game_lines_fixture.dart).
  setUpAll(rememberPulledLines);
  setUpAll(() async {
    for (final font in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('QuantlayMono', 'assets/fonts/IBMPlexMono-Regular.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(font.$1)..addFont(rootBundle.load(font.$2))).load();
    }
  });
  testWidgets('retained explorer returning', (tester) async {
    tester.view.physicalSize = const Size(1050, 1300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    final assets = ExplorerTestAssets();
    final c = ExplorerController(
      repository: ExplorerRepository(assets: assets),
    );
    await c.load(leadGameId);
    c.choose(ExplorerQuestion.homeBySeven);
    const key = ValueKey('explorer-golden');
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: QuantlayTheme.dark,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ExplorerLeadCard(
                controller: c,
                briefingRepository: BriefingRepository(assets: assets),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('SAVED GAME'), findsOneWidget);
    expect(find.text('How the market sees this game.'), findsOneWidget);
    expect(find.text('Denver at Kansas City'), findsOneWidget);
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/explorer_returning.png'),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
  });
}
