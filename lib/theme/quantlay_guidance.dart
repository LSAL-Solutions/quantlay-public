import 'package:flutter/material.dart';

import 'quantlay_component_themes.dart';
import 'quantlay_type_tokens.dart';

/// Guide attention may emphasize its control labels; prose and headers keep
/// their fixed roles. Population controls resolve their factual axes afterward.
enum GuidanceWeight { context, neighbor, target, card }

abstract final class QuantlayGuidance {
  static const dim = .46;
  static const fade = Duration(milliseconds: 160);
  static const travel = Duration(milliseconds: 220);
  static const cardDelay = 60 / 220;

  static ThemeData theme(ThemeData base, GuidanceWeight role) {
    final type = base.extension<QuantlayTypeTokens>()!;
    final (weight, width) = switch (role) {
      GuidanceWeight.context => (380.0, 96.0),
      GuidanceWeight.neighbor => (400.0, 100.0),
      GuidanceWeight.target => (700.0, 108.0),
      GuidanceWeight.card => (620.0, 104.0),
    };
    final emphasized = type.copyWith(
      styles: {
        for (final entry in type.styles.entries)
          entry.key: entry.key != QTypeRole.label
              ? entry.value
              : entry.value.copyWith(
                  fontWeight: weight >= 600 ? FontWeight.w600 : FontWeight.w400,
                  fontVariations: [
                    ...?entry.value.fontVariations?.where(
                      (axis) => axis.axis != 'wght' && axis.axis != 'wdth',
                    ),
                    FontVariation('wght', weight),
                    if (entry.value.fontFamily ==
                        QuantlayFontFamilies.interface)
                      FontVariation('wdth', width),
                  ],
                ),
      },
    );
    return QuantlayComponentThemes.apply(
      base.copyWith(
        textTheme: emphasized.material,
        extensions: [
          for (final extension in base.extensions.values)
            if (extension is! QuantlayTypeTokens) extension,
          emphasized,
        ],
      ),
    );
  }
}
