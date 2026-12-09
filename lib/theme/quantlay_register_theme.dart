import 'package:flutter/material.dart';

import 'quantlay_surfaces.dart';
import 'quantlay_colors.dart';

/// Public registers use the site's paper pigments with a clear nested value
/// hierarchy. Status accents have the same meaning in either appearance.
@immutable
class QuantlayRegisterTheme extends ThemeExtension<QuantlayRegisterTheme> {
  const QuantlayRegisterTheme({
    required this.frame,
    required this.paper,
    required this.tile,
    required this.tileStrong,
    required this.lead,
    required this.onLead,
    required this.rule,
    required this.accent,
    required this.accentWash,
    required this.available,
    required this.onAvailable,
  });
  final Color frame, paper, tile, tileStrong, lead, onLead, rule;
  final Color accent, accentWash, available, onAvailable;

  factory QuantlayRegisterTheme.fromScheme(ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    final surfaces = QuantlaySurfaces.fromScheme(scheme);
    final frame = surfaces.band;
    final paper = surfaces.sheet;
    final accent = dark
        ? QuantlayColors.scenarioAccent
        : Color.lerp(QuantlayColors.clay, scheme.onSurface, .22)!;
    return QuantlayRegisterTheme(
      frame: frame,
      paper: paper,
      tile: dark
          ? QuantlayColors.paperOf(scheme)
          : QuantlayColors.quietOf(scheme),
      tileStrong: Color.lerp(
        dark ? paper : frame,
        scheme.outlineVariant,
        dark ? .35 : .22,
      )!,
      lead: QuantlayColors.carbon,
      onLead: QuantlayColors.bone,
      rule: surfaces.rule,
      accent: accent,
      accentWash: Color.alphaBlend(accent.withValues(alpha: .12), paper),
      available: dark
          ? Color.alphaBlend(scheme.primary.withValues(alpha: .16), paper)
          : scheme.primaryContainer,
      onAvailable: dark
          ? Color.lerp(scheme.primary, scheme.onSurface, .34)!
          : scheme.onPrimaryContainer,
    );
  }

  static QuantlayRegisterTheme of(BuildContext context) =>
      Theme.of(context).extension<QuantlayRegisterTheme>() ??
      QuantlayRegisterTheme.fromScheme(Theme.of(context).colorScheme);

  @override
  QuantlayRegisterTheme copyWith({
    Color? frame,
    Color? paper,
    Color? tile,
    Color? tileStrong,
    Color? lead,
    Color? onLead,
    Color? rule,
    Color? accent,
    Color? accentWash,
    Color? available,
    Color? onAvailable,
  }) => QuantlayRegisterTheme(
    frame: frame ?? this.frame,
    paper: paper ?? this.paper,
    tile: tile ?? this.tile,
    tileStrong: tileStrong ?? this.tileStrong,
    lead: lead ?? this.lead,
    onLead: onLead ?? this.onLead,
    rule: rule ?? this.rule,
    accent: accent ?? this.accent,
    accentWash: accentWash ?? this.accentWash,
    available: available ?? this.available,
    onAvailable: onAvailable ?? this.onAvailable,
  );

  @override
  QuantlayRegisterTheme lerp(
    covariant QuantlayRegisterTheme? other,
    double t,
  ) => other == null
      ? this
      : QuantlayRegisterTheme(
          frame: Color.lerp(frame, other.frame, t)!,
          paper: Color.lerp(paper, other.paper, t)!,
          tile: Color.lerp(tile, other.tile, t)!,
          tileStrong: Color.lerp(tileStrong, other.tileStrong, t)!,
          lead: Color.lerp(lead, other.lead, t)!,
          onLead: Color.lerp(onLead, other.onLead, t)!,
          rule: Color.lerp(rule, other.rule, t)!,
          accent: Color.lerp(accent, other.accent, t)!,
          accentWash: Color.lerp(accentWash, other.accentWash, t)!,
          available: Color.lerp(available, other.available, t)!,
          onAvailable: Color.lerp(onAvailable, other.onAvailable, t)!,
        );
}
