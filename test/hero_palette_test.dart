import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/homepage/featured_game_header.dart';
import 'package:quantlay/features/venue/game_horizon.dart';
import 'package:quantlay/features/venue/kickoff_weather.dart';
import 'package:quantlay/features/venue/scene_ramp.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/scene_text.dart';

import 'support/explorer_fixture.dart';
import 'game_horizon_test.dart' show weatherJson;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final dark in [false, true]) {
    testWidgets(
      'scene stays readable without changing the page palette on ${dark ? 'dark' : 'light'} ground',
      (tester) async {
        final bundle = await leadBundle();
        final indoor = await testExplorerRepository().load('2026_01_ARI_LAC');
        final page = dark
            ? QuantlayColors.dark.surface
            : QuantlayColors.light.surface;
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? QuantlayTheme.dark : QuantlayTheme.light,
            home: Builder(
              builder: (context) {
                for (final (code, day) in [
                  ('clear', true),
                  ('overcast', true),
                  ('rain', true),
                  ('snow', true),
                  ('windy', true),
                  ('fog', true),
                  ('clear', false),
                  ('rain', false),
                  ('dome', true),
                ]) {
                  final weather = code == 'dome'
                      ? GameHorizon.forGame(indoor)
                      : GameHorizon.forGame(
                          bundle,
                          reading: KickoffWeather(
                            weatherJson(bundle, code, isDay: day),
                          ),
                        );
                  final palette = HorizonPalette.of(context, weather);
                  final card = palette.cardTheme(context);
                  expect(card.colorScheme.surfaceContainerLow, palette.ground);
                  expect(
                    card.extension<QuantlayChartTheme>()!.paper,
                    palette.ground,
                  );
                  for (final ink in [
                    card.colorScheme.onSurface,
                    card.colorScheme.onSurfaceVariant,
                  ]) {
                    final a = ink.computeLuminance(),
                        b = palette.ground.computeLuminance();
                    expect(
                      (math.max(a, b) + .05) / (math.min(a, b) + .05),
                      greaterThanOrEqualTo(4.5),
                    );
                  }
                  expect(
                    card.extension<QuantlayTypeTokens>()!.dataLarge.fontSize,
                    context.qlType.dataLarge.fontSize,
                  );
                  if (dark && day && code != 'dome') {
                    expect(palette.dim, isTrue);
                    expect(
                      HSLColor.fromColor(palette.sky).lightness,
                      lessThanOrEqualTo(.461),
                    );
                    expect(
                      palette.marks!.computeLuminance(),
                      lessThan(context.qlScheme.onSurface.computeLuminance()),
                    );
                  }
                  expect(
                    context.qlScheme.surface,
                    page,
                    reason: 'Hero must not retheme the page',
                  );
                  for (final (ground, ink) in [
                    (palette.sky, palette.ink),
                    (palette.ground, SceneText.carrierInk(palette.ground)),
                  ]) {
                    final a = ink.computeLuminance(),
                        b = ground.computeLuminance();
                    expect(
                      (math.max(a, b) + .05) / (math.min(a, b) + .05),
                      greaterThanOrEqualTo(4.5),
                      reason: '$code scene copy on $ground',
                    );
                  }
                  // The board's six skies, drawn as they are in each theme
                  // ("Weather scenes: dark mode + every condition"); wind
                  // and fog borrow the clear and overcast skies.
                  final ramp = SceneRamp.of(weather.scene, dark: dark)!;
                  if (weather.scene == HorizonScene.rain && weather.night) {
                    expect(
                      HSLColor.fromColor(palette.sky).lightness,
                      lessThanOrEqualTo(
                        HSLColor.fromColor(ramp.top).lightness,
                      ),
                      reason: 'Rain after dark sits under the night sky',
                    );
                  } else {
                    expect(palette.sky, ramp.top, reason: code);
                    expect(palette.bandEnd, ramp.bottom, reason: code);
                    expect(palette.middleColor, ramp.middleColor);
                  }
                  final pageLightness = HSLColor.fromColor(page).lightness;
                  expect(
                    HSLColor.fromColor(palette.ground).lightness -
                        pageLightness,
                    closeTo(dark ? .04 : .025, .004),
                    reason:
                        'The card follows the page, not a fixed surface token',
                  );
                  // Even the darkest stage may not collapse into its page.
                  for (final drift in [-1.0, 0.0, 1.0]) {
                    final ground = HorizonPalette.cardGround(
                      page: page,
                      sky: palette.sky,
                      dark: dark,
                      drift: drift,
                    );
                    expect(
                      HSLColor.fromColor(ground).lightness - pageLightness,
                      inInclusiveRange(.018, dark ? .067 : .042),
                    );
                  }
                  final otherPage = HSLColor.fromColor(page)
                      .withLightness(pageLightness - .04)
                      .toColor();
                  final otherPalette = HorizonPalette.of(
                    context,
                    weather,
                    pageGround: otherPage,
                  );
                  expect(
                    HSLColor.fromColor(palette.ground).lightness -
                        HSLColor.fromColor(otherPalette.ground).lightness,
                    closeTo(.04, .004),
                    reason: 'A different page ground carries its card with it',
                  );
                  expect(
                    (HSLColor.fromColor(palette.ground).lightness > .5),
                    !dark,
                  );
                }
                return const SizedBox();
              },
            ),
          ),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
