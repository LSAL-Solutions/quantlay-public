import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/design_system.dart';
import 'package:quantlay/features/markets/market_chart_spec.dart';
import 'package:quantlay/layout/compact_layout.dart';
import 'package:quantlay/widgets/player_portrait.dart';

Future<void> host(
  WidgetTester t,
  Widget child, {
  double width = 1100,
  double height = 700,
  ThemeData? theme,
  bool reduced = true,
  TextDirection direction = TextDirection.ltr,
  bool globalScroll = false,
}) async {
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 1;
  await t.pumpWidget(
    MaterialApp(
      theme: theme ?? QuantlayTheme.light,
      scrollBehavior: globalScroll
          ? const QuantlayScrollBehavior()
          : const MaterialScrollBehavior(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: QuantlayTypographyScope(
          child: QActionExperienceScope(
            child: Directionality(textDirection: direction, child: child!),
          ),
        ),
      ),
      home: Scaffold(
        body: Align(alignment: Alignment.topLeft, child: child),
      ),
    ),
  );
  await t.pump();
}

Finder surface(String key) => find.descendant(
  of: find.byKey(ValueKey(key)),
  matching: find.byKey(const ValueKey('carousel-item-surface')),
);
BoxDecoration decoration(WidgetTester t, String key) =>
    t.widget<AnimatedContainer>(surface(key)).decoration! as BoxDecoration;

QCarouselSurface item(int i, {VoidCallback? onTap, bool enabled = true}) =>
    QCarouselSurface(
      key: ValueKey('item-$i'),
      label: 'Game $i',
      onTap: onTap,
      enabled: enabled,
      unavailableReason: enabled ? null : 'Forecast is not available',
      builder: (_, ink) => Center(
        child: Text('Game $i', style: TextStyle(color: ink)),
      ),
      previewBuilder: (_, ink) => Center(
        child: Text('G$i', style: TextStyle(color: ink)),
      ),
    );
QScrollFieldPainter scrollPainter(WidgetTester t) =>
    t
            .widget<CustomPaint>(
              find.byKey(const ValueKey('measured-scroll-field')).last,
            )
            .painter!
        as QScrollFieldPainter;

void main() {
  tearDown(() {
    TestWidgetsFlutterBinding.instance.platformDispatcher.clearAllTestValues();
  });
  setUp(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.single;
    addTearDown(view.resetPhysicalSize);
    addTearDown(view.resetDevicePixelRatio);
  });

  for (final dark in [false, true]) {
    testWidgets('layer mechanics keep site colors and typography: dark=$dark', (
      t,
    ) async {
      final scheme = dark ? QuantlayColors.dark : QuantlayColors.light;
      final theme = QuantlayTheme.build(scheme);
      late BuildContext context;
      await host(
        t,
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
        theme: theme,
      );
      final layers = QuantlayVisualLayers.of(context),
          chart = QuantlayChartTheme.of(context);
      final palette = QuantlayRenderPalette.chart(context);
      expect(Theme.of(context).colorScheme, scheme);
      expect(layers.ground, scheme.surface);
      expect(layers.litData, scheme.primary);
      expect(layers.answer, scheme.onSurface);
      expect(chart.answer, layers.answer);
      expect(chart.selection(scheme), layers.selection);
      expect(chart.selectionInk(scheme), layers.onSelection);
      expect(
        QuantlayVisualLayers.contrast(layers.onSelection, layers.selection),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        QuantlayVisualLayers.contrast(layers.answer, layers.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        QVisualLayer.values.where(layers.chromatic).length,
        layers.chromaticBudget,
      );
      expect(layers.path(QPathState.context).opacity, dark ? .18 : .28);
      expect(layers.path(QPathState.contextHover).opacity, dark ? .36 : .45);
      expect(layers.path(QPathState.contextHover).width, 1);
      expect(layers.path(QPathState.litHover).width, 1.6);
      expect(layers.path(QPathState.lit).opacity, dark ? .55 : .70);
      expect(palette.pathOpacity(lit: true, focus: true), .9);
      expect(palette.pathWidth(focus: true), 1.6);
      expect(palette.pathWidth(pinned: true), 2);
      expect(palette.pathPinned, layers.answer);
      expect(layers.pathInk(QPathState.lit), palette.pathSelected);
      expect(layers.pathInk(QPathState.context), palette.pathDefault);
      final source = HSLColor.fromColor(scheme.primary)
          .withSaturation(.9)
          .toColor();
      final scene = HSLColor.fromColor(layers.scene(source));
      expect(
        scene.saturation,
        lessThanOrEqualTo(layers.sceneSaturationLimit + .01),
      );
      expect(scene.hue, closeTo(HSLColor.fromColor(source).hue, 1));
      expect(layers.marketMarker, scheme.onSurface);
      final spec = MarketChartSpec(
        kind: 'mass',
        x: const [0, 1],
        all: const [5, 5],
        matching: const [1, 2],
        palette: palette,
        markers: const [(1, .4)],
      );
      expect(jsonDecode(spec.json())['hollowMarketMarker'], !dark);
      final other = (dark ? QuantlayTheme.light : QuantlayTheme.dark)
          .extension<QuantlayTypeTokens>()!;
      final type = theme.extension<QuantlayTypeTokens>()!;
      expect(type.displayLarge.fontWeight, other.displayLarge.fontWeight);
      expect(type.body.fontFamily, 'Archivo');
    });
  }

  testWidgets(
    'one inherited layer override reaches renderer, chips and win track',
    (t) async {
      final original = QuantlayTheme.light.extension<QuantlayVisualLayers>()!;
      // Existing site colors deliberately exchanged, to expose a hard-coded consumer.
      final layers = original.copyWith(
        litData: original.live,
        answer: original.contextData,
        selection: original.live,
        onSelection: original.ground,
        contextOpacity: .4,
      );
      final theme = QuantlayTheme.build(
        QuantlayColors.light,
        visualLayers: layers,
      );
      late BuildContext context;
      await host(
        t,
        Builder(
          builder: (c) {
            context = c;
            return SizedBox(
              width: 300,
              child: QWinChanceTrack(
                away: 54,
                home: 45,
                ties: 1,
                awayLabel: 'DEN',
                homeLabel: 'KC',
                awayColor: QuantlayColors.light.primary,
                homeColor: QuantlayColors.light.tertiary,
              ),
            );
          },
        ),
        theme: theme,
      );
      final palette = QuantlayRenderPalette.chart(context),
          chart = QuantlayChartTheme.of(context);
      expect(palette.pathSelected, layers.litData);
      expect(palette.pathPinned, layers.answer);
      expect(chart.accent, layers.litData);
      expect(chart.questionChips(theme).selectedColor, layers.selection);
      final colors = t
          .widgetList<ColoredBox>(find.byType(ColoredBox))
          .map((w) => w.color);
      expect(colors, contains(layers.contextData.withValues(alpha: .4)));
      final seam = t.getRect(find.byKey(const ValueKey('win-chance-seam')));
      expect(seam.left, closeTo(162, .001));
      expect(seam.width, closeTo(3, .001));
      expect(find.text('DEN 54.0% · Tie 1.0% · KC 45.0%'), findsOneWidget);
    },
  );

  testWidgets(
    'win track handles empty and very narrow data without invalid geometry',
    (t) async {
      for (final width in [0.0, .5, 100.0]) {
        await host(
          t,
          SizedBox(
            width: width,
            child: QWinChanceTrack(
              away: 0,
              home: 100,
              ties: 0,
              showLabels: false,
              awayLabel: 'A',
              homeLabel: 'B',
              awayColor: QuantlayColors.light.primary,
              homeColor: QuantlayColors.light.tertiary,
            ),
          ),
        );
        expect(t.takeException(), isNull);
      }
    },
  );

  for (final axis in Axis.values) {
    for (final layout in QCarouselLayout.values) {
      testWidgets(
        '$layout $axis inherits a single selection and keyboard movement',
        (t) async {
          final controller = QCarouselController();
          final selections = <int>[];
          await host(
            t,
            SizedBox(
              width: 650,
              height: 360,
              child: QCarousel(
                axis: axis,
                layout: layout,
                controller: controller,
                itemCount: 9,
                itemExtent: 180,
                itemExtents: [for (var i = 0; i < 9; i++) 130.0 + i * 5],
                onSelectionChanged: selections.add,
                itemBuilder: (_, i) => item(i),
              ),
            ),
          );
          await t.pumpAndSettle();
          final selectedColor = QuantlayTheme.light
              .extension<QuantlayCarouselTheme>()!
              .selected;
          expect(decoration(t, 'item-0').color, selectedColor);
          expect(decoration(t, 'item-1').color, isNot(selectedColor));
          final focus = t.widget<FocusableActionDetector>(
            find.descendant(
              of: find.byKey(const ValueKey('item-0')),
              matching: find.byType(FocusableActionDetector),
            ),
          );
          // Touch selection also makes a rail item focusable, without a local onTap.
          expect(focus.enabled, isTrue);
          await t.tap(find.byKey(const ValueKey('item-0')));
          await t.sendKeyEvent(LogicalKeyboardKey.tab);
          await t.sendKeyEvent(
            axis == Axis.horizontal
                ? LogicalKeyboardKey.arrowRight
                : LogicalKeyboardKey.arrowDown,
          );
          await t.pumpAndSettle();
          expect(controller.index, 1);
          expect(selections.last, 1);
          expect(decoration(t, 'item-1').color, selectedColor);
          expect(
            t
                .widgetList<AnimatedContainer>(
                  find.byKey(const ValueKey('carousel-item-surface')),
                )
                .where(
                  (w) =>
                      (w.decoration! as BoxDecoration).color == selectedColor,
                )
                .length,
            1,
          );
          expect(decoration(t, 'item-1').boxShadow, isNull);
          expect(t.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'theme geometry overrides reach new rails without local styling',
    (t) async {
      const policy = QuantlayCarouselMechanics(
        target: 48,
        peek: 24,
        labelThreshold: 128,
        radiusFactor: .2,
        leadingArch: 24,
        duration: Duration(milliseconds: 70),
      );
      final carousel = QuantlayTheme.light
          .extension<QuantlayCarouselTheme>()!
          .copyWith(mechanics: policy);
      await host(
        t,
        SizedBox(
          height: 120,
          child: QCarousel(
            itemCount: 4,
            itemExtent: 500,
            itemBuilder: (_, i) => item(i),
          ),
        ),
        width: 390,
        theme: QuantlayTheme.build(QuantlayColors.light, carousel: carousel),
        reduced: false,
      );
      expect(t.widget<CarouselView>(find.byType(CarouselView)).itemExtent, 362);
      expect(
        t.widget<AnimatedContainer>(surface('item-0')).duration,
        policy.duration,
      );
      final corners = decoration(t, 'item-0').borderRadius! as BorderRadius;
      expect(corners.topLeft.x, 24);
      expect(t.takeException(), isNull);
    },
  );

  for (final axis in Axis.values) {
    testWidgets('native carousel owns its themed gap on $axis', (t) async {
      final carousel = QuantlayTheme.light
          .extension<QuantlayCarouselTheme>()!
          .copyWith(mechanics: const QuantlayCarouselMechanics(gap: 12));
      await host(
        t,
        SizedBox(
          width: 650,
          height: 350,
          child: QCarousel(
            axis: axis,
            itemExtent: 200,
            itemCount: 8,
            itemBuilder: (_, i) => item(i),
          ),
        ),
        theme: QuantlayTheme.build(QuantlayColors.light, carousel: carousel),
      );
      await t.pumpAndSettle();
      final first = t.getRect(surface('item-0'));
      final second = t.getRect(surface('item-1'));
      expect(
        axis == Axis.horizontal
            ? second.left - first.right
            : second.top - first.bottom,
        closeTo(12, .01),
      );
      expect(first.shortestSide, greaterThanOrEqualTo(44));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets(
    'dragging holds the outline and snaps to the leading edge on release',
    (t) async {
      await host(
        t,
        SizedBox(
          width: 500,
          height: 120,
          child: QCarousel(
            layout: QCarouselLayout.multiAspect,
            itemCount: 8,
            itemExtent: 180,
            itemBuilder: (_, i) => item(i),
          ),
        ),
        reduced: false,
      );
      await t.pumpAndSettle();
      final gesture = await t.startGesture(const Offset(350, 60));
      await t.pump();
      await gesture.moveBy(const Offset(-30, 0));
      await t.pump();
      final held = decoration(t, 'item-1').borderRadius;
      await gesture.moveBy(const Offset(-35, 0));
      await t.pump(const Duration(milliseconds: 32));
      expect(decoration(t, 'item-1').borderRadius, held);
      await gesture.up();
      await t.pumpAndSettle();
      final state = t.state<ScrollableState>(find.byType(Scrollable));
      expect(state.position.pixels % 188, closeTo(0, .5));
      expect(t.binding.transientCallbackCount, 0);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'controlled selection, RTL and Shift group navigation stay in sync',
    (t) async {
      final control = QCarouselController();
      final selected = ValueNotifier<int>(2);
      addTearDown(selected.dispose);
      await host(
        t,
        ValueListenableBuilder<int>(
          valueListenable: selected,
          builder: (_, value, _) => SizedBox(
            width: 650,
            height: 120,
            child: QCarousel(
              controller: control,
              itemCount: 8,
              itemExtent: 180,
              selectedIndex: value,
              onSelectionChanged: (v) => selected.value = v,
              itemBuilder: (_, i) => item(i),
            ),
          ),
        ),
        direction: TextDirection.rtl,
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('item-0')));
      await t.pump();
      expect(selected.value, 0);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await t.pumpAndSettle();
      expect(control.index, 3);
      expect(selected.value, 3);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'mobile defaults to uncontained and vertical rail shows 3.5 rows',
    (t) async {
      await host(
        t,
        SizedBox(
          height: 120,
          child: QCarousel(
            layout: QCarouselLayout.hero,
            itemCount: 5,
            itemExtent: 500,
            itemBuilder: (_, i) => item(i),
          ),
        ),
        width: 390,
      );
      final horizontal = t.widget<CarouselView>(find.byType(CarouselView));
      expect(horizontal.itemExtent, 370);
      expect(horizontal.flexWeights, isNull);
      await host(
        t,
        SizedBox(
          width: 200,
          height: 300,
          child: QCarousel(
            axis: Axis.vertical,
            itemCount: 8,
            itemBuilder: (_, i) => item(i),
          ),
        ),
        width: 390,
      );
      expect(
        t.widget<CarouselView>(find.byType(CarouselView)).itemExtent,
        closeTo(300 / 3.5, .001),
      );
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'native trailing cards reflow to a rounded empty peek instead of clipping text',
    (t) async {
      await host(
        t,
        SizedBox(
          height: 120,
          child: QCarousel(
            itemExtent: 500,
            itemCount: 5,
            itemBuilder: (_, i) => item(i),
          ),
        ),
        width: 390,
        globalScroll: true,
      );
      await t.pumpAndSettle();
      expect(find.text('Game 1'), findsNothing);
      expect(find.text('G1'), findsNothing);
      final peek = t.getRect(surface('item-1'));
      expect(peek.width, closeTo(16, .1));
      expect(peek.right, lessThanOrEqualTo(390));
      expect(decoration(t, 'item-1').borderRadius, BorderRadius.circular(6));
      expect(
        find.byType(QScrollField),
        findsNothing,
        reason: 'the rail owns its peek; no duplicate boundary',
      );
      expect(t.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'shrinking radius, empty sliver and touch target inherit geometry',
    (t) async {
      final mechanics = QuantlayTheme.light
          .extension<QuantlayCarouselTheme>()!
          .mechanics;
      for (final width in [150.0, 110.0, 76.0, 48.0, 28.0]) {
        int taps = 0;
        await host(
          t,
          SizedBox(
            width: 160,
            height: 100,
            child: QCarouselSurface(
              key: const ValueKey('sliver'),
              visualExtent: width,
              onTap: () => taps++,
              label: 'Denver at Kansas City',
              builder: (_, _) => const Text('Full label'),
              previewBuilder: (_, _) => const Text('Preview'),
            ),
          ),
        );
        expect(
          decoration(t, 'sliver').borderRadius,
          BorderRadius.circular(mechanics.radius(width)),
        );
        expect(
          find.text('Full label'),
          width >= 96 ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('Preview'),
          width < 96 && width >= 40 ? findsOneWidget : findsNothing,
        );
        // The visual may be 28 wide, but its slot still accepts a tap at x=40.
        await t.tapAt(const Offset(40, 50));
        await t.pump();
        expect(taps, 1);
        expect(t.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'hover does not move neighbors; touch focuses immediately and disabled explains why',
    (t) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await host(
        t,
        Row(
          children: [
            SizedBox(
              width: 150,
              height: 100,
              child: QCarouselSurface(
                key: const ValueKey('touch'),
                focusNode: focus,
                onTap: () {},
                builder: (_, _) => const Text('First'),
              ),
            ),
            SizedBox(width: 150, height: 100, child: item(1, enabled: false)),
          ],
        ),
        reduced: false,
      );
      final before = t.getRect(find.byKey(const ValueKey('item-1')));
      final gesture = await t.startGesture(const Offset(50, 50));
      await t.pump();
      expect(
        t.widget<AnimatedContainer>(surface('touch')).foregroundDecoration,
        isNotNull,
      );
      await gesture.up();
      await t.pumpAndSettle();
      final resting = decoration(t, 'touch').borderRadius;
      final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(700, 400));
      await mouse.moveTo(const Offset(50, 50));
      await t.pumpAndSettle();
      expect(decoration(t, 'touch').borderRadius, isNot(resting));
      expect(t.getRect(find.byKey(const ValueKey('item-1'))), before);
      focus.requestFocus();
      await t.pumpAndSettle();
      final ring =
          t.widget<AnimatedContainer>(surface('touch')).foregroundDecoration!
              as BoxDecoration;
      expect((ring.border! as Border).top.strokeInset, -2);
      final semantics = t.ensureSemantics();
      await t.pump();
      expect(
        t
            .getSemantics(find.byKey(const ValueKey('item-1')))
            .getSemanticsData()
            .hint,
        'Forecast is not available',
      );
      semantics.dispose();
      await mouse.removePointer();
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'reduced motion suppresses live pulse while preserving its semantic color',
    (t) async {
      await host(
        t,
        SizedBox(
          width: 150,
          height: 100,
          child: QCarouselSurface(
            live: true,
            builder: (_, _) => const Text('Live'),
          ),
        ),
      );
      await t.pumpAndSettle();
      final fills = t
          .widgetList<Container>(find.byType(Container))
          .where((w) => w.decoration is BoxDecoration)
          .map((w) => (w.decoration! as BoxDecoration).color);
      expect(
        fills,
        contains(QuantlayTheme.light.extension<QuantlayVisualLayers>()!.live),
      );
      expect(t.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'universal icons are named; product actions retain words and counts',
    (t) async {
      await host(
        t,
        Wrap(
          children: [
            QSiteAction(verb: QVerb.close, onPressed: () {}),
            QSiteAction(verb: QVerb.pinPath, onPressed: () {}),
            QSiteAction(
              verb: QVerb.builds,
              destination: true,
              onPressed: () {},
            ),
            QSiteAction(
              verb: QVerb.custom,
              label: 'Total over 42.5',
              count: 3370,
              total: 8192,
              onPressed: () {},
            ),
          ],
        ),
        width: 390,
      );
      expect(find.byTooltip('Close'), findsOneWidget);
      expect(find.text('Close'), findsNothing);
      expect(find.text('Pin this path'), findsOneWidget);
      expect(find.text('Builds'), findsOneWidget);
      expect(find.textContaining('3,370', findRichText: true), findsWidgets);
      final semantics = t.ensureSemantics();
      await t.pump();
      expect(
        t.getSemantics(find.bySemanticsLabel('Close')).getSemanticsData().label,
        'Close',
      );
      expect(
        t.getSize(find.byType(IconButton)).shortestSide,
        greaterThanOrEqualTo(44),
      );
      expect(t.takeException(), isNull);
      semantics.dispose();
    },
  );

  testWidgets(
    'learned actions compact after uses on desktop only; destination and rare actions never do',
    (t) async {
      Widget content() => Column(
        children: [
          QSiteAction(verb: QVerb.pinPath, repeated: true, onPressed: () {}),
          QSiteAction(
            verb: QVerb.saved,
            destination: true,
            repeated: true,
            onPressed: () {},
          ),
          QSiteAction(verb: QVerb.howToRead, onPressed: () {}),
        ],
      );
      await host(t, content());
      for (var i = 0; i < 3; i++) {
        await t.tap(find.text('Pin this path'));
        await t.pump();
      }
      expect(find.text('Pin this path'), findsNothing);
      expect(find.byTooltip('Pin this path'), findsOneWidget);
      expect(find.text('Saved'), findsOneWidget);
      expect(find.text('How to read this'), findsOneWidget);
      await host(t, content(), width: 390);
      expect(find.text('Pin this path'), findsOneWidget);
      for (var i = 0; i < 4; i++) {
        await t.tap(find.text('Pin this path'));
        await t.pump();
      }
      expect(find.text('Pin this path'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  test('every expressive plot has a safe rectangular data area', () {
    const library = QuantlayShapeLibrary();
    for (final shape in QPlotShape.values) {
      for (final size in [
        const Size(160, 96),
        const Size(336, 240),
        const Size(900, 320),
      ]) {
        final outer = Offset.zero & size;
        final inner = library
            .plotInsets(shape, size)
            .deflateRect(outer)
            .deflate(.01);
        final path = library.plotPath(shape, outer);
        for (final corner in [
          inner.topLeft,
          inner.topRight,
          inner.bottomLeft,
          inner.bottomRight,
        ]) {
          expect(path.contains(corner), isTrue, reason: '$shape $size $corner');
        }
      }
    }
  });

  testWidgets('shape budget falls back without clipping data or identity', (
    t,
  ) async {
    await host(
      t,
      const QShapeBudget(
        families: {},
        child: Column(
          children: [
            SizedBox(
              width: 336,
              child: QPlotFrame(
                shape: QPlotShape.arch,
                child: Text('Axis and tails'),
              ),
            ),
            QIdentityMark(label: 'Travis Kelce', initials: 'TK', role: 'TE'),
          ],
        ),
      ),
    );
    final plot = find.byType(QPlotFrame);
    expect(
      find.descendant(of: plot, matching: find.byType(ClipPath)),
      findsNothing,
    );
    expect(
      find.descendant(of: plot, matching: find.byType(ClipRRect)),
      findsNothing,
    );
    final padding = t.widget<Padding>(
      find.descendant(of: plot, matching: find.byType(Padding)).first,
    );
    expect(padding.padding, const EdgeInsets.all(16));
    final dynamic painter = t
        .widget<CustomPaint>(
          find.descendant(
            of: find.byType(QIdentityMark),
            matching: find.byType(CustomPaint),
          ),
        )
        .painter!;
    final Path path = painter.path;
    expect(
      path.contains(const Offset(7, 7)),
      isTrue,
    ); // inside a circle, outside a deeply lobed mask
    expect(t.takeException(), isNull);
  });

  testWidgets('identity is role-based and photos stay unmasked', (t) async {
    await host(
      t,
      const Row(
        children: [
          SizedBox(
            width: 100,
            height: 120,
            child: PlayerPortrait(
              name: 'Travis Kelce',
              teamCode: 'KC',
              position: 'TE',
            ),
          ),
          SizedBox(
            width: 100,
            height: 120,
            child: PlayerPortrait(
              name: 'Rashee Rice',
              teamCode: 'KC',
              position: 'WR',
            ),
          ),
        ],
      ),
    );
    final marks = t
        .widgetList<QIdentityMark>(find.byType(QIdentityMark))
        .toList();
    expect(marks.map((m) => m.role), ['TE', 'WR']);
    expect(
      const QuantlayShapeLibrary().identity(marks[0].role),
      isNot(const QuantlayShapeLibrary().identity(marks[1].role)),
    );
    expect(find.byType(ClipPath), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'shape morph is state-driven, settles, and reduced motion is immediate',
    (t) async {
      final active = ValueNotifier(false);
      addTearDown(active.dispose);
      Widget shape() => ValueListenableBuilder<bool>(
        valueListenable: active,
        builder: (_, v, _) => QStateShape(active: v, child: const Text('Ask')),
      );
      await host(t, shape(), reduced: false);
      await t.pumpAndSettle();
      expect(t.binding.transientCallbackCount, 0);
      final rect = t.getRect(find.byType(QStateShape));
      active.value = true;
      await t.pump();
      await t.pump(const Duration(milliseconds: 90));
      expect(t.binding.transientCallbackCount, greaterThan(0));
      expect(t.getRect(find.byType(QStateShape)), rect);
      await t.pumpAndSettle();
      expect(t.binding.transientCallbackCount, 0);
      await host(t, shape());
      active.value = false;
      await t.pumpAndSettle();
      expect(t.binding.transientCallbackCount, 0);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'typed mobile panels inherit measured tail while page uses its peek budget',
    (t) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      final scroll = const QuantlayScrollTheme(
        panelExpression: QScrollExpression.tail,
        compactPagePeek: 24,
      );
      final theme = QuantlayTheme.build(QuantlayColors.light, scroll: scroll);
      late BuildContext context;
      await host(
        t,
        Builder(
          builder: (c) {
            context = c;
            return SizedBox(
              height: 200,
              child: QScrollPolicy(
                kind: QScrollKind.panel,
                child: SingleChildScrollView(
                  controller: controller,
                  child: const SizedBox(height: 800, child: Text('Panel')),
                ),
              ),
            );
          },
        ),
        width: 390,
        theme: theme,
        globalScroll: true,
      );
      await t.pumpAndSettle();
      expect(scrollPainter(t).expression, QScrollExpression.tail);
      expect(scrollPainter(t).remaining, 1);
      final pageBudget = QCompact.heroHeight(context);
      expect(pageBudget, lessThanOrEqualTo(QCompact.heroMax));
      controller.jumpTo(controller.position.maxScrollExtent);
      await t.pump();
      expect(scrollPainter(t).remaining, 0);
      expect(scrollPainter(t).sag, 0);
      expect(t.binding.transientCallbackCount, 0);
      await host(
        t,
        const SingleChildScrollView(child: SizedBox(height: 1500)),
        width: 390,
        theme: theme,
        globalScroll: true,
      );
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('measured-scroll-field')), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'overscroll stretches only the field, releases, and respects reduced motion',
    (t) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await host(
        t,
        SizedBox(
          height: 220,
          child: SingleChildScrollView(
            controller: controller,
            child: const SizedBox(height: 800, child: Text('Content')),
          ),
        ),
        globalScroll: true,
        reduced: false,
      );
      await t.pumpAndSettle();
      controller.jumpTo(controller.position.maxScrollExtent);
      await t.pump();
      final scrollContext = t
          .state<ScrollableState>(find.byType(Scrollable))
          .notificationContext!;
      OverscrollNotification(
        metrics: controller.position,
        context: scrollContext,
        overscroll: 60,
      ).dispatch(scrollContext);
      await t.pump();
      expect(scrollPainter(t).stretch, .5);
      expect(controller.offset, controller.position.maxScrollExtent);
      ScrollEndNotification(
        metrics: controller.position,
        context: scrollContext,
      ).dispatch(scrollContext);
      await t.pump();
      await t.pump(const Duration(milliseconds: 260));
      expect(scrollPainter(t).stretch, 0);
      await host(
        t,
        SizedBox(
          height: 220,
          child: SingleChildScrollView(
            controller: controller,
            child: const SizedBox(height: 800),
          ),
        ),
        globalScroll: true,
      );
      await t.pumpAndSettle();
      final next = t
          .state<ScrollableState>(find.byType(Scrollable))
          .notificationContext!;
      OverscrollNotification(
        metrics: controller.position,
        context: next,
        overscroll: 60,
      ).dispatch(next);
      await t.pump();
      expect(scrollPainter(t).stretch, 0);
      expect(t.takeException(), isNull);
    },
  );

  test('all scroll expressions paint both directions without mutating data geometry', () {
    for (final expression in QScrollExpression.values) {
      for (final axis in Axis.values) {
        for (final direction in TextDirection.values) {
          final recorder = ui.PictureRecorder();
          // A fresh picture per painter makes path clipping/restore errors visible.
          final actual = Canvas(recorder);
          QScrollFieldPainter(
            remaining: .5,
            stretch: 0,
            axis: axis,
            direction: direction,
            ink: QuantlayColors.light.onSurface,
            terminal: QuantlayColors.light.tertiary,
            expression: expression,
            chapters: const QScrollChapters(6, 2, 3),
          ).paint(actual, const Size(300, 28));
          expect(actual.getSaveCount(), 1);
          recorder.endRecording().dispose();
        }
      }
    }
  });
}
