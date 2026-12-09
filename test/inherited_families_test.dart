import 'dart:io';

import 'package:quantlay/features/guild/guild_widgets.dart';
import 'package:quantlay/layout/page_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/layout/spacing.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/common.dart';
import 'package:quantlay/features/homepage/featured_game_type.dart';

void main() {
  setUpAll(() async {
    for (final f in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('Newsreader', 'assets/fonts/Newsreader.ttf'),
    ]) {
      await (FontLoader(f.$1)..addFont(rootBundle.load(f.$2))).load();
    }
  });

  test('register shading stays distinct and its labels stay readable', () {
    double contrast(Color a, Color b) {
      final first = a.computeLuminance(), second = b.computeLuminance();
      return first > second
          ? (first + .05) / (second + .05)
          : (second + .05) / (first + .05);
    }

    for (final theme in [QuantlayTheme.light, QuantlayTheme.dark]) {
      final tones = theme.extension<QuantlayRegisterTheme>()!;
      expect(tones.frame, isNot(tones.paper));
      expect(tones.tile, isNot(tones.paper));
      for (final pair in [
        (tones.accent, tones.frame),
        (tones.accent, tones.accentWash),
        (tones.onLead, tones.lead),
        (tones.onAvailable, tones.available),
      ]) {
        expect(contrast(pair.$1, pair.$2), greaterThanOrEqualTo(4.5));
      }
    }
  });

  test('product text cannot bypass the inherited type roles', () {
    final escapes = <String>[];
    final typography = RegExp(
      r'\b(fontSize|fontFamily|fontWeight|fontVariations|letterSpacing)\s*:',
    );
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart') || file.path.startsWith('lib/theme/')) {
        continue;
      }
      if (typography.hasMatch(file.readAsStringSync())) escapes.add(file.path);
    }
    expect(
      escapes,
      isEmpty,
      reason: 'Type policy belongs in the shared theme.',
    );
  });

  testWidgets(
    'one role override reaches section labels, actions and Material in both themes',
    (tester) async {
      for (final base in [QuantlayTheme.light, QuantlayTheme.dark]) {
        final original = base.extension<QuantlayTypeTokens>()!;
        final type = original.copyWith(
          styles: {
            QTypeRole.kicker: original.kicker.copyWith(
              fontSize: 16,
              letterSpacing: 2,
            ),
            QTypeRole.label: original.label.copyWith(fontSize: 18),
          },
        );
        final actions = base.extension<QuantlayActionTokens>()!.copyWith(
          ask: const BeveledRectangleBorder(),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: QuantlayTheme.build(
              base.colorScheme,
              type: type,
              actions: actions,
            ),
            home: Scaffold(
              body: QColumn(
                children: [
                  const FeaturedSectionLabel('What to watch'),
                  const QSectionLabel('Quantlay’s view'),
                  const Eyebrow('Historical sample'),
                  const GuildLabel('Public project briefs'),
                  const QPageMasthead(
                    title: 'A shared reader',
                    eyebrow: 'Current scope',
                  ),
                  QAction(
                    role: QActionRole.ask,
                    label: 'Ask this game',
                    onPressed: () {},
                  ),
                  QAction(
                    role: QActionRole.ask,
                    label: 'Ask about this player',
                    onPressed: () {},
                  ),
                  TextButton(onPressed: () {}, child: const Text('Show more')),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (final label in [
          'What to watch',
          'Quantlay’s view',
          'Historical sample',
          'Public project briefs',
          'Current scope',
        ]) {
          expect(tester.widget<Text>(find.text(label)).style, type.kicker);
        }
        for (final button in tester.widgetList<OutlinedButton>(
          find.byType(OutlinedButton),
        )) {
          expect(button.style!.textStyle!.resolve({}), type.label);
          expect(button.style!.shape!.resolve({}), actions.ask);
        }
        final materialStyle = DefaultTextStyle.of(
          tester.element(find.text('Show more')),
        ).style;
        expect(materialStyle.fontFamily, type.label.fontFamily);
        expect(materialStyle.fontSize, type.label.fontSize);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('section controls share a line and wrap for enlarged text', (
    tester,
  ) async {
    Future<void> mount(double width, double scale) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: width,
                  child: QSectionHeader(
                    title: const QSectionLabel('Quantlay’s view'),
                    action: SegmentedButton<int>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: 0, label: Text('Win')),
                        ButtonSegment(value: 1, label: Text('Spread')),
                        ButtonSegment(value: 2, label: Text('Total')),
                      ],
                      selected: const {1},
                      onSelectionChanged: (_) {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await mount(380, 1);
    final label = find.text('Quantlay’s view'),
        control = find.byType(SegmentedButton<int>);
    expect(
      tester.getCenter(label).dy,
      closeTo(tester.getCenter(control).dy, .1),
    );
    expect(
      tester.getTopLeft(control).dx,
      greaterThan(tester.getTopRight(label).dx),
    );
    await mount(300, 2);
    expect(
      tester.getTopLeft(control).dy,
      greaterThan(tester.getBottomLeft(label).dy),
    );
    expect(tester.getBottomRight(control).dx, lessThanOrEqualTo(300));
    expect(tester.takeException(), isNull);
  });

  testWidgets('large labels remain in the safe area of each action shape', (
    tester,
  ) async {
    const roles = [
      QActionRole.primary,
      QActionRole.ask,
      QActionRole.pin,
      QActionRole.save,
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 280,
                child: QColumn(
                  children: [
                    for (final role in roles)
                      QAction(
                        key: ValueKey(role),
                        role: role,
                        label: 'A readable action label',
                        onPressed: () {},
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final role in roles) {
      final button = find.descendant(
        of: find.byKey(ValueKey(role)),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      );
      final widget = tester.widget<ButtonStyleButton>(button);
      final rect = tester.getRect(button);
      final label = tester.getRect(
        find.descendant(
          of: button,
          matching: find.text('A readable action label'),
        ),
      );
      expect(rect.height, greaterThanOrEqualTo(48));
      expect(rect.width, lessThanOrEqualTo(280));
      final outline = widget.style!.shape!
          .resolve({})!
          .getOuterPath(Offset.zero & rect.size);
      for (final point in [
        label.topLeft,
        label.topRight,
        label.bottomLeft,
        label.bottomRight,
      ]) {
        expect(
          outline.contains(point - rect.topLeft),
          isTrue,
          reason: '$role safe text area',
        );
      }
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('exact counts never interpolate while label weight settles', (
    tester,
  ) async {
    Future<void> mount(int count) => tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        home: Scaffold(
          body: QPopulationLabel(
            label: 'Denver wins',
            count: count,
            total: 8192,
          ),
        ),
      ),
    );
    await mount(487);
    await tester.pumpAndSettle();
    final before = tester.widget<Text>(find.text('Denver wins')).style!;
    await mount(6636);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('6,636'), findsOneWidget);
    expect(find.text('487'), findsNothing);
    await tester.pumpAndSettle();
    final after = tester.widget<Text>(find.text('Denver wins')).style!;
    expect(after.fontSize, before.fontSize);
    expect(after.fontFamily, before.fontFamily);
    expect(
      after.fontVariations!.first.value,
      greaterThan(before.fontVariations!.first.value),
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('both toggle families keep contrasting ink when selected', (
    tester,
  ) async {
    for (final theme in [QuantlayTheme.light, QuantlayTheme.dark]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Column(
              children: [
                QChip('Filter', selected: true, onTap: () {}),
                ChoiceChip(
                  label: const Text('Choice'),
                  selected: true,
                  onSelected: (_) {},
                ),
                QChip('Unselected', onTap: () {}),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final label in ['Filter', 'Choice']) {
        final style = DefaultTextStyle.of(tester.element(find.text(label)))
            .style;
        expect(style.color, theme.colorScheme.surface);
      }
      expect(
        DefaultTextStyle.of(tester.element(find.text('Unselected')))
            .style
            .color,
        theme.colorScheme.onSurface,
      );
      expect(tester.takeException(), isNull);
    }
  });
}
