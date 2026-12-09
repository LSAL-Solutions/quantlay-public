import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/ask_composer_bar.dart';
import 'package:quantlay/widgets/glass_surface.dart';

/// The iOS app's Ask bar is Liquid Glass, tinted from the chat's sheet
/// ([QuantlayGlassTheme]); the web and Android keep the solid sheet, and so
/// does Increase Contrast.
void main() {
  Future<void> bar(
    WidgetTester tester, {
    required TargetPlatform platform,
    bool highContrast = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light.copyWith(platform: platform),
        home: MediaQuery(
          data: MediaQueryData(highContrast: highContrast),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 360,
                child: AskComposerBar(hint: AskComposerBar.defaultHint, onAsk: () {}),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Material surface(WidgetTester tester) =>
      tester.widget<Material>(find.byKey(const ValueKey('ask-composer-bar')));

  testWidgets('iOS: the bar is glass in the token, with no solid fill or edge', (tester) async {
    await bar(tester, platform: TargetPlatform.iOS);
    final glass = tester.widget<GlassContainer>(find.byType(GlassContainer));
    final token = QuantlayGlassTheme.of(tester.element(find.byType(AskComposerBar)));
    expect(glass.settings?.glassColor, token.tint);
    expect(glass.useOwnLayer, isTrue);
    expect(surface(tester).color, Colors.transparent);
    expect(surface(tester).elevation, 0);
    expect((surface(tester).shape! as StadiumBorder).side, BorderSide.none);
    expect(tester.takeException(), isNull);
  });

  testWidgets('elsewhere, and with more contrast asked for, the solid sheet stays', (tester) async {
    for (final (platform, contrast) in [
      (TargetPlatform.android, false),
      (TargetPlatform.iOS, true),
    ]) {
      await bar(tester, platform: platform, highContrast: contrast);
      final chat = QuantlayChatTheme.fromScheme(QuantlayTheme.light.colorScheme);
      expect(find.byType(GlassContainer), findsNothing);
      expect(surface(tester).color, chat.sheet);
      expect(surface(tester).elevation, 3);
    }
  });

  test('the glass is the sheet held thin, thinner in the light', () {
    for (final theme in [QuantlayTheme.light, QuantlayTheme.dark]) {
      final glass = theme.extension<QuantlayGlassTheme>()!;
      final sheet = QuantlayChatTheme.fromScheme(theme.colorScheme).sheet;
      expect(glass.tint.withValues(alpha: 1), sheet.withValues(alpha: 1));
      expect(glass.tint.a, lessThan(.5));
    }
    expect(
      QuantlayTheme.light.extension<QuantlayGlassTheme>()!.tint.a,
      lessThan(QuantlayTheme.dark.extension<QuantlayGlassTheme>()!.tint.a),
    );
  });

  testWidgets('a glass surface in the token wraps any child', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        home: const QGlassSurface(radius: 20, child: SizedBox(width: 100, height: 40)),
      ),
    );
    final glass = tester.widget<GlassContainer>(find.byType(GlassContainer));
    expect((glass.shape as LiquidRoundedSuperellipse).borderRadius, 20);
    expect(glass.settings?.glassColor, QuantlayTheme.dark.extension<QuantlayGlassTheme>()!.tint);
  });
}
