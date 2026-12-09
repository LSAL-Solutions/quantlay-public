import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/theme.dart';

Map<String, Object?> typeSignature(TextStyle? style) => {
  'family': style?.fontFamily,
  'fallback': style?.fontFamilyFallback,
  'size': style?.fontSize,
  'weight': style?.fontWeight,
  'height': style?.height,
  'tracking': style?.letterSpacing,
  'axes': style?.fontVariations,
  'features': style?.fontFeatures,
};

void main() {
  const board = <QTypeRole, (String, double, double, int)>{
    // Material 3's weights in the product's faces (owner 2026-09-29: M3 is
    // the guide): display and page titles 500, the headline 400.
    QTypeRole.displayLarge: ('Newsreader', 44, 1.05, 500),
    QTypeRole.displayMedium: ('Newsreader', 32, 1.1, 500),
    QTypeRole.headline: ('Newsreader', 24, 1.15, 400),
    QTypeRole.finding: ('Archivo', 20, 1.35, 500),
    QTypeRole.bodyLarge: ('Archivo', 16, 1.5, 400),
    QTypeRole.body: ('Archivo', 14, 1.5, 400),
    QTypeRole.caption: ('Archivo', 12, 1.5, 400),
    // M3's label large (14/20, 500); the kicker a sentence-case label over
    // a value (owner 2026-10-17, the polish pass: no tracked capitals).
    QTypeRole.label: ('Archivo', 14, 1.43, 500),
    QTypeRole.kicker: ('Archivo', 12, 1.33, 600),
    // Numbers in the interface face, their figures tabular (two faces).
    QTypeRole.dataLarge: ('Archivo', 44, 1, 500),
    QTypeRole.data: ('Archivo', 14, 1.3, 400),
  };
  // The scene is art set to its band; every other role is on the scale.
  const scene = {
    QTypeRole.sceneIdentity,
    QTypeRole.sceneCompactIdentity,
    QTypeRole.sceneBadge,
    QTypeRole.scenePlace,
    QTypeRole.sceneDate,
    QTypeRole.sceneConditions,
    QTypeRole.sceneTemperature,
  };
  final scale = <double>{
    QTypeScale.micro,
    QTypeScale.small,
    QTypeScale.body,
    QTypeScale.lead,
    QTypeScale.title,
    QTypeScale.display,
    QTypeScale.hero,
  };
  final evidence = <Map<String, Object?>>[];

  for (final theme in [QuantlayTheme.light, QuantlayTheme.dark]) {
    for (final width in [390.0, 768.0, 1440.0]) {
      test(
        'every typography role is complete: ${theme.brightness.name}, $width',
        () {
          final type = theme.extension<QuantlayTypeTokens>()!.forWidth(width);
          expect(type.styles.keys.toSet(), QTypeRole.values.toSet());
          for (final role in QTypeRole.values) {
            final s = type[role];
            expect(s.fontFamily, isIn(['Newsreader', 'Archivo']));
            if (!scene.contains(role)) {
              expect(s.fontSize, isIn(scale), reason: role.name);
            }
            expect(s.fontSize, greaterThan(0), reason: role.name);
            expect(s.height, greaterThanOrEqualTo(1), reason: role.name);
            expect(s.fontWeight, isNotNull, reason: role.name);
            expect(
              s.fontFeatures,
              containsAll(const [
                FontFeature.tabularFigures(),
                FontFeature.liningFigures(),
              ]),
            );
            expect(
              s.fontVariations!.where((v) => v.axis == 'wght').single.value,
              s.fontWeight!.value,
            );
            if (s.fontFamily == 'Newsreader') expect(s.letterSpacing, 0);
            evidence.add({
              'appearance': theme.brightness.name,
              'width': width,
              'role': role.name,
              'family': s.fontFamily,
              'size': s.fontSize,
              'height': s.height,
              'weight': s.fontWeight!.value,
              'tracking': s.letterSpacing,
              'features': s.fontFeatures!.map((f) => f.feature).toList(),
            });
          }
          for (final entry in board.entries) {
            final s = type[entry.key], spec = entry.value;
            expect(s.fontFamily, spec.$1);
            if (width >= 768 ||
                ![
                  QTypeRole.displayLarge,
                  QTypeRole.displayMedium,
                ].contains(entry.key)) {
              expect(s.fontSize, spec.$2);
              expect(s.height, spec.$3);
            }
            expect(s.fontWeight!.value, spec.$4);
          }
          expect(type.displayLarge.fontSize, width < 768 ? 32 : 44);
          expect(type.displayMedium.fontSize, width < 768 ? 24 : 32);
          final css = type.cssVariables(const TextScaler.linear(1.4));
          expect(
            css.length,
            QTypeRole.values.length * 5 + type.population.cssVariables.length,
          );
          for (final role in QTypeRole.values) {
            expect(
              css['--ql-type-${role.name}-size'],
              '${type[role].fontSize! * 1.4}px',
            );
            expect(
              css['--ql-type-${role.name}-weight'],
              '${type[role].fontWeight!.value}',
            );
          }
        },
      );
    }
  }

  test('editorial helpers preserve the named weight; counts and clocks keep tabular figures', () {
    final base = QuantlayTheme.light;
    final type = base.extension<QuantlayTypeTokens>()!;
    for (final role in [type.displayLarge, type.displayMedium, type.headline]) {
      final s = QuantlayTypography.editorial(role);
      expect(s.fontWeight, role.fontWeight);
      // The variable axis carries the role's own weight.
      expect(
        s.fontVariations!.firstWhere((v) => v.axis == 'wght').value,
        role.fontWeight!.value,
      );
    }
    for (final phase in [0.0, .5, 1.0]) {
      for (final style in [
        type.settlement(phase, number: true),
        type.countdown(phase),
        type.countdown(phase, imminent: true),
      ]) {
        expect(style.fontFamily, 'Archivo');
        expect(style.fontFeatures, contains(const FontFeature.tabularFigures()));
      }
    }
    for (final weight in GuidanceWeight.values) {
      final guided = QuantlayGuidance.theme(
        base,
        weight,
      ).extension<QuantlayTypeTokens>()!;
      for (final role in QTypeRole.values) {
        if (type[role].fontFamily != 'Archivo') {
          expect(guided[role], type[role]);
        }
      }
    }
    expect(
      type
          .lerp(QuantlayTheme.dark.extension<QuantlayTypeTokens>(), .5)
          .styles
          .length,
      QTypeRole.values.length,
    );
  });

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('new components inherit shared roles at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      late ThemeData resolved;
      late QuantlayTypeTokens type;
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          builder: (context, child) => QuantlayTypographyScope(child: child!),
          home: Scaffold(
            body: Builder(
              builder: (context) {
                resolved = Theme.of(context);
                type = context.qlType;
                return Column(
                  children: [
                    const Text('Default interface'),
                    Text(
                      'Page title',
                      style: Theme.of(context).textTheme.displayLarge,
                    ),
                    Text('Chart finding', style: context.qlType.finding),
                    FilledButton(
                      onPressed: () {},
                      child: const Text('New button'),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );
      final plain = tester.widget<RichText>(
        find.descendant(
          of: find.text('Default interface'),
          matching: find.byType(RichText),
        ),
      );
      expect(plain.text.style!.fontFamily, 'Archivo');
      expect(plain.text.style!.fontSize, 14);
      final button = tester.widget<RichText>(
        find.descendant(
          of: find.text('New button'),
          matching: find.byType(RichText),
        ),
      );
      expect(button.text.style!.fontFamily, 'Archivo');
      expect(button.text.style!.fontWeight, FontWeight.w500);
      expect(button.text.style!.fontSize, 14);
      expect(
        typeSignature(tester.widget<Text>(find.text('Page title')).style),
        typeSignature(type.displayLarge),
      );
      expect(resolved.dataTableTheme.headingTextStyle, type.kicker);
      expect(resolved.listTileTheme.titleTextStyle, type.body);
      expect(
        typeSignature(resolved.dialogTheme.titleTextStyle),
        typeSignature(type.headline),
      );
      final actual = resolved.textTheme, expected = type.material;
      for (final pair in [
        (actual.displayLarge, expected.displayLarge),
        (actual.displayMedium, expected.displayMedium),
        (actual.displaySmall, expected.displaySmall),
        (actual.headlineLarge, expected.headlineLarge),
        (actual.headlineMedium, expected.headlineMedium),
        (actual.headlineSmall, expected.headlineSmall),
        (actual.titleLarge, expected.titleLarge),
        (actual.titleMedium, expected.titleMedium),
        (actual.titleSmall, expected.titleSmall),
        (actual.bodyLarge, expected.bodyLarge),
        (actual.bodyMedium, expected.bodyMedium),
        (actual.bodySmall, expected.bodySmall),
        (actual.labelLarge, expected.labelLarge),
        (actual.labelMedium, expected.labelMedium),
        (actual.labelSmall, expected.labelSmall),
      ]) {
        expect(typeSignature(pair.$1), typeSignature(pair.$2));
      }
      expect(tester.takeException(), isNull);
    });
  }

  test(
    'components cannot choose a family, size, weight, tracking or font axes',
    () {
      final escapes = <String>[];
      final fonts = RegExp(
        r'\b(?:fontSize|fontFamily|fontFamilyFallback|fontWeight|fontVariations|fontFeatures|letterSpacing|wordSpacing)\s*:',
      );
      final typeHeight = RegExp(
        r'(?:TextStyle\(|(?:qlType|qlText|textTheme)\.\w+\s*\.copyWith\()[^)]*\bheight\s*:',
        dotAll: true,
      );
      for (final file in Directory(
        'lib',
      ).listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart') || file.path.startsWith('lib/theme/')) {
          continue;
        }
        final source = file.readAsStringSync();
        if (fonts.hasMatch(source) || typeHeight.hasMatch(source)) {
          escapes.add(file.path);
        }
      }
      expect(
        escapes,
        isEmpty,
        reason:
            'Add a role to the shared theme rather than a component override.',
      );
    },
  );

  tearDownAll(() {
    final path = Platform.environment['QUANTLAY_TYPE_EVIDENCE'];
    if (path != null) {
      File(path)
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          const JsonEncoder.withIndent('  ').convert(evidence),
        );
    }
  });
}
