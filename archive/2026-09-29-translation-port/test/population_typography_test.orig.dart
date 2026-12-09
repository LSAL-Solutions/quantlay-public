import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/common.dart';
import 'package:quantlay/features/explorer/game_question_controls.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';

import 'support/explorer_fixture.dart';

double axis(TextStyle style, String name) =>
    style.fontVariations!.singleWhere((v) => v.axis == name).value;

void main() {
  final evidence = <Map<String, Object?>>[];
  setUpAll(() async {
    for (final font in [
      ('Archivo', 'Archivo.ttf'),
      ('Newsreader', 'Newsreader.ttf'),
      ('QuantlayMono', 'IBMPlexMono-Regular.ttf'),
    ]) {
      await (FontLoader(
        font.$1,
      )..addFont(rootBundle.load('assets/fonts/${font.$2}'))).load();
    }
  });

  test('the board shares drive both axes with bounded, readable fallbacks', () {
    for (final theme in [QuantlayTheme.light, QuantlayTheme.dark]) {
      for (final width in [390.0, 1440.0]) {
        final type = theme.extension<QuantlayTypeTokens>()!.forWidth(width);
        for (final count in [0, 487, 2398, 4441, 6636, 8192]) {
          final share = QuantlayPopulationType.share(count, 8192)!;
          for (final role in QPopulationRole.values) {
            final style = type.populationLabel(share, role: role);
            expect(style.fontFamily, 'Archivo');
            expect(axis(style, 'wght'), closeTo(200 + 600 * share, .0001));
            expect(axis(style, 'wdth'), closeTo(78 + 40 * share, .0001));
            final fallback = type.populationLabel(
              share,
              role: role,
              variable: false,
            );
            expect(fallback.fontVariations, isEmpty);
            expect(
              fallback.fontWeight,
              share < .5 ? FontWeight.w400 : FontWeight.w700,
            );
            expect(fallback.fontSize, style.fontSize);
            expect(fallback.height, style.height);
            expect(style.color, type.label.color);
            evidence.add({
              'appearance': theme.brightness.name,
              'width': width,
              'role': role.name,
              'count': count,
              'total': 8192,
              'share': share,
              'weight': axis(style, 'wght'),
              'fontWidth': axis(style, 'wdth'),
              'fallbackWeight': fallback.fontWeight!.value,
            });
          }
        }
        expect(axis(type.populationLabel(-1), 'wght'), 200);
        expect(axis(type.populationLabel(2), 'wght'), 800);
        for (final value in [double.nan, double.infinity, null]) {
          expect(type.populationLabel(value), type.label);
        }
        for (final counts in [(0, 0), (-1, 8), (9, 8)]) {
          expect(QuantlayPopulationType.share(counts.$1, counts.$2), isNull);
        }
        expect(type.population.duration, const Duration(milliseconds: 400));
        expect(
          type.cssVariables(
            TextScaler.noScaling,
          )['--ql-type-population-width-min'],
          '78.0',
        );
      }
    }
  });

  test('headers, prose, captions and data retain their shared fixed roles', () {
    for (final theme in [QuantlayTheme.light, QuantlayTheme.dark]) {
      final type = theme.extension<QuantlayTypeTokens>()!;
      final originals = Map.of(type.styles);
      for (final share in [0.0, .06, .54, .81, 1.0]) {
        type.populationLabel(share);
        type.populationLabel(share, role: QPopulationRole.statement);
      }
      expect(type.styles, originals);
      for (final role in GuidanceWeight.values) {
        final guided = QuantlayGuidance.theme(
          theme,
          role,
        ).extension<QuantlayTypeTokens>()!;
        for (final key in QTypeRole.values.where(
          (key) => key != QTypeRole.label,
        )) {
          expect(guided[key], type[key], reason: '${role.name}: ${key.name}');
        }
        // The common read overrides the guide's label axes with its actual count.
        expect(guided.populationLabel(.54), type.populationLabel(.54));
      }
    }
  });

  for (final reduced in [false, true]) {
    testWidgets(
      'only a changed count animates; exact counts and layout stay stable (reduced=$reduced)',
      (t) async {
        Future<void> mount(int count) => t.pumpWidget(
          MaterialApp(
            theme: QuantlayTheme.light,
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: Scaffold(
                body: SizedBox(
                  width: 340,
                  child: QPopulationLabel(
                    label: 'Denver wins',
                    count: count,
                    total: 8192,
                  ),
                ),
              ),
            ),
          ),
        );
        await mount(487);
        final initial = t.widget<Text>(find.text('Denver wins')).style!;
        expect(axis(initial, 'wght'), closeTo(200 + 600 * 487 / 8192, .001));
        await t.pumpAndSettle();
        final box = t.getRect(find.byType(QPopulationText));
        await mount(6636);
        expect(find.text('6,636'), findsOneWidget);
        expect(find.text('487'), findsNothing);
        await t.pump(const Duration(milliseconds: 100));
        final during = t.widget<Text>(find.text('Denver wins')).style!;
        final end = 200 + 600 * 6636 / 8192;
        if (reduced) {
          expect(axis(during, 'wght'), closeTo(end, .001));
        } else {
          expect(
            axis(during, 'wght'),
            inExclusiveRange(axis(initial, 'wght'), end),
          );
        }
        expect(t.getRect(find.byType(QPopulationText)), box);
        await t.pump(const Duration(milliseconds: 400));
        final settled = t.widget<Text>(find.text('Denver wins')).style!;
        expect(axis(settled, 'wght'), closeTo(end, .001));
        expect(t.getRect(find.byType(QPopulationText)), box);
        await t.pump(const Duration(seconds: 8));
        expect(t.widget<Text>(find.text('Denver wins')).style, settled);
        expect(t.binding.hasScheduledFrame, isFalse);
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets('accessible navigation settles a changed share immediately', (
    t,
  ) async {
    Future<void> mount(int count) => t.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(accessibleNavigation: true),
          child: Scaffold(
            body: QPopulationLabel(
              label: 'Denver wins',
              count: count,
              total: 100,
            ),
          ),
        ),
      ),
    );
    await mount(6);
    await mount(81);
    final style = t.widget<Text>(find.text('Denver wins')).style!;
    expect(axis(style, 'wght'), 686);
    expect(axis(style, 'wdth'), closeTo(110.4, .001));
    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'new actions and chips inherit the population policy and keep selection independent',
    (t) async {
      final base = QuantlayTheme.dark;
      final type = base.extension<QuantlayTypeTokens>()!.copyWith(
        population: const QuantlayPopulationType(
          minimumWeight: 300,
          maximumWeight: 700,
          minimumWidth: 90,
          maximumWidth: 110,
        ),
      );
      await t.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.build(base.colorScheme, type: type),
          home: Scaffold(
            body: Column(
              children: [
                QAction(
                  label: 'New action',
                  count: 54,
                  total: 100,
                  onPressed: () {},
                ),
                QChip('New chip', count: 54, total: 100, onTap: () {}),
                QChip(
                  'Selected chip',
                  count: 54,
                  total: 100,
                  selected: true,
                  onTap: () {},
                ),
                const QPopulationLabel(
                  label: 'Statement',
                  count: 54,
                  total: 100,
                  role: QPopulationRole.statement,
                ),
                const QPopulationLabel(label: 'Unknown', count: 0, total: 0),
              ],
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      for (final text in [
        'New action',
        'New chip',
        'Selected chip',
        'Statement',
      ]) {
        final style = t.widget<Text>(find.text(text)).style!;
        expect(axis(style, 'wght'), closeTo(516, .001));
        expect(axis(style, 'wdth'), closeTo(100.8, .001));
      }
      expect(find.text('Not counted'), findsOneWidget);
      expect(
        t.widget<Text>(find.text('Unknown')).style!.fontVariations,
        type.label.fontVariations,
      );
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('a count crossing digit groups cannot move an adjacent control', (
    t,
  ) async {
    Future<void> mount(int count) => t.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: Wrap(
            children: [
              QChip('Denver wins', count: count, total: 8192, onTap: () {}),
              TextButton(
                key: const ValueKey('next-control'),
                onPressed: () {},
                child: const Text('Next'),
              ),
            ],
          ),
        ),
      ),
    );
    await mount(487);
    await t.pumpAndSettle();
    final before = t.getRect(find.byType(FilterChip));
    final next = t.getRect(find.byKey(const ValueKey('next-control')));
    await mount(6636);
    await t.pumpAndSettle();
    expect(t.getRect(find.byType(FilterChip)), before);
    expect(t.getRect(find.byKey(const ValueKey('next-control'))), next);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'measured run progress uses reported work and stops when complete',
    (t) async {
      Future<void> mount(int count) => t.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: SizedBox(
              width: 300,
              child: QPopulationProgress(completed: count, total: 8192),
            ),
          ),
        ),
      );
      await mount(1475);
      expect(find.text('1,475 / 8,192'), findsOneWidget);
      final fill = find.descendant(
        of: find.byType(QPopulationProgress),
        matching: find.byType(ColoredBox),
      );
      final panel = t.getRect(find.byType(QPopulationProgress));
      expect(t.getSize(fill).height, panel.height);
      expect(t.getSize(fill).width, closeTo(panel.width * 1475 / 8192, .001));
      final style = t.widget<Text>(find.text('Running')).style!;
      expect(axis(style, 'wght'), closeTo(200 + 600 * 1475 / 8192, .001));
      await t.pump(const Duration(seconds: 10));
      expect(t.widget<Text>(find.text('Running')).style, style);
      expect(find.text('1,475 / 8,192'), findsOneWidget);
      await mount(8192);
      await t.pumpAndSettle();
      expect(find.text('Done'), findsOneWidget);
      expect(find.text('8,192 / 8,192'), findsOneWidget);
      expect(axis(t.widget<Text>(find.text('Done')).style!, 'wght'), 800);
      expect(t.binding.hasScheduledFrame, isFalse);
      expect(t.takeException(), isNull);
    },
  );

  for (final width in [320.0, 390.0, 1440.0]) {
    testWidgets('real question controls inherit count weighting at $width', (
      t,
    ) async {
      t.view.physicalSize = Size(width, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final c = ExplorerController(repository: testExplorerRepository());
      await c.load(leadGameId);
      await t.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(body: GameQuestionControls(controller: c)),
        ),
      );
      await t.pumpAndSettle();
      if (width < 600) {
        await t.tap(find.byKey(const ValueKey('featured-question-menu')));
        await t.pumpAndSettle();
      }
      final b = c.bundle!;
      final label = t.widgetList<Text>(find.text('${b.awayCode} wins')).first;
      expect(
        axis(label.style!, 'wght'),
        closeTo(
          200 + 600 * b.countFor(ExplorerQuestion.awayWin) / b.populationCount,
          .001,
        ),
      );
      expect(
        find.text(grouped(b.countFor(ExplorerQuestion.awayWin))),
        findsWidgets,
      );
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      c.dispose();
    });
  }

  testWidgets(
    'enlarged mobile labels wrap within their target and expose the denominator',
    (t) async {
      final semantics = t.ensureSemantics();

      await t.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: SizedBox(
                width: 300,
                child: QPopulationLabel(
                  label: 'Kansas City by 3 or more',
                  count: 3363,
                  total: 8192,
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        t.getRect(find.byType(QPopulationText)).right,
        lessThanOrEqualTo(300),
      );
      expect(
        find.bySemanticsLabel('Kansas City by 3 or more: 3,363 of 8,192'),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
      semantics.dispose();
    },
  );

  tearDownAll(() {
    final path = Platform.environment['QUANTLAY_POPULATION_EVIDENCE'];
    if (path != null) {
      File(
        path,
      ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(evidence));
    }
  });
}
