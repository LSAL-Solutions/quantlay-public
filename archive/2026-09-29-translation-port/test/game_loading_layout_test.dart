import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_card.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/game_outcome_explorer.dart';
import 'package:quantlay/features/loading/loading_surface.dart';
import 'package:quantlay/layout/page_format.dart';
import 'package:quantlay/layout/spacing.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/chart_card.dart';
import 'package:quantlay/widgets/scroll_field.dart';

import 'support/explorer_fixture.dart';

void main() {
  setUpAll(() async {
    for (final f in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('Newsreader', 'assets/fonts/Newsreader.ttf'),
      ('QuantlayMono', 'assets/fonts/IBMPlexMono-Regular.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(f.$1)..addFont(rootBundle.load(f.$2))).load();
    }
  });
  for (final (size, scale) in [
    (const Size(1440, 900), 1.0),
    (const Size(1280, 720), 1.0),
    (const Size(390, 844), 1.0),
    (const Size(320, 740), 1.4),
  ]) {
    testWidgets('game skeleton matches the loaded fan at $size / $scale', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = ExplorerController(
        repository: testExplorerRepository(),
      );
      await controller.load(leadGameId);
      await controller.market.load();
      Widget page(bool loading) => MaterialApp(
        theme: QuantlayTheme.light,
        scrollBehavior: const QuantlayScrollBehavior(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: TextScaler.linear(scale),
          ),
          child: QuantlaySpacingScope(child: child!),
        ),
        home: Scaffold(
          body: QViewportBudget(
            height: size.height - 268,
            child: SingleChildScrollView(
              child: QPageFrame(
                child: loading
                    ? ExplorerLoadState(controller: controller)
                    : QChartCard(
                        joinsScene: true,
                        fitViewport: size.width >= 760,
                        footer: const SizedBox(height: 48),
                        child: GameOutcomeExplorer(
                          controller: controller,
                          onOpenPath: () {},
                        ),
                      ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(page(true));
      final card = tester.getRect(
        find.byKey(const ValueKey('game-chart-paper')),
      );
      final slot = tester.getRect(find.byType(LoadingSurface));
      final layout = tester
          .widget<LoadingSurface>(find.byType(LoadingSurface))
          .fanLayout!;
      final plot = layout.plot.shift(slot.topLeft);
      await tester.pumpWidget(page(false));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byKey(const ValueKey('game-chart-paper'))),
        card,
        reason: 'Data replaces the exact reserved card footprint.',
      );
      expect(
        tester.getRect(find.byKey(const ValueKey('game-outcome-plot'))),
        plot,
        reason: 'The fan begins and ends where its skeleton promised.',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    });
  }
}
