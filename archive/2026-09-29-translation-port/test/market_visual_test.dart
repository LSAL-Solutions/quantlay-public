import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_page.dart';
import 'package:quantlay/features/explorer/game_switcher.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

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
    // The spread applied below asks at DraftKings' KC −2.5.
    rememberPulledLines();
  });
  for (final mode in ['light', 'dark', 'phone', 'large_text', 'checkpoint']) {
    testWidgets('market evidence surface $mode', (tester) async {
      final phone = mode == 'phone' || mode == 'large_text';
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(phone ? 390 : 1440, phone ? 844 : 1100);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final c = ExplorerController(repository: testExplorerRepository());
      await c.load(leadGameId);
      await c.market.load();
      c.market.putDraft(
        MarketClause(
          id: 'test',
          definition: MarketDefinition.forQuestion(
            c.bundle!,
            ExplorerQuestion.homeBySeven,
          )!,
        ),
      );
      c.market.apply();
      await tester.pumpWidget(
        RepaintBoundary(
          key: const ValueKey('market-golden'),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: mode == 'dark' || mode == 'checkpoint'
                ? QuantlayTheme.dark
                : QuantlayTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(mode == 'large_text' ? 2 : 1),
              ),
              child: child!,
            ),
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
      if (mode == 'checkpoint') {
        c.nextPath();
        c.checkpoint(2);
        await tester.pumpAndSettle();
      } else {
        final open = find.text('View matches');
        await tester.ensureVisible(open);
        await tester.pumpAndSettle();
        await tester.tap(open);
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byKey(const ValueKey('market-golden')),
        matchesGoldenFile('goldens/market_evidence_$mode.png'),
      );
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    });
  }
}
