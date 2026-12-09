import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/main.dart';
import 'package:quantlay/features/game/game_reference.dart';
import 'package:quantlay/features/game/game_fixture.dart';
import 'package:quantlay/features/game/game_world.dart';

void main() {
  testWidgets(
    'reads compose and a pin survives filtering',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(theme: QuantlayTheme.dark, home: const GameReferencePage()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Denver wins').first);
      await tester.pumpAndSettle();
      expect(
        tester.widget<GameWorld>(find.byType(GameWorld)).read,
        GameRead.away,
      );
      await tester.tap(find.text('Pin path'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Both conditions').first);
      await tester.pumpAndSettle();
      final world = tester.widget<GameWorld>(find.byType(GameWorld));
      expect(world.read, GameRead.joint);
      expect(world.pinned, 0);
      expect(find.text('Pinned · path 0142'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'appearance supports light, dark, and system without losing the page',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const QuantlayApp());
      await tester.pumpAndSettle();
      Future<void> choose(String label) async {
        final appearance = find.byTooltip('Appearance').first;
        await tester.ensureVisible(appearance);
        await tester.pumpAndSettle();
        await tester.tap(appearance);
        await tester.pumpAndSettle();
        await tester.tap(
          find
              .ancestor(
                of: find.text('$label theme'),
                matching: find.byType(CheckedPopupMenuItem<QuantlayAppearance>),
              )
              .first,
        );
        await tester.pumpAndSettle();
      }

      await choose('Light');
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.light,
      );
      await choose('System');
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.system,
      );
      await choose('Dark');
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
