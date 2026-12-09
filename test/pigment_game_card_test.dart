import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/live/live_feed.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/pigment_game_card.dart';
import 'package:quantlay/widgets/pigment_game_row.dart';

import 'support/explorer_fixture.dart';

void main() {
  late ExplorerBundle bundle;
  setUpAll(() async {
    bundle = await leadBundle();
    for (final f in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(f.$1)..addFont(rootBundle.load(f.$2))).load();
    }
  });

  test('row pigments retain readable fallback ink through tonal variation', () {
    for (final code in QuantlayTeamPlasters.table.keys) {
      final pigment = GameCardPigment.forCode(code);
      final base = HSLColor.fromColor(pigment.field);
      for (final delta in [-.026, 0.0, .034]) {
        final surface = base
            .withLightness((base.lightness + delta).clamp(0, 1))
            .toColor();
        final a = surface.computeLuminance(),
            b = pigment.ink.computeLuminance();
        final ratio = (math.max(a, b) + .05) / (math.min(a, b) + .05);
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason: '$code, finish $delta',
        );
      }
    }
  });

  test('brush patterns vary by seed and remain stable on repaint', () async {
    Future<List<int>> finish(int seed) async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      const size = Size(160, 128);
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0xff18364e),
      );
      paintQuantlayTactile(
        canvas,
        size,
        QuantlayTactile.fromScheme(QuantlayColors.light),
        scale: QuantlayTactile.mediaStrength,
        seed: seed,
      );
      final picture = recorder.endRecording();
      final image = await picture.toImage(160, 128);
      final pixels = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!.buffer.asUint8List().toList();
      image.dispose();
      picture.dispose();
      return pixels;
    }

    final first = await finish(41);
    expect(await finish(41), equals(first));
    expect(await finish(92), isNot(equals(first)));
  });

  Widget host(
    Widget child, {
    double scale = 1,
    bool reduced = false,
    bool dark = false,
  }) => MaterialApp(
    theme: dark ? QuantlayTheme.dark : QuantlayTheme.light,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: reduced,
        textScaler: TextScaler.linear(scale),
      ),
      child: child!,
    ),
    home: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: child,
      ),
    ),
  );

  BrushedMatchupPainter painter(WidgetTester tester) =>
      tester
              .widget<CustomPaint>(
                find.byKey(ValueKey('pigment-field-${bundle.member.gameId}')),
              )
              .painter!
          as BrushedMatchupPainter;

  testWidgets(
    'hover, keyboard focus and press reveal saved paths without changing forecast',
    (tester) async {
      var opened = 0;
      await tester.pumpWidget(
        host(
          SizedBox(
            width: 320,
            child: PigmentGameCard(bundle: bundle, onOpen: () => opened++),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final before = painter(tester);
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: const Offset(700, 500));
      await gesture.moveTo(tester.getCenter(find.byType(PigmentGameCard)));
      await tester.pumpAndSettle();
      final revealed = painter(tester);
      expect(revealed.openness, 1);
      final field = tester.getRect(
        find.byKey(ValueKey('pigment-field-${bundle.member.gameId}')),
      );
      final (left, right) = BrushedMatchupPainter.panels(
        field.size,
        revealed.split,
        revealed.openness,
      );
      expect(
        tester.getCenter(
          find.byKey(ValueKey('pigment-lockup-${bundle.awayCode}')),
        ),
        field.topLeft + left.center,
      );
      expect(
        tester.getCenter(
          find.byKey(ValueKey('pigment-lockup-${bundle.homeCode}')),
        ),
        field.topLeft + right.center,
      );
      expect(identical(revealed.bundle.paths, before.bundle.paths), isTrue);
      expect(identical(revealed.split, before.split), isTrue);
      expect(opened, 0);
      expect(find.text('Explore game'), findsOneWidget);
      for (final pose in [0.0, .5, 1.0]) {
        final (away, home) = BrushedMatchupPainter.panels(
          const Size(320, 160),
          revealed.split,
          pose,
        );
        expect(
          away.width / home.width,
          closeTo(before.split.away / before.split.home, .000001),
        );
      }
      await gesture.moveTo(const Offset(700, 500));
      await tester.pumpAndSettle();
      expect(painter(tester).openness, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(painter(tester).openness, 1);
      expect(painter(tester).outline, isNotNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(opened, 1);
      final press = await tester.startGesture(
        tester.getCenter(find.byType(PigmentGameCard)),
      );
      await tester.pump(const Duration(milliseconds: 180));
      await tester.pump(const Duration(milliseconds: 180));
      expect(painter(tester).pressed, 1);
      expect(identical(painter(tester).split, before.split), isTrue);
      await press.up();
      await tester.pumpAndSettle();
      expect(opened, 2);
      await gesture.removePointer();
    },
  );

  testWidgets('live score updates never replace a saved forecast', (
    tester,
  ) async {
    LiveScore score(int home) => LiveScore.fromJson({
      'gameId': bundle.member.gameId,
      'season': bundle.season,
      'away': bundle.awayCode,
      'home': bundle.homeCode,
      'awayScore': 17,
      'homeScore': home,
      'phase': 'live',
      'status': 'Q3',
      'source': 'Test fixture',
      'url': 'https://quantlay.world',
      'updatedAt': '2026-09-19T12:00:00Z',
    });
    await tester.pumpWidget(
      host(
        SizedBox(
          width: 320,
          child: PigmentGameCard(
            bundle: bundle,
            score: score(13),
            onOpen: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final before = painter(tester);
    await tester.pumpWidget(
      host(
        SizedBox(
          width: 320,
          child: PigmentGameCard(
            bundle: bundle,
            score: score(20),
            onOpen: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Live · Q3 · 17–20'), findsOneWidget);
    expect(identical(painter(tester).split, before.split), isTrue);
    expect(painter(tester).bundle.snapshotKey, before.bundle.snapshotKey);
  });

  for (final (width, scale, dark) in [
    (1800.0, 1.0, false),
    (1280.0, 1.0, true),
    (834.0, 1.0, false),
    (390.0, 1.0, false),
    (320.0, 2.0, true),
  ]) {
    testWidgets(
      'row fits $width at text scale $scale; browsing does not select',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 1000);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final repository = testExplorerRepository();
        final members = await repository.catalog();
        final bundles = await Future.wait(
          members.map((m) => repository.load(m.gameId)),
        );
        var opened = 0;
        await tester.pumpWidget(
          host(
            PigmentGameRow(
              bundles: bundles,
              compact: width < 840,
              title: 'Saved games',
              onOpen: (_) => opened++,
            ),
            scale: scale,
            reduced: true,
            dark: dark,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip('Next games'));
        await tester.pumpAndSettle();
        expect(opened, 0);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('View all 16 games'));
        await tester.pumpAndSettle();
        expect(find.byType(PigmentGameCard), findsNWidgets(16));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('reduced motion reveals without a running animation', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        SizedBox(
          width: 320,
          child: PigmentGameCard(bundle: bundle, onOpen: () {}),
        ),
        reduced: true,
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.pump();
    expect(painter(tester).openness, 1);
    for (final tween in tester.widgetList<TweenAnimationBuilder<double>>(
      find.byType(TweenAnimationBuilder<double>),
    )) {
      expect(tween.duration, Duration.zero);
    }
  });
}
