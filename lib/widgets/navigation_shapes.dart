import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../model/navigation_destinations.dart';

/// Scales [path] so its own bounds exactly fill [rect]. A polar contour peaks
/// on the diagonals and a hexagon on two vertices, so without this the drawn
/// silhouette would be smaller than its declared size.
Path _fit(Path path, Rect rect) {
  final bounds = path.getBounds();
  if (bounds.isEmpty || rect.isEmpty) return path;
  final matrix = Matrix4.identity()
    ..translateByDouble(rect.left, rect.top, 0, 1)
    ..scaleByDouble(
      rect.width / bounds.width,
      rect.height / bounds.height,
      1,
      1,
    )
    ..translateByDouble(-bounds.left, -bounds.top, 0, 1);
  return path.transform(matrix.storage);
}

/// A soft four-lobed silhouette: broad, shallow valleys and rounded lobes.
///
/// The contour is the polar curve r(t) = 1 + amplitude * cos(4t - pi), mapped
/// onto the rect so the lobes reach the diagonals and the valleys fall on the
/// horizontal and vertical axes. That keeps it distinct from the rounded
/// square, whose extremes sit on those same axes.
class LobedBorder extends OutlinedBorder {
  const LobedBorder({super.side, this.amplitude = .16});

  /// Lobe depth as a fraction of the mean radius. Small values stay shallow.
  final double amplitude;

  static const _segments = 24;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.strokeInset);

  @override
  LobedBorder copyWith({BorderSide? side, double? amplitude}) => LobedBorder(
    side: side ?? this.side,
    amplitude: amplitude ?? this.amplitude,
  );

  @override
  LobedBorder scale(double t) =>
      LobedBorder(side: side.scale(t), amplitude: amplitude);

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is LobedBorder
      ? LobedBorder(
          side: BorderSide.lerp(a.side, side, t),
          amplitude: lerpDouble(a.amplitude, amplitude, t)!,
        )
      : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) => b is LobedBorder
      ? LobedBorder(
          side: BorderSide.lerp(side, b.side, t),
          amplitude: lerpDouble(amplitude, b.amplitude, t)!,
        )
      : super.lerpTo(b, t);

  Offset _point(Rect rect, double t) {
    final radius = 1 + amplitude * math.cos(4 * t - math.pi);
    return rect.center.translate(
      rect.width / 2 * radius * math.cos(t) / (1 + amplitude),
      rect.height / 2 * radius * math.sin(t) / (1 + amplitude),
    );
  }

  Path _path(Rect rect) {
    final path = Path();
    if (rect.isEmpty) return path;
    const step = 2 * math.pi / _segments;
    // Cubic Hermite segments with central-difference tangents: a smooth
    // contour from few curves, so it stays crisp at any device pixel ratio.
    Offset tangent(double t) =>
        (_point(rect, t + step / 64) - _point(rect, t - step / 64)) /
        (step / 32);
    path.moveTo(_point(rect, 0).dx, _point(rect, 0).dy);
    for (var i = 0; i < _segments; i++) {
      final t0 = i * step, t1 = t0 + step;
      final p0 = _point(rect, t0), p1 = _point(rect, t1);
      final m0 = tangent(t0) * step, m1 = tangent(t1) * step;
      final c0 = p0 + m0 / 3, c1 = p1 - m1 / 3;
      path.cubicTo(c0.dx, c0.dy, c1.dx, c1.dy, p1.dx, p1.dy);
    }
    return _fit(path..close(), rect);
  }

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
}

/// A hexagon with gently rounded vertices, oriented with vertices left and
/// right so the silhouette is wider than it is tall.
class RoundedHexagonBorder extends OutlinedBorder {
  const RoundedHexagonBorder({super.side, this.cornerFraction = .16});

  /// Vertex rounding as a fraction of the shorter dimension.
  final double cornerFraction;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.strokeInset);

  @override
  RoundedHexagonBorder copyWith({BorderSide? side, double? cornerFraction}) =>
      RoundedHexagonBorder(
        side: side ?? this.side,
        cornerFraction: cornerFraction ?? this.cornerFraction,
      );

  @override
  RoundedHexagonBorder scale(double t) =>
      RoundedHexagonBorder(side: side.scale(t), cornerFraction: cornerFraction);

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is RoundedHexagonBorder
      ? RoundedHexagonBorder(
          side: BorderSide.lerp(a.side, side, t),
          cornerFraction: lerpDouble(a.cornerFraction, cornerFraction, t)!,
        )
      : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) => b is RoundedHexagonBorder
      ? RoundedHexagonBorder(
          side: BorderSide.lerp(side, b.side, t),
          cornerFraction: lerpDouble(cornerFraction, b.cornerFraction, t)!,
        )
      : super.lerpTo(b, t);

  Path _path(Rect rect) {
    final path = Path();
    if (rect.isEmpty) return path;
    final vertices = [
      for (var i = 0; i < 6; i++)
        rect.center.translate(
          rect.width / 2 * math.cos(i * math.pi / 3),
          rect.height / 2 * math.sin(i * math.pi / 3),
        ),
    ];
    final radius = math.min(rect.width, rect.height) * cornerFraction;
    for (var i = 0; i < vertices.length; i++) {
      final current = vertices[i];
      final previous = vertices[(i - 1 + vertices.length) % vertices.length];
      final next = vertices[(i + 1) % vertices.length];
      final toPrevious = previous - current, toNext = next - current;
      final inset = math.min(
        radius,
        math.min(toPrevious.distance, toNext.distance) / 2,
      );
      final start = current + toPrevious / toPrevious.distance * inset;
      final end = current + toNext / toNext.distance * inset;
      if (i == 0) {
        path.moveTo(start.dx, start.dy);
      } else {
        path.lineTo(start.dx, start.dy);
      }
      path.quadraticBezierTo(current.dx, current.dy, end.dx, end.dy);
    }
    return _fit(path..close(), rect);
  }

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
}

/// The What if mark: a tall diamond with soft tips and straight flanks.
/// Fill, outline, hover contour and clipping all use this same vector path.
class RoundedDiamondBorder extends OutlinedBorder {
  const RoundedDiamondBorder({super.side});

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.strokeInset);

  @override
  RoundedDiamondBorder copyWith({BorderSide? side}) =>
      RoundedDiamondBorder(side: side ?? this.side);

  @override
  RoundedDiamondBorder scale(double t) =>
      RoundedDiamondBorder(side: side.scale(t));

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is RoundedDiamondBorder
      ? RoundedDiamondBorder(side: BorderSide.lerp(a.side, side, t))
      : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) => b is RoundedDiamondBorder
      ? RoundedDiamondBorder(side: BorderSide.lerp(side, b.side, t))
      : super.lerpTo(b, t);

  Path _path(Rect rect) {
    if (rect.isEmpty) return Path();
    final path = Path()
      ..moveTo(.5, 0)
      ..cubicTo(.556, 0, .596, .02, .643, .07)
      ..lineTo(.955, .4)
      ..cubicTo(.985, .433, 1, .465, 1, .5)
      ..cubicTo(1, .535, .985, .567, .955, .6)
      ..lineTo(.643, .93)
      ..cubicTo(.596, .98, .556, 1, .5, 1)
      ..cubicTo(.444, 1, .404, .98, .357, .93)
      ..lineTo(.045, .6)
      ..cubicTo(.015, .567, 0, .535, 0, .5)
      ..cubicTo(0, .465, .015, .433, .045, .4)
      ..lineTo(.357, .07)
      ..cubicTo(.404, .02, .444, 0, .5, 0)
      ..close();
    return _fit(path, rect);
  }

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
}

/// The silhouette for one destination, as an [OutlinedBorder] so fill and
/// outline are the same contour in every state.
/// [scale] enlarges the absolute measures inside a silhouette — only the
/// rounded square has one — so a bigger copy of a shape is the same shape
/// rather than a squarer one. Every other outline here is proportional
/// already.
OutlinedBorder quantlayShapeBorder(
  QuantlayShape shape, {
  BorderSide? side,
  double scale = 1,
}) {
  final border = side ?? BorderSide.none;
  return switch (shape) {
    QuantlayShape.roundedSquare => RoundedRectangleBorder(
      side: border,
      borderRadius: BorderRadius.circular(10 * scale),
    ),
    QuantlayShape.capsule => StadiumBorder(side: border),
    QuantlayShape.circle => CircleBorder(side: border),
    QuantlayShape.lobed => LobedBorder(side: border),
    QuantlayShape.hexagon => RoundedHexagonBorder(side: border),
    QuantlayShape.roundedDiamond => RoundedDiamondBorder(side: border),
  };
}
