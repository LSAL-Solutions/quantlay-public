import 'dart:math' as math;

import 'package:flutter/material.dart';

enum QPlotShape { rectangle, arch, fan }

/// M3's expressive shapes for players, one per position group, so a mark
/// says who it is before its initials do (owner 2026-09-29: "rb and te have
/// the same shape"): the quarterback's flower, the backs' cookie, the
/// receivers' and defensive backs' clover, the tight end's soft pentagon,
/// the kicker's circle and the line's soft square.
enum QIdentityShape { cookie, clover, flower, pentagon, circle, square }

enum QShapeTransition { pillToArch, dotToSun, squareToCookie }

/// Expressive geometry has a role and a safe rectangle. Data never receives an
/// identity mask. Team panels use the ordinary shared radius scale instead.
@immutable
class QuantlayShapeLibrary extends ThemeExtension<QuantlayShapeLibrary> {
  const QuantlayShapeLibrary({
    this.padding = 16,
    this.radius = 12,
    this.maximumFamilies = 2,
    this.duration = const Duration(milliseconds: 180),
  }) : assert(maximumFamilies >= 0 && maximumFamilies <= 2);
  final double padding, radius;
  final int maximumFamilies;
  final Duration duration;
  QIdentityShape identity(String? role) => switch (role?.toUpperCase()) {
    'QB' => QIdentityShape.flower,
    'WR' || 'DB' || 'CB' || 'S' || 'SS' || 'FS' => QIdentityShape.clover,
    'TE' => QIdentityShape.pentagon,
    'K' || 'P' || 'LS' => QIdentityShape.circle,
    'OL' || 'T' || 'G' || 'C' || 'OT' || 'OG' || 'DL' || 'DT' || 'DE' ||
    'NT' => QIdentityShape.square,
    _ => QIdentityShape.cookie,
  };

  /// The shape's radius at angle [a], as a share of its box (0.5 reaches the
  /// edge); [depth] 0 flattens every shape to the circle.
  static double _radius(QIdentityShape shape, double a, double depth) {
    double lobed(int lobes, double amplitude, [double phase = 0]) =>
        .5 - depth * amplitude * (1 - math.cos(lobes * (a - phase)));
    return switch (shape) {
      QIdentityShape.cookie => lobed(8, .075),
      QIdentityShape.clover => lobed(4, .075),
      // Petals and points up, where the eye reads a shape first.
      QIdentityShape.flower => lobed(6, .11, -math.pi / 2),
      QIdentityShape.pentagon => lobed(5, .05, -math.pi / 2),
      QIdentityShape.circle => .5,
      QIdentityShape.square =>
        .5 +
            depth *
                (.5 /
                        math.pow(
                          math.pow(math.cos(a).abs(), 5) +
                              math.pow(math.sin(a).abs(), 5),
                          1 / 5,
                        ) -
                    .5),
    };
  }
  EdgeInsets plotInsets(QPlotShape shape, Size size) => switch (shape) {
    QPlotShape.rectangle => EdgeInsets.all(padding),
    // This rectangle lies wholly beneath the arch and inside the ellipse.
    QPlotShape.arch => EdgeInsets.fromLTRB(
      padding,
      math.max(padding, size.height * .5),
      padding,
      padding,
    ),
    QPlotShape.fan => EdgeInsets.symmetric(
      horizontal: size.width * .15 + padding,
      vertical: size.height * .15 + padding,
    ),
  };
  Path plotPath(QPlotShape shape, Rect r) => switch (shape) {
    QPlotShape.rectangle =>
      Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(radius))),
    QPlotShape.fan => Path()..addOval(r),
    QPlotShape.arch =>
      Path()
        ..moveTo(r.left, r.bottom)
        ..lineTo(r.left, r.center.dy)
        ..cubicTo(
          r.left,
          r.top - r.height / 6,
          r.right,
          r.top - r.height / 6,
          r.right,
          r.center.dy,
        )
        ..lineTo(r.right, r.bottom)
        ..close(),
  };
  Path identityPath(QIdentityShape shape, Rect rect, {double depth = 1}) {
    final path = Path();
    const steps = 96;
    for (var i = 0; i <= steps; i++) {
      final a = i * 2 * math.pi / steps;
      final radius = _radius(shape, a, depth);
      final p =
          rect.center +
          Offset(
            math.cos(a) * rect.width * radius,
            math.sin(a) * rect.height * radius,
          );
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    return path..close();
  }

  Path momentPath(QShapeTransition transition, Rect rect, double progress) {
    final t = progress.clamp(0.0, 1.0);
    if (transition == QShapeTransition.dotToSun) {
      return identityPath(QIdentityShape.cookie, rect, depth: t);
    }
    if (transition == QShapeTransition.squareToCookie) {
      // Smooth superellipse to the cookie's contour, no scale or translation.
      final p = Path();
      for (var i = 0; i <= 96; i++) {
        final a = i * 2 * math.pi / 96, c = math.cos(a), s = math.sin(a);
        final square =
            .5 / math.pow(math.pow(c.abs(), 8) + math.pow(s.abs(), 8), 1 / 8);
        final cookie = .5 - .075 * (1 - math.cos(8 * a));
        final r = square + (cookie - square) * t;
        final point =
            rect.center + Offset(c * rect.width * r, s * rect.height * r);
        if (i == 0) {
          p.moveTo(point.dx, point.dy);
        } else {
          p.lineTo(point.dx, point.dy);
        }
      }
      return p..close();
    }
    // Fixed dimensions, with one top arch growing from a pill silhouette.
    final bottom = rect.height * .5 * (1 - t);
    return Path()
      ..moveTo(rect.left, rect.center.dy)
      ..cubicTo(
        rect.left,
        rect.top,
        rect.right,
        rect.top,
        rect.right,
        rect.center.dy,
      )
      ..lineTo(rect.right, rect.bottom - bottom)
      ..quadraticBezierTo(
        rect.right,
        rect.bottom,
        rect.right - bottom,
        rect.bottom,
      )
      ..lineTo(rect.left + bottom, rect.bottom)
      ..quadraticBezierTo(
        rect.left,
        rect.bottom,
        rect.left,
        rect.bottom - bottom,
      )
      ..close();
  }

  static QuantlayShapeLibrary of(BuildContext context) =>
      Theme.of(context).extension<QuantlayShapeLibrary>() ??
      const QuantlayShapeLibrary();
  @override
  QuantlayShapeLibrary copyWith({
    double? padding,
    double? radius,
    int? maximumFamilies,
    Duration? duration,
  }) => QuantlayShapeLibrary(
    padding: padding ?? this.padding,
    radius: radius ?? this.radius,
    maximumFamilies: maximumFamilies ?? this.maximumFamilies,
    duration: duration ?? this.duration,
  );
  @override
  QuantlayShapeLibrary lerp(covariant QuantlayShapeLibrary? other, double t) =>
      other == null
      ? this
      : copyWith(
          padding: padding + (other.padding - padding) * t,
          radius: radius + (other.radius - radius) * t,
          maximumFamilies: t < .5 ? maximumFamilies : other.maximumFamilies,
          duration: Duration(
            microseconds:
                (duration.inMicroseconds +
                        (other.duration.inMicroseconds -
                                duration.inMicroseconds) *
                            t)
                    .round(),
          ),
        );
}
