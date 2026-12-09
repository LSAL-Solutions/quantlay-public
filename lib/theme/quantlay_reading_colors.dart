import 'package:flutter/material.dart';

import 'quantlay_extensions.dart';
import 'quantlay_register_theme.dart';

/// The reading's one colour language (the translation layer's rule): the
/// over or better side, the under or worse side, a close call, and the
/// book's line. Every role is an existing site token in a named use, never
/// a new pigment: over is the simulation role (the scheme's primary teal),
/// under is the register's clay accent (the state you are in), a close call
/// is the variant ink, and the line is the answer ink the threshold curve
/// already draws the line in. Shape and word always travel with the colour.
@immutable
class QuantlayReadingColors extends ThemeExtension<QuantlayReadingColors> {
  const QuantlayReadingColors({
    required this.over,
    required this.overWash,
    required this.under,
    required this.underWash,
    required this.close,
    required this.line,
    required this.dotRest,
  });

  /// The over, or the side that is better for the reader's team.
  final Color over;

  /// The over's quiet fill (bars and meter tracks), never text.
  final Color overWash;

  /// The under, or the worse side.
  final Color under;
  final Color underWash;

  /// A close call (45–54 in 100) and reasons that point neither way.
  final Color close;

  /// The book's line: the question the sims answer.
  final Color line;

  /// A dot, bar or tick that belongs to neither side (history bars under
  /// the line, the league's tick).
  final Color dotRest;

  factory QuantlayReadingColors.fromScheme(ColorScheme scheme) {
    final semantic = QuantlaySemanticColors.fromScheme(scheme);
    final clay = QuantlayRegisterTheme.fromScheme(scheme).accent;
    return QuantlayReadingColors(
      over: semantic.simulation,
      overWash: Color.alphaBlend(
        semantic.simulation.withValues(alpha: .16),
        scheme.surface,
      ),
      under: clay,
      underWash: Color.alphaBlend(clay.withValues(alpha: .16), scheme.surface),
      close: scheme.onSurfaceVariant,
      line: scheme.onSurface,
      dotRest: semantic.neutralGeometry,
    );
  }

  static QuantlayReadingColors of(BuildContext context) =>
      Theme.of(context).extension<QuantlayReadingColors>() ??
      QuantlayReadingColors.fromScheme(Theme.of(context).colorScheme);

  @override
  QuantlayReadingColors copyWith({
    Color? over,
    Color? overWash,
    Color? under,
    Color? underWash,
    Color? close,
    Color? line,
    Color? dotRest,
  }) => QuantlayReadingColors(
    over: over ?? this.over,
    overWash: overWash ?? this.overWash,
    under: under ?? this.under,
    underWash: underWash ?? this.underWash,
    close: close ?? this.close,
    line: line ?? this.line,
    dotRest: dotRest ?? this.dotRest,
  );

  @override
  QuantlayReadingColors lerp(covariant QuantlayReadingColors? other, double t) {
    if (other == null) return this;
    return QuantlayReadingColors(
      over: Color.lerp(over, other.over, t)!,
      overWash: Color.lerp(overWash, other.overWash, t)!,
      under: Color.lerp(under, other.under, t)!,
      underWash: Color.lerp(underWash, other.underWash, t)!,
      close: Color.lerp(close, other.close, t)!,
      line: Color.lerp(line, other.line, t)!,
      dotRest: Color.lerp(dotRest, other.dotRest, t)!,
    );
  }
}
