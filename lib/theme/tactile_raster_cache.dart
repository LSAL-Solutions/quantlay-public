import 'dart:ui' as ui;

import '../platform/quantlay_config.dart';

import 'package:flutter/material.dart';

import '../platform/performance_trace.dart';
import 'quantlay_tactile.dart';

typedef _MaterialKey = ({
  Size size,
  double pixelRatio,
  Color light,
  Color shade,
  QuantlayFinish finish,
  double scale,
});

/// A display-list boundary alone still replays every blur when CanvasKit
/// presents a frame. Bake this *unchanging decoration* once at the actual DPR.
/// Content, contours and clipping remain live outside this cache.
///
/// Keys include all painter inputs. Theme, palette, layout or display
/// density changes cannot reuse an old surface. The LRU owns image handles and
/// bounds their estimated RGBA storage; exceptionally large panels paint live.
class TactileRasterCache {
  TactileRasterCache({this.maxBytes = 64 * 1024 * 1024, this.maxEntries = 64});
  static final shared = TactileRasterCache();
  // Audit-only A/B switch. Normal builds keep caching enabled.
  static const enabled = QuantlayConfig.cacheMaterials;
  final int maxBytes, maxEntries;
  final _images = <_MaterialKey, ui.Image>{};
  int _bytes = 0;
  int get byteSize => _bytes;
  int get length => _images.length;

  void paint(
    Canvas canvas,
    Size size,
    QuantlayTactile palette, {
    required double pixelRatio,
    required double scale,
    bool rasterize = true,
  }) {
    if (size.isEmpty || !size.isFinite) return;
    if (!enabled || !rasterize || !pixelRatio.isFinite || pixelRatio <= 0) {
      _paintOriginal(canvas, size, palette, scale);
      return;
    }
    final width = (size.width * pixelRatio).ceil();
    final height = (size.height * pixelRatio).ceil();
    final bytes = width * height * 4;
    if (bytes > maxBytes || maxEntries <= 0) {
      _paintOriginal(canvas, size, palette, scale);
      return;
    }
    final key = (
      size: size,
      pixelRatio: pixelRatio,
      light: palette.light,
      shade: palette.shade,
      finish: palette.finish,
      scale: scale,
    );
    var image = _images.remove(key);
    if (image == null) {
      image = traceSync<ui.Image>('material.rasterize', () {
        final recorder = ui.PictureRecorder();
        final surface = Canvas(recorder)..scale(pixelRatio);
        _paintOriginal(surface, size, palette, scale);
        final picture = recorder.endRecording();
        try {
          return picture.toImageSync(width, height);
        } finally {
          picture.dispose();
        }
      }, bytes: bytes);
      while (_images.isNotEmpty &&
          (_bytes + bytes > maxBytes || _images.length >= maxEntries)) {
        final oldest = _images.remove(_images.keys.first)!;
        _bytes -= oldest.width * oldest.height * 4;
        oldest.dispose();
      }
      _bytes += bytes;
    }
    _images[key] = image;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(1 / pixelRatio);
    canvas.drawImage(image, Offset.zero, Paint());
    canvas.restore();
  }

  static void _paintOriginal(
    Canvas canvas,
    Size size,
    QuantlayTactile palette,
    double scale,
  ) {
    if (palette.finish == QuantlayFinish.matte) {
      paintQuantlayMatte(canvas, size, palette, scale: scale);
    } else {
      paintQuantlayTactile(canvas, size, palette, scale: scale);
    }
  }

  void clear() {
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
    _bytes = 0;
  }
}
