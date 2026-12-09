import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// A rounded surface that leans: the slanted shape from Material's expressive
/// shape family, read for this product.
///
/// The outline is an ordinary rounded rectangle sheared horizontally about its
/// own centre, so the top edge sits a little to one side of the bottom one and
/// the ends become slanted rather than upright. The lean is stated as a
/// fraction of the shorter side, so a shallow bar and a square card lean by
/// the same visible amount.
///
/// It is a shape, not a signal. Nothing about the lean encodes state,
/// certainty or direction, and the marks inside a surface wearing it stay on
/// the upright axis.
@immutable
class SlantBorder extends OutlinedBorder {
  const SlantBorder({
    super.side,
    this.radius = 12,
    this.slant = .34,
    this.clockwise = true,
  });

  /// Corner radius before the shear. Corners stay circular through it, which
  /// is what keeps the form a leaning square rather than a parallelogram.
  final double radius;

  /// The lean, as a fraction of the shorter side. Reading it from the short
  /// side keeps a wide bar and a square card leaning by the same visible
  /// amount instead of the bar looking upright.
  final double slant;

  /// Whether the top edge leans towards the trailing side.
  final bool clockwise;

  double _shift(Rect rect) => rect.shortestSide * slant / 2;

  Path _path(Rect rect) {
    // Shear about the centre so the surface keeps its place: the top edge
    // moves one way and the bottom the other by the same amount.
    final shift = _shift(rect) * (clockwise ? 1 : -1);
    // A centred shear: x' = x + k(y - cy), y' = y.
    final k = -2 * shift / rect.height;
    final matrix = Matrix4.identity()
      ..setEntry(0, 1, k)
      ..setEntry(0, 3, -k * rect.center.dy);
    // A shear moves the top and bottom edges apart horizontally, so the body
    // is narrowed by that much first: the leaning ends then stay inside the
    // room the surface was given and nothing is clipped away.
    final body = Rect.fromLTRB(
      rect.left + shift.abs(),
      rect.top,
      rect.right - shift.abs(),
      rect.bottom,
    );
    final corner = Radius.circular(
      radius.clamp(0, body.shortestSide / 2).toDouble(),
    );
    final upright = Path()..addRRect(RRect.fromRectAndRadius(body, corner));
    // Path.transform RETURNS a new path; it does not mutate in place, so a
    // cascade here would discard the lean and ship an upright shape that
    // still looks deliberate.
    return upright.transform(matrix.storage);
  }

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.strokeInset);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      _path(rect.deflate(side.strokeInset));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none) return;
    canvas.drawPath(_path(rect.deflate(side.strokeInset)), side.toPaint());
  }

  @override
  SlantBorder copyWith({
    BorderSide? side,
    double? radius,
    double? slant,
    bool? clockwise,
  }) => SlantBorder(
    side: side ?? this.side,
    radius: radius ?? this.radius,
    slant: slant ?? this.slant,
    clockwise: clockwise ?? this.clockwise,
  );

  @override
  SlantBorder scale(double t) => SlantBorder(
    side: side.scale(t),
    radius: radius * t,
    slant: slant,
    clockwise: clockwise,
  );

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is SlantBorder
      ? SlantBorder(
          side: BorderSide.lerp(a.side, side, t),
          radius: lerpDouble(a.radius, radius, t)!,
          slant: lerpDouble(a.slant, slant, t)!,
          clockwise: t < .5 ? a.clockwise : clockwise,
        )
      : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) => b is SlantBorder
      ? SlantBorder(
          side: BorderSide.lerp(side, b.side, t),
          radius: lerpDouble(radius, b.radius, t)!,
          slant: lerpDouble(slant, b.slant, t)!,
          clockwise: t < .5 ? clockwise : b.clockwise,
        )
      : super.lerpTo(b, t);

  /// The room the lean consumes at each end, so content inside stays clear of
  /// the slanted edges.
  EdgeInsets insetFor(Size size) =>
      EdgeInsets.symmetric(horizontal: size.shortestSide * slant / 2 + 4);

  /// How far in from the sides the leaning ends reach at their furthest: the
  /// top edge starts this far in on one side and the bottom edge ends this
  /// far in on the other. Anything that has to stay whole across the
  /// surface's full height, such as a line of text, sits inside it;
  /// [insetFor] is the looser room a row of controls can take, since the
  /// ends only clip the corners of their cells.
  double reachFor(Size size) => size.shortestSide * slant;

  @override
  bool operator ==(Object other) =>
      other is SlantBorder &&
      other.side == side &&
      other.radius == radius &&
      other.slant == slant &&
      other.clockwise == clockwise;

  @override
  int get hashCode => Object.hash(side, radius, slant, clockwise);
}
