import 'package:flutter/material.dart';

import 'quantlay_register_theme.dart';

/// Navigation colours as theme roles, so the tray can be rethemed without
/// touching its structure.
///
/// The destinations and brand share the register's clay accent, with warm
/// neutral ink for supporting labels. Carbon uses the lighter peach counterpart.
/// These roles also carry hover and keyboard focus across desktop and mobile.
@immutable
class QuantlayNavigationColors
    extends ThemeExtension<QuantlayNavigationColors> {
  const QuantlayNavigationColors({
    required this.inactive,
    required this.selectedFill,
    required this.selectedLabel,
    required this.hover,
    required this.focus,
  });

  /// Inactive silhouette outline and inactive label.
  final Color inactive;

  /// Fill of the current destination's silhouette.
  final Color selectedFill;

  /// Current destination's label and its selection line.
  final Color selectedLabel;

  /// Hover surface behind one destination.
  final Color hover;

  /// Keyboard focus outline.
  final Color focus;

  factory QuantlayNavigationColors.fromScheme(ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    final accent = QuantlayRegisterTheme.fromScheme(scheme).accent;
    return QuantlayNavigationColors(
      inactive: dark ? const Color(0xffb8b1a9) : const Color(0xff615850),
      selectedFill: accent,
      selectedLabel: accent,
      hover: Color.alphaBlend(accent.withValues(alpha: .06), scheme.surface),
      focus: accent,
    );
  }

  @override
  QuantlayNavigationColors copyWith({
    Color? inactive,
    Color? selectedFill,
    Color? selectedLabel,
    Color? hover,
    Color? focus,
  }) => QuantlayNavigationColors(
    inactive: inactive ?? this.inactive,
    selectedFill: selectedFill ?? this.selectedFill,
    selectedLabel: selectedLabel ?? this.selectedLabel,
    hover: hover ?? this.hover,
    focus: focus ?? this.focus,
  );

  @override
  QuantlayNavigationColors lerp(
    covariant QuantlayNavigationColors? other,
    double t,
  ) => other == null
      ? this
      : QuantlayNavigationColors(
          inactive: Color.lerp(inactive, other.inactive, t)!,
          selectedFill: Color.lerp(selectedFill, other.selectedFill, t)!,
          selectedLabel: Color.lerp(selectedLabel, other.selectedLabel, t)!,
          hover: Color.lerp(hover, other.hover, t)!,
          focus: Color.lerp(focus, other.focus, t)!,
        );
}
