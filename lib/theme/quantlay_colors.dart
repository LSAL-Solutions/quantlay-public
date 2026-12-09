import 'package:flutter/material.dart';

/// Source pigments. Product code consumes ColorScheme and semantic roles.
abstract final class QuantlayColors {
  static const carbon = Color(0xff242524);
  static const deepMineral = Color(0xff303233);
  static const bone = Color(0xffeee8de);
  static const mutedBone = Color(0xffc2b9ad);
  static const taupe = Color(0xffa89b8c);
  static const clay = Color(0xffa8644c);
  static const mineral = Color(0xff7696a2);
  static const paleMineral = Color(0xff9bd4cf);
  static const forecastReference = Color(0xffb4b793);
  static const chartContext = Color(0xff7d817a);
  static const scenarioAccent = Color(0xfff5b59f);
  static const forest = Color(0xff68715a);
  static const olive = Color(0xff8a8967);
  static const sunset = Color(0xffd59662);

  // Dark surface roles. The page canvas keeps the original carbon below.
  static const darkGround = carbon;
  static const darkCard = Color(0xff2d2b26);
  static const darkWell = Color(0xff393630);
  static const darkAnswer = Color(0xfff2eee8);
  static const darkBody = Color(0xffc8c5d0);
  static const darkContext = Color(0xff7d8a8f);
  static const darkLit = Color(0xff6fb3ad);
  static const darkLive = Color(0xffc0503a);

  /// The product's card paper on M3's ladder: the lowest step in light,
  /// the card step (low) in dark. What the product's own surfaces meant by
  /// "the paper" before the ladder was ordered.
  static Color paperOf(ColorScheme s) => s.brightness == Brightness.light
      ? s.surfaceContainerLowest
      : s.surfaceContainerLow;

  /// The product's quiet fill, one step off the ground: the control step
  /// (low) in light, the well (container) in dark.
  static Color quietOf(ColorScheme s) => s.brightness == Brightness.light
      ? s.surfaceContainerLow
      : s.surfaceContainer;

  // Material 3's roles (the owner follows M3's guide) in the product's own
  // pigments. The surface ladder rises in tone, as M3's does, through the
  // product's steps (ground, card, well), so every surface keeps its colour
  // while M3's components read distinct steps; the accent containers are
  // tone-30 tints of the product's teal, clay, olive and live red, each
  // above 6.5:1 with the answer ink.
  static const dark = ColorScheme(
    brightness: Brightness.dark,
    primary: darkLit,
    onPrimary: darkGround,
    primaryContainer: Color(0xff345863),
    onPrimaryContainer: darkAnswer,
    secondary: darkBody,
    onSecondary: darkGround,
    secondaryContainer: Color(0xff5a3a2e),
    onSecondaryContainer: darkAnswer,
    tertiary: darkBody,
    onTertiary: darkGround,
    tertiaryContainer: Color(0xff4a4a33),
    onTertiaryContainer: darkAnswer,
    surface: carbon,
    onSurface: darkAnswer,
    onSurfaceVariant: darkBody,
    surfaceContainerLowest: Color(0xff1d1e1d),
    surfaceContainerLow: darkCard,
    surfaceContainer: darkWell,
    surfaceContainerHigh: Color(0xff423e37),
    surfaceContainerHighest: Color(0xff4b463f),
    outline: darkContext,
    outlineVariant: Color(0xff59544a),
    error: Color(0xffe5a08f),
    onError: darkGround,
    errorContainer: Color(0xff5c2a20),
    onErrorContainer: darkAnswer,
    inverseSurface: darkAnswer,
    onInverseSurface: darkGround,
    inversePrimary: Color(0xff345863),
    surfaceTint: Colors.transparent,
  );

  static const light = ColorScheme(
    brightness: Brightness.light,
    primary: Color(0xff2f6f7a),
    onPrimary: bone,
    primaryContainer: Color(0xffd2e0dc),
    onPrimaryContainer: Color(0xff25434a),
    secondary: Color(0xff80504d),
    onSecondary: bone,
    secondaryContainer: Color(0xffecd4cd),
    onSecondaryContainer: Color(0xff603e3a),
    tertiary: Color(0xff885033),
    onTertiary: bone,
    tertiaryContainer: Color(0xffefd8be),
    onTertiaryContainer: Color(0xff633c28),
    // The light ladder falls in tone, as M3's does: the card paper (lowest),
    // the ground, the control fill, the band, the well, and one step below.
    surface: Color(0xfff0ebe3),
    onSurface: carbon,
    onSurfaceVariant: Color(0xff574f45),
    surfaceContainerLowest: Color(0xfff6f2ec),
    surfaceContainerLow: Color(0xffefe9e1),
    surfaceContainer: Color(0xffe7e0d6),
    surfaceContainerHigh: Color(0xffddd5ca),
    surfaceContainerHighest: Color(0xffd4cbbe),
    outline: Color(0xff827567),
    outlineVariant: Color(0xffb9ad9e),
    error: Color(0xff993f30),
    onError: Color(0xfffff2e9),
    errorContainer: Color(0xffefcfc4),
    onErrorContainer: Color(0xff702d21),
    inverseSurface: deepMineral,
    onInverseSurface: bone,
    inversePrimary: paleMineral,
    surfaceTint: Colors.transparent,
  );
}
