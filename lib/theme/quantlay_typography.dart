import 'package:flutter/material.dart';

import 'quantlay_type_tokens.dart';

abstract final class QuantlayTypography {
  static const family = QuantlayFontFamilies.interface;

  /// Scene contrast treatment is shared by every sky and card, with the
  /// carrier supplying its ink. It never changes the scene palette.
  static TextStyle onScene(TextStyle base, Color ink) {
    return base.copyWith(color: ink);
  }

  /// Size belongs to the map symbol, while family and color follow the theme.
  /// Reserved for orientation headlines, not ordinary product text.
  static TextStyle editorial(TextStyle role) => role.copyWith(
    fontFamily: QuantlayFontFamilies.editorial,
    fontFamilyFallback: const ['Georgia', 'serif'],
    letterSpacing: 0,
    fontVariations: [
      FontVariation(
        'wght',
        (role.fontWeight ?? FontWeight.w600).value.toDouble(),
      ),
      FontVariation('opsz', (role.fontSize ?? 32).clamp(6, 72)),
    ],
  );

  /// Counts keep the inherited size and their tabular figures. Emphasis
  /// never changes a count's width; population weighting belongs to
  /// labelled controls.
  static TextStyle editorialNumber(TextStyle role, double emphasis) =>
      number(role);

  static TextTheme textTheme(ColorScheme scheme) =>
      QuantlayTypeTokens.fromScheme(scheme).material;

  static TextStyle wordmark(ThemeData theme, double width, {double scale = 1}) {
    final size =
        scale *
        (width < 600
            ? 60.0
            : width < 840
            ? 84.0
            : width < 1200
            ? 104.0
            : 118.0);
    return theme.textTheme.displayLarge!.copyWith(
      color: theme.colorScheme.onSurface,
      fontSize: size,
      height: 1,
      letterSpacing: -size * .045,
      fontVariations: [
        const FontVariation('wght', 540),
        FontVariation('opsz', size.clamp(6, 72)),
      ],
    );
  }

  static TextStyle openWordmark(TextStyle base) => base.copyWith(
    fontVariations: [
      const FontVariation('wght', 540),
      FontVariation('opsz', base.fontSize!.clamp(6, 72)),
    ],
  );
  static TextStyle classifier(
    ThemeData theme,
    double width, {
    double scale = 1,
  }) => theme.textTheme.labelSmall!.copyWith(
    fontSize: scale * (width < 600 ? 8 : 11),
    letterSpacing: 1.4,
    color: theme.colorScheme.onSurfaceVariant,
  );

  /// The descriptor under the logo group: regular weight, sentence case.
  static TextStyle subtitle(ThemeData theme) => theme.textTheme.bodyMedium!;

  /// One muted context line: season, week, and date.
  static TextStyle context(ThemeData theme) => theme.textTheme.bodySmall!
      .copyWith(color: theme.colorScheme.onSurfaceVariant);
  static TextStyle code(ThemeData theme) => number(theme.textTheme.bodySmall!);

  /// A one-time code as it is typed: the code face at title size, spaced so
  /// the digits read as a group without splitting the field into cells.
  static TextStyle codeEntry(ThemeData theme) =>
      number(theme.textTheme.titleLarge!).copyWith(letterSpacing: 4);
  /// A count in the interface face, its figures tabular and lining: it
  /// keeps its width whatever its digits, with no fixed-width face.
  static TextStyle number(TextStyle role) => role.copyWith(
    fontFamily: family,
    fontFamilyFallback: const ['Helvetica Neue', 'Arial', 'sans-serif'],
    letterSpacing: 0,
    fontVariations: [
      FontVariation(
        'wght',
        (role.fontWeight ?? FontWeight.w400).value.toDouble(),
      ),
    ],
    fontFeatures: const [
      FontFeature.tabularFigures(),
      FontFeature.liningFigures(),
    ],
  );
}

/// Compatibility names for support panels, all resolved through the same
/// Material role map. There is no second support-panel scale.
class QuantlaySupportType {
  const QuantlaySupportType(this.text);
  final TextTheme text;
  TextStyle get panelTitle => text.headlineSmall!;
  TextStyle get panelSubtitle => text.titleMedium!;
  TextStyle get storyHeadline => text.titleMedium!;
  TextStyle get body => text.bodyLarge!;
  TextStyle get action => text.labelLarge!;
  TextStyle get secondary => text.bodyMedium!;
  TextStyle get secondaryAction => text.labelLarge!;
  TextStyle get meta => text.bodySmall!;
  TextStyle get eyebrow => text.labelSmall!;
}
