// The phone's theme control flips the app's own appearance, whatever theme the control itself sits in (owner
// 2026-10-22: "theme change light and dark mode does not work on the game page", whose nav rides a night sky in
// the dark appearance).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/theme/quantlay_theme_mode.dart';

void main() {
  Future<QuantlayAppearance> flip(
    WidgetTester tester, {
    required QuantlayAppearance chosen,
    required ThemeData sitsIn,
    Brightness system = Brightness.light,
  }) async {
    tester.platformDispatcher.platformBrightnessTestValue = system;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    late QuantlayAppearance next;
    await tester.pumpWidget(
      MaterialApp(
        home: QuantlayThemeMode(
          appearance: chosen,
          onChanged: (_) {},
          // The nav over a game's night sky: the dark theme, whatever the app's.
          child: Theme(
            data: sitsIn,
            child: Builder(
              builder: (context) {
                next = QuantlayThemeMode.maybeOf(context)!.flipped(context);
                return const SizedBox();
              },
            ),
          ),
        ),
      ),
    );
    return next;
  }

  testWidgets('light, over a night sky, goes dark', (tester) async {
    expect(await flip(tester, chosen: QuantlayAppearance.light, sitsIn: QuantlayTheme.dark), QuantlayAppearance.dark);
  });

  testWidgets('dark, over a day sky, goes light', (tester) async {
    expect(await flip(tester, chosen: QuantlayAppearance.dark, sitsIn: QuantlayTheme.light), QuantlayAppearance.light);
  });

  testWidgets('system follows the system, not the sky', (tester) async {
    expect(
      await flip(tester, chosen: QuantlayAppearance.system, sitsIn: QuantlayTheme.dark),
      QuantlayAppearance.dark,
      reason: 'a light system over a night sky',
    );
    expect(
      await flip(tester, chosen: QuantlayAppearance.system, sitsIn: QuantlayTheme.light, system: Brightness.dark),
      QuantlayAppearance.light,
      reason: 'a dark system over a day sky',
    );
  });
}
