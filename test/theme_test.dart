import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/common.dart';

double contrast(Color foreground, Color background) {
  final effective = Color.alphaBlend(foreground, background);
  final a = effective.computeLuminance(), b = background.computeLuminance();
  return (math.max(a, b) + .05) / (math.min(a, b) + .05);
}

void main() {
  for (final entry in [
    ('dark', QuantlayTheme.dark),
    ('light', QuantlayTheme.light),
  ]) {
    testWidgets('${entry.$1} population chip labels render with contrast', (
      tester,
    ) async {
      final theme = entry.$2;
      final chart = QuantlayChartTheme.fromScheme(theme.colorScheme);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: ChipTheme(
              data: chart.questionChips(theme),
              child: Row(
                children: [
                  QChip('All games', onTap: () {}),
                  QChip('KC by 7+', selected: true, onTap: () {}),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final item in [
        ('All games', theme.chipTheme.backgroundColor!),
        ('KC by 7+', chart.selection(theme.colorScheme)),
      ]) {
        final text = tester.widget<RichText>(
          find.byWidgetPredicate(
            (widget) =>
                widget is RichText && widget.text.toPlainText() == item.$1,
          ),
        );
        expect(
          contrast(text.text.style!.color!, item.$2),
          greaterThanOrEqualTo(4.5),
          reason:
              '${item.$1} must retain readable text after chip state resolves',
        );
      }
    });
    test('${entry.$1} semantic text and component pairs meet contrast', () {
      final theme = entry.$2,
          s = theme.colorScheme,
          c = theme.extension<QuantlaySemanticColors>()!;
      for (final surface in [
        s.surface,
        s.surfaceContainerLow,
        s.surfaceContainer,
        s.surfaceContainerHigh,
      ]) {
        expect(
          contrast(s.onSurface, surface),
          greaterThanOrEqualTo(4.5),
          reason: 'primary text on ${surface.toARGB32().toRadixString(16)}',
        );
        expect(
          contrast(s.onSurfaceVariant, surface),
          greaterThanOrEqualTo(4.5),
          reason: 'secondary text',
        );
      }
      for (final role in [
        ('simulation', c.simulation),
        ('realized', c.realized),
        ('market', c.market),
        ('scenario', c.scenario),
        ('evidence', c.evidence),
      ]) {
        expect(
          contrast(role.$2, s.surface),
          greaterThanOrEqualTo(4.5),
          reason: role.$1,
        );
      }
      expect(
        contrast(c.neutralGeometry, s.surface),
        greaterThanOrEqualTo(3),
        reason: 'non-text contextual geometry; labels use onSurfaceVariant',
      );
      for (final pair in [
        (s.onPrimary, s.primary),
        (s.onPrimaryContainer, s.primaryContainer),
        (s.onSecondaryContainer, s.secondaryContainer),
        (s.onTertiaryContainer, s.tertiaryContainer),
        (s.onError, s.error),
      ]) {
        expect(contrast(pair.$1, pair.$2), greaterThanOrEqualTo(4.5));
      }
      final button = theme.filledButtonTheme.style!;
      expect(
        contrast(
          button.foregroundColor!.resolve({})!,
          button.backgroundColor!.resolve({})!,
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(
          button.foregroundColor!.resolve({WidgetState.disabled})!,
          button.backgroundColor!.resolve({WidgetState.disabled})!,
        ),
        greaterThanOrEqualTo(3),
        reason: 'disabled controls remain readable',
      );
      expect(
        contrast(
          theme.outlinedButtonTheme.style!.side!.resolve({
            WidgetState.focused,
          })!.color,
          s.surface,
        ),
        greaterThanOrEqualTo(3),
        reason: 'keyboard focus',
      );
      expect(
        contrast(c.pathDefault, s.surface),
        greaterThanOrEqualTo(3),
        reason: 'default informative geometry',
      );
      expect(theme.useMaterial3, isTrue);
    });
  }
  test('semantic extension interpolation and overrides retain each role', () {
    final a = QuantlayTheme.dark.extension<QuantlaySemanticColors>()!;
    final b = QuantlayTheme.light.extension<QuantlaySemanticColors>()!;
    expect(a.lerp(b, .5).scenario, Color.lerp(a.scenario, b.scenario, .5));
    expect(a.copyWith(simulation: b.simulation).market, a.market);
    expect(a.copyWith(simulation: b.simulation).simulation, b.simulation);
    // M3's large-increased step (20): the product's cards and dock.
    expect(QuantlayTheme.dark.extension<QuantlayShapes>()!.lgInc, 20);
  });
  test('feature code has no local palette or typography settings', () {
    final color = RegExp(
      r'\bColor\s*\(|\bColor\.from(?:ARGB|RGBO)|\bColors\.(?:cyan|blue|purple|green|red|white|black)\b',
    );
    final styles = RegExp(r'\b(?:fontSize|fontWeight|letterSpacing)\s*:');
    for (final file
        in Directory('lib')
            .listSync(recursive: true)
            .whereType<File>()
            .where(
              (f) => f.path.endsWith('.dart') && !f.path.contains('/theme/'),
            )) {
      final source = file.readAsStringSync();
      // Weather is existing scene artwork, not the data/UI palette. Its hues
      // are retained and its chroma is constrained by QuantlayVisualLayers.
      // navigation_rule uses black solely as an alpha-mask, never visible ink.
      const artwork = {
        'lib/features/homepage/featured_game_header.dart',
        'lib/widgets/scene_text.dart',
        'lib/widgets/navigation_rule.dart',
      };
      expect(
        !artwork.contains(file.path) && color.hasMatch(source),
        isFalse,
        reason: 'Palette escaped into ${file.path}',
      );
      expect(
        styles.hasMatch(source),
        isFalse,
        reason: 'Typography/component override in ${file.path}',
      );
      expect(
        source.contains('Q.'),
        isFalse,
        reason: 'Legacy palette in ${file.path}',
      );
    }
  });
  test('game tools retain the deployed neutral treatment and legible ink in both themes', () {
    for (final scheme in [QuantlayColors.light, QuantlayColors.dark]) {
      final chat = QuantlayChatTheme.fromScheme(scheme);
      expect(chat.bar, QuantlayColors.quietOf(scheme));
      expect(chat.barSelected, QuantlayColors.quietOf(scheme));
      for (final fill in [chat.bar, chat.barSelected]) {
        expect(contrast(chat.onBar, fill), greaterThanOrEqualTo(4.5));
      }
    }
  });
}
