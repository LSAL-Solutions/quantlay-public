import 'package:flutter/material.dart';

import '../theme.dart';
import '../theme/tactile_raster_cache.dart';

/// One still, locally clipped finish. Reuse its rasterized material; selection
/// animates the surrounding shape, not the grain.
class TactileFinish extends StatelessWidget {
  const TactileFinish({super.key, this.media = false, this.pigment});
  final bool media;

  /// The team field underneath, when there is one. Only a pigmented field can
  /// take the dark theme's matte; a panel, a chip or navigation always gets the
  /// brush that ships, on either theme.
  final Color? pigment;

  @override
  Widget build(BuildContext context) {
    final tactile = context.qlTactile;
    final matte = pigment != null && tactile.finish == QuantlayFinish.matte;
    final palette = matte
        ? tactile.matteFor(pigment!)
        : tactile.withFinish(QuantlayFinish.trowel);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: _TactileSurface(
          palette: palette,
          scale: media ? QuantlayTactile.mediaStrength : 1,
          pixelRatio: MediaQuery.devicePixelRatioOf(context),
          viewport: MediaQuery.sizeOf(context),
        ),
      ),
    );
  }
}

class _TactileSurface extends LeafRenderObjectWidget {
  const _TactileSurface({
    required this.palette,
    required this.scale,
    required this.pixelRatio,
    required this.viewport,
  });
  final QuantlayTactile palette;
  final double scale, pixelRatio;
  final Size viewport;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderTactile(
    palette: palette,
    scale: scale,
    pixelRatio: pixelRatio,
    viewport: viewport,
  );
  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderTactile object,
  ) {
    object.update(palette, scale, pixelRatio, viewport);
  }
}

/// Scroll views can record offscreen children before the engine clips their
/// display lists. Don't perform a synchronous raster readback for those
/// children. Participating in the parent's paint traversal admits the surface
/// when scrolling brings it into view, without changing layout or its art.
class _RenderTactile extends RenderBox {
  _RenderTactile({
    required this.palette,
    required this.scale,
    required this.pixelRatio,
    required this.viewport,
  });
  QuantlayTactile palette;
  double scale, pixelRatio;
  Size viewport;

  void update(
    QuantlayTactile next,
    double strength,
    double density,
    Size view,
  ) {
    if (palette.light == next.light &&
        palette.shade == next.shade &&
        palette.finish == next.finish &&
        scale == strength &&
        pixelRatio == density &&
        viewport == view) {
      return;
    }
    palette = next;
    scale = strength;
    pixelRatio = density;
    viewport = view;
    markNeedsPaint();
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;
  @override
  void performLayout() {
    size = computeDryLayout(constraints);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final bounds = MatrixUtils.transformRect(
      getTransformTo(null),
      Offset.zero & size,
    );
    // Small navigation marks cost less to paint than to allocate an image for.
    final reusable =
        size.width * size.height >= 4096 &&
        bounds.overlaps(Offset.zero & viewport);
    context.canvas.save();
    context.canvas.translate(offset.dx, offset.dy);
    TactileRasterCache.shared.paint(
      context.canvas,
      size,
      palette,
      pixelRatio: pixelRatio,
      scale: scale,
      rasterize: reusable,
    );
    context.canvas.restore();
  }
}

/// Native segmented-button behavior with the same still selected finish as
/// chips. Flutter paints segment fills separately from its outer themed border.
class TactileSegmentedButton<T> extends StatelessWidget {
  const TactileSegmentedButton({
    super.key,
    required this.segments,
    required this.selected,
    this.onSelectionChanged,
    this.showSelectedIcon = true,
    this.style,
    this.emptySelectionAllowed = false,
  });
  final List<ButtonSegment<T>> segments;
  final bool showSelectedIcon, emptySelectionAllowed;
  final Set<T> selected;
  final ValueChanged<Set<T>>? onSelectionChanged;
  /// Overrides for one placement (a quieter size beside a heading); the
  /// finish follows whatever size results.
  final ButtonStyle? style;
  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      foregroundPainter: _SegmentFinish(
        segments
            .map(
              (s) =>
                  onSelectionChanged != null &&
                  s.enabled &&
                  selected.contains(s.value),
            )
            .toList(),
        context.qlTactile,
        context.qlActions.selector,
        Directionality.of(context),
      ),
      child: SegmentedButton<T>(
        segments: segments,
        selected: selected,
        onSelectionChanged: onSelectionChanged,
        showSelectedIcon: showSelectedIcon,
        emptySelectionAllowed: emptySelectionAllowed,
        style: style,
      ),
    ),
  );
}

class _SegmentFinish extends CustomPainter {
  const _SegmentFinish(this.selected, this.palette, this.shape, this.direction);
  final List<bool> selected;
  final QuantlayTactile palette;
  final OutlinedBorder shape;
  final TextDirection direction;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || selected.isEmpty) return;
    canvas.save();
    canvas.clipPath(
      shape.getOuterPath(Offset.zero & size, textDirection: direction),
    );
    final width = size.width / selected.length;
    for (var i = 0; i < selected.length; i++) {
      if (!selected[i]) continue;
      final x =
          (direction == TextDirection.ltr ? i : selected.length - 1 - i) *
          width;
      canvas.save();
      canvas.translate(x, 0);
      canvas.clipRect(Rect.fromLTWH(0, 0, width, size.height));
      paintQuantlayControlFinish(
        canvas,
        Size(width, size.height),
        palette,
        scale: QuantlayTactile.selectionStrength,
      );
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SegmentFinish old) =>
      old.palette != palette ||
      old.shape != shape ||
      old.direction != direction ||
      old.selected.toString() != selected.toString();
}
