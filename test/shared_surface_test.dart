import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/design_system.dart';

void main() {
  for (final theme in [QuantlayTheme.light, QuantlayTheme.dark]) {
    final mode = theme.brightness.name;
    testWidgets('$mode optional surface overrides inherit valid defaults', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  QInsetPanel(
                    role: null,
                    label: 'Contribution',
                    inset: false,
                    child: Text('Band content'),
                  ),
                  EvidenceCard(
                    role: null,
                    label: 'Evidence',
                    children: [Text('Sheet content')],
                  ),
                  QSurfaceColumns(
                    role: null,
                    children: [Text('Column content')],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      for (final (label, role) in [
        ('Band content', QSurfaceRole.band),
        ('Sheet content', QSurfaceRole.sheet),
        ('Column content', QSurfaceRole.band),
      ]) {
        final context = tester.element(find.text(label));
        expect(QSurfaceScope.maybeOf(context), role);
        final material = tester.widget<Material>(
          find
              .ancestor(of: find.text(label), matching: find.byType(Material))
              .first,
        );
        expect(material.color, QuantlaySurfaces.of(context).color(role));
      }
      expect(tester.takeException(), isNull);
    });
    testWidgets('$mode sheets nest as wells, with no clipping or elevation', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: QSurface(
              role: QSurfaceRole.sheet,
              child: QSurface(
                role: QSurfaceRole.sheet,
                child: Text('Nested evidence'),
              ),
            ),
          ),
        ),
      );
      final context = tester.element(find.text('Nested evidence'));
      final tones = QuantlaySurfaces.of(context);
      expect(QSurfaceScope.maybeOf(context), QSurfaceRole.well);
      expect(tones.sheet, isNot(tones.band));
      expect(tones.sheet, isNot(tones.well));
      expect(tones.radius(QSurfaceRole.band), 0);
      expect(tones.radius(QSurfaceRole.sheet), 20);
      expect(tones.radius(QSurfaceRole.well), 12);
      final materials = tester.widgetList<Material>(find.byType(Material));
      expect(materials.every((m) => m.elevation == 0), isTrue);
      expect(materials.every((m) => m.clipBehavior == Clip.none), isTrue);
      final light = tones.strong.computeLuminance();
      final dark = tones.onStrong.computeLuminance();
      final ratio = light > dark
          ? (light + .05) / (dark + .05)
          : (dark + .05) / (light + .05);
      expect(ratio, greaterThan(7));
    });
    testWidgets(
      '$mode primary and tonal controls have distinct readable grounds',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Builder(
                builder: (context) => Column(
                  children: [
                    FilledButton(
                      onPressed: () {},
                      child: const Text('Primary'),
                    ),
                    FilledButton.tonal(
                      style: QuantlayComponentThemes.tonal(context),
                      onPressed: () {},
                      child: const Text('Secondary'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        final tones = QuantlaySurfaces.of(
          tester.element(find.text('Secondary')),
        );
        final buttons = tester
            .widgetList<FilledButton>(find.byType(FilledButton))
            .toList();
        expect(buttons.last.style!.backgroundColor!.resolve({}), tones.well);
        expect(
          theme.filledButtonTheme.style!.backgroundColor!.resolve({}),
          tones.strong,
        );
        expect(tones.well, isNot(tones.strong));
        expect(
          tester.getSize(find.byType(FilledButton).first).height,
          greaterThanOrEqualTo(44),
        );
      },
    );
  }
  testWidgets(
    'scroll boundary uses actual distance; nested scroll cannot overwrite it',
    (tester) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: SizedBox(
              height: 400,
              child: QScrollField(
                child: SingleChildScrollView(
                  controller: scroll,
                  child: const SizedBox(height: 1600, child: Text('Read')),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      QScrollFieldPainter field() =>
          tester
                  .widget<CustomPaint>(
                    find.byKey(const ValueKey('measured-scroll-field')),
                  )
                  .painter!
              as QScrollFieldPainter;
      expect(field().remaining, 1);
      final card = tester.getSize(find.byType(SingleChildScrollView));
      scroll.jumpTo(scroll.position.maxScrollExtent / 2);
      await tester.pump();
      expect(field().remaining, closeTo(.5, .001));
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pump();
      expect(field().remaining, 0);
      expect(field().sag, 0);
      expect(tester.getSize(find.byType(SingleChildScrollView)), card);
      expect(
        tester.binding.transientCallbackCount,
        0,
        reason: 'No idle field clock',
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('counted scroll expressions use actual mounted section starts', (
    tester,
  ) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    final keys = List.generate(3, (_) => GlobalKey());
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: SizedBox(
            height: 400,
            child: QScrollField(
              sections: keys,
              expression: QScrollExpression.sections,
              child: SingleChildScrollView(
                controller: scroll,
                child: Column(
                  children: [
                    for (var i = 0; i < keys.length; i++)
                      SizedBox(
                        key: keys[i],
                        height: 500,
                        child: Text('Section $i'),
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
    QScrollFieldPainter field() =>
        tester
                .widget<CustomPaint>(
                  find.byKey(const ValueKey('measured-scroll-field')),
                )
                .painter!
            as QScrollFieldPainter;
    expect(field().chapters!.count, 3);
    expect(field().chapters!.current, 0);
    expect(field().chapters!.ahead, 2);
    scroll.jumpTo(500);
    await tester.pump();
    expect(field().chapters!.current, 1);
    expect(field().chapters!.ahead, 1);
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    expect(field().chapters!.current, 2);
    expect(field().chapters!.ahead, 0);
    expect(field().remaining, 0);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'distance fields do not invent a scale for an unpublished interval',
    (tester) async {
      Future<QDistanceFieldPainter> field(
        double? remaining,
        double? total,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            home: SizedBox(
              width: 168,
              height: 28,
              child: QDistanceField(
                remaining: remaining,
                total: total,
                label: 'Next run',
              ),
            ),
          ),
        );
        return tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .map((p) => p.painter)
            .whereType<QDistanceFieldPainter>()
            .single;
      }

      expect((await field(60, 120)).remaining, .5);
      expect((await field(60, null)).remaining, isNull);
      expect((await field(-10, 120)).remaining, 0);
      expect((await field(300, 120)).remaining, 1);
      expect(tester.binding.transientCallbackCount, 0);
    },
  );
  test('hero tracks overlap and all paint settles by 2.6 seconds', () {
    const first = QuantlayArrival(0);
    expect(first.sky, 0);
    expect(first.identity, 0);
    expect(first.rise, 4);
    const overlap = QuantlayArrival(800 / 2600);
    expect(overlap.sky, inExclusiveRange(0, 1));
    expect(overlap.identity, inExclusiveRange(0, 1));
    expect(overlap.stage(0), inExclusiveRange(0, 1));
    expect(overlap.stage(1), lessThan(overlap.stage(0)));
    const end = QuantlayArrival.settled;
    expect([
      end.sky,
      end.identity,
      end.stage(2),
      end.loops,
      end.drift,
      end.seam,
    ], everyElement(1));
    expect(end.rise, 0);
    const reduced = QuantlayArrival(.5, reduced: true);
    expect(reduced.clockDuration.inMilliseconds, 200);
    expect(reduced.sky, reduced.identity);
    expect(reduced.rise, 0);
    expect(reduced.loops, 1);
    expect(reduced.seam, 1);
    const grid = QuantlayArrival(.5, grid: true);
    expect(grid.clockDuration.inMilliseconds, 1300);
    expect(grid.loops, 1);
  });
}
