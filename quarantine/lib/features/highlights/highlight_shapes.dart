import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// The expressive frames around the three preview charts.
///
/// These are this product's reading of arch, slanted and clamshell, not
/// geometry quoted from Material. Each one reports the [safeInset] its curves
/// consume, so a chart drawn inside that inset keeps every mark visible while
/// the frame morphs.
enum HighlightFrame { arch, slanted, clamshell }

/// The frame for [shape], opened by [expression] from its resting form to its
/// emphasised one.
OutlinedBorder highlightFrame(
  HighlightFrame shape, {
  double expression = 0,
  BorderSide side = BorderSide.none,
}) => switch (shape) {
  HighlightFrame.arch => ArchBorder(side: side, expression: expression),
  HighlightFrame.slanted => SlantedBorder(side: side, expression: expression),
  HighlightFrame.clamshell => ClamshellBorder(
    side: side,
    expression: expression,
  ),
};

/// Inset a chart by this much to stay clear of [shape]'s curves.
EdgeInsets highlightSafeInset(
  HighlightFrame shape,
  Size size,
) => switch (shape) {
  // Inscribed rectangles fit BOTH settled outlines, including hover expansion.
  HighlightFrame.arch => EdgeInsets.fromLTRB(
    size.width * .15,
    60,
    size.width * .15,
    26,
  ),
  HighlightFrame.slanted => EdgeInsets.fromLTRB(
    size.width * .18,
    40,
    size.width * .18,
    42,
  ),
  HighlightFrame.clamshell => EdgeInsets.fromLTRB(
    size.width * .15,
    48,
    size.width * .15,
    58,
  ),
};

/// A flat base with a semicircular top.
class ArchBorder extends OutlinedBorder {
  const ArchBorder({super.side, this.expression = 0});

  /// 0 holds the resting arch, 1 opens it to its full semicircle.
  final double expression;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.strokeInset);

  @override
  ArchBorder copyWith({BorderSide? side, double? expression}) => ArchBorder(
    side: side ?? this.side,
    expression: expression ?? this.expression,
  );

  @override
  ArchBorder scale(double t) =>
      ArchBorder(side: side.scale(t), expression: expression);

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is ArchBorder
      ? ArchBorder(
          side: BorderSide.lerp(a.side, side, t),
          expression: lerpDouble(a.expression, expression, t)!,
        )
      : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) => b is ArchBorder
      ? ArchBorder(
          side: BorderSide.lerp(side, b.side, t),
          expression: lerpDouble(expression, b.expression, t)!,
        )
      : super.lerpTo(b, t);

  RRect _rrect(Rect rect) {
    final crown = Radius.circular(
      rect.width / 2 * (.62 + .38 * expression.clamp(0, 1)),
    );
    final base = Radius.circular(12 + 6 * expression.clamp(0, 1));
    return RRect.fromRectAndCorners(
      rect,
      topLeft: crown,
      topRight: crown,
      bottomLeft: base,
      bottomRight: base,
    );
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_rrect(rect));

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_rrect(rect.deflate(side.strokeInset)));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none) return;
    canvas.drawRRect(_rrect(rect.deflate(side.strokeInset)), side.toPaint());
  }
}

/// Two opposite corners opened wide, the other two held tight, so the frame
/// reads as leaning. The same asymmetry the current matchup card uses.
class SlantedBorder extends OutlinedBorder {
  const SlantedBorder({super.side, this.expression = 0});
  final double expression;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.strokeInset);

  @override
  SlantedBorder copyWith({BorderSide? side, double? expression}) =>
      SlantedBorder(
        side: side ?? this.side,
        expression: expression ?? this.expression,
      );

  @override
  SlantedBorder scale(double t) =>
      SlantedBorder(side: side.scale(t), expression: expression);

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is SlantedBorder
      ? SlantedBorder(
          side: BorderSide.lerp(a.side, side, t),
          expression: lerpDouble(a.expression, expression, t)!,
        )
      : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) => b is SlantedBorder
      ? SlantedBorder(
          side: BorderSide.lerp(side, b.side, t),
          expression: lerpDouble(expression, b.expression, t)!,
        )
      : super.lerpTo(b, t);

  RRect _rrect(Rect rect) {
    final short = rect.shortestSide;
    final open = Radius.circular(short * (.52 + .2 * expression.clamp(0, 1)));
    const tight = Radius.circular(8);
    return RRect.fromRectAndCorners(
      rect,
      topLeft: open,
      bottomRight: open,
      topRight: tight,
      bottomLeft: tight,
    );
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_rrect(rect));

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_rrect(rect.deflate(side.strokeInset)));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none) return;
    canvas.drawRRect(_rrect(rect.deflate(side.strokeInset)), side.toPaint());
  }
}

/// A rounded crown over a shallow concave base: the shell profile.
class ClamshellBorder extends OutlinedBorder {
  const ClamshellBorder({super.side, this.expression = 0});
  final double expression;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.strokeInset);

  @override
  ClamshellBorder copyWith({BorderSide? side, double? expression}) =>
      ClamshellBorder(
        side: side ?? this.side,
        expression: expression ?? this.expression,
      );

  @override
  ClamshellBorder scale(double t) =>
      ClamshellBorder(side: side.scale(t), expression: expression);

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is ClamshellBorder
      ? ClamshellBorder(
          side: BorderSide.lerp(a.side, side, t),
          expression: lerpDouble(a.expression, expression, t)!,
        )
      : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) => b is ClamshellBorder
      ? ClamshellBorder(
          side: BorderSide.lerp(side, b.side, t),
          expression: lerpDouble(expression, b.expression, t)!,
        )
      : super.lerpTo(b, t);

  Path _path(Rect rect) {
    final open = expression.clamp(0, 1);
    final crown = math.min(rect.width / 2, rect.height * (.72 + .2 * open));
    final notch = rect.height * (.16 + .07 * open);
    const foot = 18.0;
    return Path()
      ..moveTo(rect.left, rect.top + crown)
      // The crown, a wide arc across the top.
      ..quadraticBezierTo(rect.left, rect.top, rect.left + crown, rect.top)
      ..lineTo(rect.right - crown, rect.top)
      ..quadraticBezierTo(rect.right, rect.top, rect.right, rect.top + crown)
      ..lineTo(rect.right, rect.bottom - foot)
      ..quadraticBezierTo(
        rect.right,
        rect.bottom,
        rect.right - foot,
        rect.bottom,
      )
      // The shallow concave base.
      ..quadraticBezierTo(
        rect.center.dx,
        rect.bottom - notch * 2,
        rect.left + foot,
        rect.bottom,
      )
      ..quadraticBezierTo(rect.left, rect.bottom, rect.left, rect.bottom - foot)
      ..close();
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
