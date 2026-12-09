import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// Responsive navigation geometry. Colour and typography remain site roles.
/// The tail goes first, then inactive labels; the destination marks survive.
@immutable
class QuantlayNavigationLayout
    extends ThemeExtension<QuantlayNavigationLayout> {
  const QuantlayNavigationLayout({
    this.tailFrom = 900,
    this.allLabelsFrom = 760,
    this.smallMarksBelow = 600,
    this.markExtent = 28,
    this.smallMarkExtent = 22,
    this.trayMarkExtent = 40,
    this.targetExtent = 44,
    this.labelGap = 4,
  });

  final double tailFrom, allLabelsFrom, smallMarksBelow;
  final double markExtent, smallMarkExtent, trayMarkExtent;
  final double targetExtent, labelGap;

  static QuantlayNavigationLayout of(BuildContext context) =>
      Theme.of(context).extension<QuantlayNavigationLayout>() ??
      const QuantlayNavigationLayout();

  @override
  QuantlayNavigationLayout copyWith({
    double? tailFrom,
    double? allLabelsFrom,
    double? smallMarksBelow,
    double? markExtent,
    double? smallMarkExtent,
    double? trayMarkExtent,
    double? targetExtent,
    double? labelGap,
  }) => QuantlayNavigationLayout(
    tailFrom: tailFrom ?? this.tailFrom,
    allLabelsFrom: allLabelsFrom ?? this.allLabelsFrom,
    smallMarksBelow: smallMarksBelow ?? this.smallMarksBelow,
    markExtent: markExtent ?? this.markExtent,
    smallMarkExtent: smallMarkExtent ?? this.smallMarkExtent,
    trayMarkExtent: trayMarkExtent ?? this.trayMarkExtent,
    targetExtent: targetExtent ?? this.targetExtent,
    labelGap: labelGap ?? this.labelGap,
  );

  @override
  QuantlayNavigationLayout lerp(
    covariant QuantlayNavigationLayout? other,
    double t,
  ) => other == null
      ? this
      : QuantlayNavigationLayout(
          tailFrom: lerpDouble(tailFrom, other.tailFrom, t)!,
          allLabelsFrom: lerpDouble(allLabelsFrom, other.allLabelsFrom, t)!,
          smallMarksBelow: lerpDouble(
            smallMarksBelow,
            other.smallMarksBelow,
            t,
          )!,
          markExtent: lerpDouble(markExtent, other.markExtent, t)!,
          smallMarkExtent: lerpDouble(
            smallMarkExtent,
            other.smallMarkExtent,
            t,
          )!,
          trayMarkExtent: lerpDouble(trayMarkExtent, other.trayMarkExtent, t)!,
          targetExtent: lerpDouble(targetExtent, other.targetExtent, t)!,
          labelGap: lerpDouble(labelGap, other.labelGap, t)!,
        );
}
