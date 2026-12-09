import 'package:flutter/material.dart';

/// One scale for layout, distinct from chart geometry and hit-target sizes.
enum QSpace { hair, tight, snug, base, roomy, section, band, chapter }

@immutable
class QuantlaySpacing extends ThemeExtension<QuantlaySpacing> {
  const QuantlaySpacing({this.unit = 4, this.compact = false, this.card});
  final double unit;
  final bool compact;

  /// A card's padding where a layout sets its own: the phone's, all round,
  /// as its hero cards have it (QCompactControlTheme). None keeps the
  /// specimen below.
  final EdgeInsets? card;
  static const _steps = [1, 2, 3, 4, 6, 10, 14, 24];

  double horizontal(QSpace step) => unit * _steps[step.index];

  /// Compact steps down vertically once. Widths, type and hit areas stay put.
  double vertical(QSpace step) =>
      unit * _steps[compact && step.index > 0 ? step.index - 1 : step.index];

  /// Grid edges are shared by navigation, titles and page sections. They do
  /// not compress with density; only vertical sibling gaps do.
  double pageMargin(double width) => horizontal(
    width < 760
        ? QSpace.base
        : width < 1000
        ? QSpace.roomy
        : QSpace.section,
  );
  double gridGutter(double width) => width < 760
      ? horizontal(QSpace.base)
      : width < 1000
      ? unit * 5
      : horizontal(QSpace.roomy);
  int gridColumns(double width) => width < 760
      ? 4
      : width < 1000
      ? 8
      : 12;
  static const contentMaxWidth = 1280.0;

  // Component footprints are named separately from the eight sibling gaps.
  // These are the explicit inset specimens in the layout specification.
  EdgeInsets get railPadding => EdgeInsets.symmetric(
    horizontal: unit * 4.5,
    vertical: vertical(QSpace.base),
  );
  EdgeInsets get sectionPadding => EdgeInsets.symmetric(
    horizontal: horizontal(QSpace.roomy),
    vertical: compact ? horizontal(QSpace.base) : unit * 5,
  );
  EdgeInsets get heroPadding => EdgeInsets.symmetric(
    horizontal: unit * 8,
    vertical: compact ? horizontal(QSpace.roomy) : unit * 7,
  );
  EdgeInsets get sheetPadding => EdgeInsets.all(horizontal(QSpace.roomy));

  EdgeInsets get cardPadding =>
      card ??
      EdgeInsets.symmetric(
        horizontal: horizontal(QSpace.roomy),
        vertical: vertical(QSpace.base),
      );
  EdgeInsets get controlPadding => EdgeInsets.symmetric(
    horizontal: horizontal(QSpace.base),
    vertical: vertical(QSpace.snug),
  );
  EdgeInsets get selectorPadding => EdgeInsets.symmetric(
    horizontal: horizontal(QSpace.snug),
    vertical: vertical(QSpace.tight),
  );
  EdgeInsets get chipPadding => EdgeInsets.symmetric(
    horizontal: horizontal(QSpace.tight),
    vertical: vertical(QSpace.tight),
  );

  /// Non-interactive status badges use the smallest vertical inset; the
  /// surrounding control remains responsible for its accessible hit target.
  EdgeInsets get badgePadding => EdgeInsets.symmetric(
    horizontal: horizontal(QSpace.tight),
    vertical: vertical(QSpace.hair),
  );

  @override
  QuantlaySpacing copyWith({double? unit, bool? compact, EdgeInsets? card}) =>
      QuantlaySpacing(
        unit: unit ?? this.unit,
        compact: compact ?? this.compact,
        card: card ?? this.card,
      );

  @override
  QuantlaySpacing lerp(covariant QuantlaySpacing? other, double t) =>
      other == null
      ? this
      : QuantlaySpacing(
          unit: unit + (other.unit - unit) * t,
          compact: t < .5 ? compact : other.compact,
          card: t < .5 ? card : other.card,
        );

  static QuantlaySpacing of(BuildContext context) =>
      Theme.of(context).extension<QuantlaySpacing>() ?? const QuantlaySpacing();
}
