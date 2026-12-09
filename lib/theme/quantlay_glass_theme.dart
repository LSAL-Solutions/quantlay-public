import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import 'quantlay_chat_theme.dart';

/// Liquid Glass for the phone app's floating chrome (owner 2026-10-16, the iOS
/// features: "liquid_glass_widgets"): the one material every glass surface
/// reads. Its tint is the chat's own sheet, held thin, so the glass carries the
/// site's palette rather than the package's clear default; what lies beneath
/// shows through it, bent at the edges.
@immutable
class QuantlayGlassTheme extends ThemeExtension<QuantlayGlassTheme> {
  const QuantlayGlassTheme({
    required this.tint,
    this.thickness = 24,
    this.blur = 6,
    this.lightIntensity = .6,
    this.saturation = 1.4,
  });

  /// The sheet's colour at a third, a little more in the dark, where the page
  /// beneath is darker and the glass must still read as a surface.
  factory QuantlayGlassTheme.fromScheme(ColorScheme s) => QuantlayGlassTheme(
    tint: QuantlayChatTheme.fromScheme(s).sheet.withValues(
      alpha: s.brightness == Brightness.light ? .34 : .42,
    ),
  );

  final Color tint;

  /// How deep the glass reads at its edges, how much it softens what lies
  /// beneath, how bright its rim catches the light, and how much colour it
  /// draws out of what it covers.
  final double thickness, blur, lightIntensity, saturation;

  LiquidGlassSettings get settings => LiquidGlassSettings(
    glassColor: tint,
    thickness: thickness,
    blur: blur,
    lightIntensity: lightIntensity,
    saturation: saturation,
  );

  static QuantlayGlassTheme of(BuildContext context) =>
      Theme.of(context).extension<QuantlayGlassTheme>() ??
      QuantlayGlassTheme.fromScheme(Theme.of(context).colorScheme);

  @override
  QuantlayGlassTheme copyWith({
    Color? tint,
    double? thickness,
    double? blur,
    double? lightIntensity,
    double? saturation,
  }) => QuantlayGlassTheme(
    tint: tint ?? this.tint,
    thickness: thickness ?? this.thickness,
    blur: blur ?? this.blur,
    lightIntensity: lightIntensity ?? this.lightIntensity,
    saturation: saturation ?? this.saturation,
  );

  @override
  QuantlayGlassTheme lerp(covariant QuantlayGlassTheme? other, double t) {
    if (other == null) return this;
    double mix(double a, double b) => a + (b - a) * t;
    return QuantlayGlassTheme(
      tint: Color.lerp(tint, other.tint, t)!,
      thickness: mix(thickness, other.thickness),
      blur: mix(blur, other.blur),
      lightIntensity: mix(lightIntensity, other.lightIntensity),
      saturation: mix(saturation, other.saturation),
    );
  }
}
