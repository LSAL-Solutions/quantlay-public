import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// Where a heading is in its collapse: at rest, shrinking with the scroll,
/// or pinned as the instrument.
enum QCollapsePhase { rest, scrolling, instrument }

/// One strip, three steps, one material. Only height, the scene's opacity
/// and which facts survive change; paper, ink and type stay identical.
@immutable
class QCollapseLayout {
  const QCollapseLayout({
    required this.progress,
    required this.sceneOpacity,
    required this.extent,
    required this.density,
    this.pinned = false,
  });

  /// 0 at rest, 1 as the pinned instrument.
  final double progress;

  /// True once the heading has left its card's top and holds beneath the
  /// chrome. At rest it still wears the card's top corners; pinned, it is a
  /// bar over the body and squares off.
  final bool pinned;

  QCollapseLayout copyWith({bool? pinned}) => QCollapseLayout(
    progress: progress,
    sceneOpacity: sceneOpacity,
    extent: extent,
    density: density,
    pinned: pinned ?? this.pinned,
  );

  /// The scene, and any fact that only says where you are, fades with this.
  final double sceneOpacity;

  /// The strip's height at this point of the collapse.
  final double extent;

  /// Controls on the strip compact with it.
  final VisualDensity density;

  /// The minimum height a pinning heading holds at this point: nothing at
  /// rest, the theme's instrument once pinned.
  double instrumentExtentAt(BuildContext context) =>
      QuantlayCollapse.of(context).instrumentExtent * progress;

  QCollapsePhase get phase => progress <= 0
      ? QCollapsePhase.rest
      : progress >= 1
      ? QCollapsePhase.instrument
      : QCollapsePhase.scrolling;
}

/// The collapse mechanics every heading inherits: how tall it is at rest,
/// how tall the pinned instrument is, and over how much scroll the scene
/// fades. A heading may start part-way in and finish the rest on scroll.
@immutable
class QuantlayCollapse extends ThemeExtension<QuantlayCollapse> {
  const QuantlayCollapse({
    this.restExtent = 84,
    this.instrumentExtent = 48,
    this.fadeStart = 120,
    this.fadeEnd = 200,
    this.instrumentDensity = VisualDensity.compact,
    this.headingStart = 2 / 3,
  }) : assert(instrumentExtent <= restExtent),
       assert(fadeEnd > fadeStart),
       assert(headingStart >= 0 && headingStart <= 1);
  final double restExtent, instrumentExtent, fadeStart, fadeEnd;
  final VisualDensity instrumentDensity;

  /// Where a card heading begins its collapse: phase two, part-way from the
  /// rest to the instrument, so it stands taller than the pinned bar and
  /// finishes the rest on scroll. The scene strip begins at rest.
  final double headingStart;

  /// The scroll over which the height drops from rest to the instrument.
  double get collapseDistance => restExtent - instrumentExtent;

  /// The layout for a heading that has scrolled [past] pixels beneath the
  /// viewport's top. [start] is where the heading begins: 0 at rest, or
  /// further in for a strip that never shows its full scene.
  QCollapseLayout layout(double past, {double start = 0}) {
    final progress = collapseDistance <= 0
        ? 1.0
        : (past / collapseDistance).clamp(0.0, 1.0);
    final at = progress < start ? start : progress;
    final fade = ((past - fadeStart) / (fadeEnd - fadeStart)).clamp(0.0, 1.0);
    return QCollapseLayout(
      progress: at,
      sceneOpacity: 1 - (fade < start ? start : fade),
      extent: lerpDouble(restExtent, instrumentExtent, at)!,
      density: VisualDensity.lerp(
        VisualDensity.standard,
        instrumentDensity,
        at,
      ),
    );
  }

  static QuantlayCollapse of(BuildContext context) =>
      Theme.of(context).extension<QuantlayCollapse>() ??
      const QuantlayCollapse();

  @override
  QuantlayCollapse copyWith({
    double? restExtent,
    double? instrumentExtent,
    double? fadeStart,
    double? fadeEnd,
    VisualDensity? instrumentDensity,
    double? headingStart,
  }) => QuantlayCollapse(
    restExtent: restExtent ?? this.restExtent,
    instrumentExtent: instrumentExtent ?? this.instrumentExtent,
    fadeStart: fadeStart ?? this.fadeStart,
    fadeEnd: fadeEnd ?? this.fadeEnd,
    instrumentDensity: instrumentDensity ?? this.instrumentDensity,
    headingStart: headingStart ?? this.headingStart,
  );

  @override
  QuantlayCollapse lerp(covariant QuantlayCollapse? other, double t) =>
      other == null
      ? this
      : QuantlayCollapse(
          restExtent: lerpDouble(restExtent, other.restExtent, t)!,
          instrumentExtent: lerpDouble(
            instrumentExtent,
            other.instrumentExtent,
            t,
          )!,
          fadeStart: lerpDouble(fadeStart, other.fadeStart, t)!,
          fadeEnd: lerpDouble(fadeEnd, other.fadeEnd, t)!,
          instrumentDensity: VisualDensity.lerp(
            instrumentDensity,
            other.instrumentDensity,
            t,
          ),
          headingStart: lerpDouble(headingStart, other.headingStart, t)!,
        );
}

extension QuantlayCollapseContext on BuildContext {
  QuantlayCollapse get qlCollapse => QuantlayCollapse.of(this);
}
