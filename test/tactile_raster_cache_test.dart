import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/theme/tactile_raster_cache.dart';
import 'package:quantlay/widgets/tactile_finish.dart';
import 'package:quantlay/theme.dart';

const palette = QuantlayTactile(
  light: Color(0xff687e85),
  shade: Color(0xff61757b),
);

void paint(
  TactileRasterCache cache, {
  Size size = const Size(64, 64),
  double dpr = 1,
  QuantlayTactile tones = palette,
  double scale = 1,
}) {
  final recorder = ui.PictureRecorder();
  cache.paint(Canvas(recorder), size, tones, pixelRatio: dpr, scale: scale);
  recorder.endRecording().dispose();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('equivalent material inputs reuse a raster; every changed input invalidates', () {
    final cache = TactileRasterCache();
    addTearDown(cache.clear);
    paint(cache);
    paint(cache, tones: palette.copyWith());
    expect(cache.length, 1);
    paint(cache, tones: palette.copyWith(light: Colors.red));
    paint(cache, tones: palette.copyWith(shade: Colors.blue));
    paint(cache, size: const Size(65, 64));
    paint(cache, dpr: 2);
    paint(cache, scale: .6);
    paint(cache, tones: palette.withFinish(QuantlayFinish.matte));
    expect(cache.length, 7);
  });

  test(
    'LRU stays bounded, disposes entries and can repaint after eviction',
    () {
      final cache = TactileRasterCache(
        maxBytes: 2 * 64 * 64 * 4,
        maxEntries: 2,
      );
      addTearDown(cache.clear);
      for (var i = 0; i < 10; i++) {
        paint(cache, scale: i / 10);
        expect(cache.length, lessThanOrEqualTo(2));
        expect(cache.byteSize, lessThanOrEqualTo(cache.maxBytes));
      }
      paint(cache, scale: 0);
      expect(cache.length, 2);
      cache.clear();
      expect(cache.byteSize, 0);
      expect(cache.length, 0);
      // An oversized panel paints through without blowing out the cache.
      paint(cache, size: const Size(512, 512));
      expect(cache.length, 0);
    },
  );

  testWidgets('offscreen material is admitted only when it scrolls into view', (
    tester,
  ) async {
    TactileRasterCache.shared.clear();
    addTearDown(TactileRasterCache.shared.clear);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 300);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        home: Scaffold(
          body: SingleChildScrollView(
            controller: scroll,
            child: const Column(
              children: [
                SizedBox(height: 800),
                SizedBox(
                  width: 180,
                  height: 120,
                  child: TactileFinish(media: true),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(TactileRasterCache.shared.length, 0);
    scroll.jumpTo(620);
    await tester.pump();
    expect(TactileRasterCache.shared.length, 1);
    expect(tester.takeException(), isNull);
  });

  for (final finish in QuantlayFinish.values) {
    for (final scale in [.4, 1.0]) {
      for (final dpr in [1.0, 2.0]) {
        test('cached $finish scale $scale preserves pixels at DPR $dpr', () async {
          final cache = TactileRasterCache();
          addTearDown(cache.clear);
          const size = Size(192, 120);
          final tones = palette.withFinish(finish);
          Future<List<int>> pixels(bool cached) async {
            final recorder = ui.PictureRecorder();
            final canvas = Canvas(recorder)..scale(dpr);
            canvas.drawRect(
              Offset.zero & size,
              Paint()..color = const Color(0xff33484b),
            );
            if (cached) {
              cache.paint(canvas, size, tones, pixelRatio: dpr, scale: scale);
            } else if (finish == QuantlayFinish.matte) {
              paintQuantlayMatte(canvas, size, tones, scale: scale);
            } else {
              paintQuantlayTactile(canvas, size, tones, scale: scale);
            }
            final picture = recorder.endRecording();
            final image = await picture.toImage(
              (size.width * dpr).ceil(),
              (size.height * dpr).ceil(),
            );
            final data = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            final result = data!.buffer.asUint8List().toList();
            image.dispose();
            picture.dispose();
            return result;
          }

          final original = await pixels(false), cached = await pixels(true);
          var largest = 0, total = 0;
          for (var i = 0; i < original.length; i++) {
            final delta = (original[i] - cached[i]).abs();
            if (delta > largest) largest = delta;
            total += delta;
          }
          // Rasterizing the translucent decoration introduces a premultiplied
          // 8-bit surface before source-over compositing. Repeated rounding in
          // overlapping passes can differ by up to three channel levels; keep
          // the mean below half a level (0.2% of the 8-bit range). Geometry,
          // painter inputs and density must remain identical.
          expect(largest, lessThanOrEqualTo(3));
          expect(total / original.length, lessThanOrEqualTo(.5));
        });
      }
    }
  }
}
