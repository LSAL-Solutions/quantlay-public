import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/theme.dart';

/// The landing's kickers, COMING tags and step numerals are 11 to 13 px text
/// in the landing's accent ("copper"), on the ground, the band and the sheet.
/// WCAG AA for text is 4.5:1 (the owner's text contrast is a hard gate); the
/// light accent was 2.8 to 3.3:1 on those three.
double _ratio(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + .05) / (math.min(x, y) + .05);
}

void main() {
  for (final (name, theme, tokens) in [
    ('light', QuantlayTheme.light, QuantlayLandingTokens.light),
    ('dark', QuantlayTheme.dark, QuantlayLandingTokens.dark),
  ]) {
    test('$name: the kicker ink clears 4.5:1 on the ground, band and sheet', () {
      final surfaces = QuantlaySurfaces.fromScheme(theme.colorScheme);
      for (final (where, background) in [
        ('ground', theme.scaffoldBackgroundColor),
        ('band', surfaces.band),
        ('sheet', surfaces.sheet),
      ]) {
        expect(
          _ratio(tokens.copper, background),
          greaterThanOrEqualTo(4.5),
          reason: '$name kicker ink on the $where',
        );
      }
    });
  }

  test('the light kicker ink is the site\'s accent ink, not a second clay', () {
    expect(
      QuantlayLandingTokens.light.copper,
      QuantlayRegisterTheme.fromScheme(QuantlayColors.light).accent,
    );
  });
}
