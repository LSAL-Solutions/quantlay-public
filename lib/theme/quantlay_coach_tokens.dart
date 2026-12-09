import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import 'quantlay_bar_tokens.dart' show clearOn;
import 'quantlay_colors.dart';

/// The guided demo's spotlight (owner 2026-10-06: "no tooltips … a nice
/// treatment of text in the dim area of the screen … that matches the
/// site's theme tokens, on top of a dim background"): the dim over the
/// page, the cut-out around what a step points at, its ring, and the words
/// set on the dim. The dim is the brand's carbon in both themes, so the
/// words are always light; every ink is stepped until it clears its
/// contrast on the dim as it lands over the page.
@immutable
class QuantlayCoachTokens extends ThemeExtension<QuantlayCoachTokens> {
  const QuantlayCoachTokens({
    required this.scrim,
    required this.shade,
    required this.ink,
    required this.quiet,
    required this.accent,
    required this.ring,
    required this.action,
    required this.onAction,
    this.inset = 10,
    this.radius = 20,
    this.ringWidth = 2,
    this.measure = 460,
  });

  /// The dim over the page.
  final Color scrim;

  /// The deeper dim under the words, so the page beneath never shows
  /// through what is being read: an edgeless shadow, never a card.
  final Color shade;

  /// The words on it: the title and the reading, then the quieter lines
  /// (the count, the try), and the accent (the chapter, the step marks).
  final Color ink, quiet, accent;

  /// The line around the cut-out.
  final Color ring;

  /// The step's one action on the dim (Next), and its ink.
  final Color action, onAction;

  /// The room the cut-out keeps around what it shows, its corners, its
  /// ring, and the widest line of the words.
  final double inset, radius, ringWidth, measure;

  factory QuantlayCoachTokens.fromScheme(ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    final scrim = dark
        ? Colors.black.withValues(alpha: .74)
        : QuantlayColors.carbon.withValues(alpha: .82);
    // The dim as it lands over the page: what the words must read on.
    final ground = Color.alphaBlend(scrim, scheme.surface);
    const bone = QuantlayColors.bone;
    return QuantlayCoachTokens(
      scrim: scrim,
      shade: dark
          ? Colors.black.withValues(alpha: .7)
          : QuantlayColors.carbon.withValues(alpha: .78),
      ink: clearOn(bone, ground, ratio: 7),
      quiet: clearOn(bone.withValues(alpha: .78), ground, ratio: 4.5),
      accent: clearOn(QuantlayColors.sunset, ground, ratio: 4.5),
      ring: bone.withValues(alpha: .9),
      action: bone,
      onAction: QuantlayColors.carbon,
    );
  }

  static QuantlayCoachTokens of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<QuantlayCoachTokens>() ??
        QuantlayCoachTokens.fromScheme(theme.colorScheme);
  }

  @override
  QuantlayCoachTokens copyWith({
    Color? scrim,
    Color? shade,
    Color? ink,
    Color? quiet,
    Color? accent,
    Color? ring,
    Color? action,
    Color? onAction,
    double? inset,
    double? radius,
    double? ringWidth,
    double? measure,
  }) => QuantlayCoachTokens(
    scrim: scrim ?? this.scrim,
    shade: shade ?? this.shade,
    ink: ink ?? this.ink,
    quiet: quiet ?? this.quiet,
    accent: accent ?? this.accent,
    ring: ring ?? this.ring,
    action: action ?? this.action,
    onAction: onAction ?? this.onAction,
    inset: inset ?? this.inset,
    radius: radius ?? this.radius,
    ringWidth: ringWidth ?? this.ringWidth,
    measure: measure ?? this.measure,
  );

  @override
  QuantlayCoachTokens lerp(QuantlayCoachTokens? other, double t) {
    if (other == null) return this;
    return QuantlayCoachTokens(
      scrim: Color.lerp(scrim, other.scrim, t)!,
      shade: Color.lerp(shade, other.shade, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      quiet: Color.lerp(quiet, other.quiet, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      ring: Color.lerp(ring, other.ring, t)!,
      action: Color.lerp(action, other.action, t)!,
      onAction: Color.lerp(onAction, other.onAction, t)!,
      inset: lerpDouble(inset, other.inset, t)!,
      radius: lerpDouble(radius, other.radius, t)!,
      ringWidth: lerpDouble(ringWidth, other.ringWidth, t)!,
      measure: lerpDouble(measure, other.measure, t)!,
    );
  }
}
