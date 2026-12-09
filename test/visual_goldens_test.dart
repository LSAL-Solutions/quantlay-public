import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/page.dart';
import 'package:quantlay/model/masthead_motion.dart';
import 'package:quantlay/features/game/game_reference.dart';
import 'package:quantlay/features/game/game_fixture.dart';
import 'package:quantlay/dev/visual_system.dart';
import 'package:quantlay/widgets/wordmark.dart';
import 'package:quantlay/widgets/brand_mark.dart';
import 'package:quantlay/widgets/masthead.dart';

import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final font in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('Newsreader', 'assets/fonts/Newsreader.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(font.$1)..addFont(rootBundle.load(font.$2))).load();
    }
    await MastheadScene.load();
  });
  for (final theme in [
    ('dark', QuantlayTheme.dark),
    ('light', QuantlayTheme.light),
  ]) {
    final cases = <String, Widget>{
      'week': QuantlayPage(
        showDev: false,
        explorerRepository: testExplorerRepository(),
      ),
      'game_default': const GameReferencePage(),
      'game_selected_read': const GameReferencePage(initialRead: GameRead.away),
      'game_joint_read': const GameReferencePage(initialRead: GameRead.joint),
      'game_pinned_path': const GameReferencePage(
        initialRead: GameRead.away,
        initialPinned: true,
      ),
      for (final kind in [
        QuantlayContext.player,
        QuantlayContext.scenario,
        QuantlayContext.market,
        QuantlayContext.universe,
      ])
        kind.name: Scaffold(
          body: Center(
            child: SizedBox(width: 720, child: ContextSpecimen(kind: kind)),
          ),
        ),
      'wordmarks': Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 28,
            children: [
              for (final variant in WordmarkTreatment.values)
                QuantlayWordmark(width: 900, treatment: variant),
              const Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                spacing: 32,
                children: [
                  QuantlayApertureMark(extent: 96),
                  QuantlayApertureMark(extent: 32),
                  QuantlayApertureMark(extent: 24),
                  QuantlayApertureMark(extent: 16),
                ],
              ),
            ],
          ),
        ),
      ),
    };
    for (final entry in cases.entries) {
      testWidgets('${entry.key} ${theme.$1}', (tester) async {
        tester.view.physicalSize = const Size(1440, 1100);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        const key = ValueKey('golden');
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: theme.$2,
              home: entry.value,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (entry.key == 'week') {
          expect(find.byType(QuantlayWordmark), findsOneWidget);
          expect(find.byType(TensorIdentityMark), findsNothing);
        }
        if (entry.key == 'universe') {
          final paint = find.descendant(
            of: find.byType(TensorIdentityMark),
            matching: find.byType(CustomPaint),
          );
          expect(paint, findsOneWidget);
          expect(tester.getSize(paint).shortestSide, greaterThan(50));
        }
        await expectLater(
          find.byKey(key),
          matchesGoldenFile('goldens/${entry.key}_${theme.$1}.png'),
        );
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
  for (final entry in <String, Widget>{
    'week_mobile': QuantlayPage(
      showDev: false,
      explorerRepository: testExplorerRepository(),
    ),
    'game_mobile': const GameReferencePage(
      initialRead: GameRead.joint,
      initialPinned: true,
    ),
  }.entries) {
    testWidgets(entry.key, (tester) async {
      tester.view.physicalSize = const Size(390, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const key = ValueKey('golden');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: QuantlayTheme.dark,
            home: entry.value,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/${entry.key}.png'),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
