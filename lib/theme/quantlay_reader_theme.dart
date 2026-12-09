import 'package:flutter/material.dart';

/// Shared geometry for compact evidence readers and secondary section controls.
/// Colour, typography and spacing come from the existing product tokens.
@immutable
class QuantlayReaderTheme extends ThemeExtension<QuantlayReaderTheme> {
  const QuantlayReaderTheme({
    this.sheetWidth = 520,
    this.dossierWidth = 380,
    this.accountRailWidth = 208,
    this.expandedWidth = 1200,
    this.leadingCorner = 28,
    this.scrimOpacity = .32,
    this.tabHeight = 48,
    this.tabGap = 26,
    this.tabRule = 2,
    this.tabLift = 3,
    this.tabLabelSize = 16,
    this.tabLabelMinSize = 14,
  });
  final double sheetWidth,
      dossierWidth,
      accountRailWidth,
      expandedWidth,
      leadingCorner,
      scrimOpacity;
  final double tabHeight, tabGap, tabRule;

  /// How far the selected tab's rule stands above the section rule, and the
  /// break it leaves in that rule on each side (owner 2026-10-15: the two
  /// lines "seem redundant … merge them together where the selected portion
  /// is elevated and breaks the line").
  final double tabLift;

  /// The section tabs' label size (owner 2026-10-15: "make these a bit bigger
  /// they get lost in the shuffle and center it"): M3's title-medium size
  /// where the row fits the width at it; a narrower row takes the largest
  /// size that fits, down to [tabLabelMinSize] (the label role's own), and
  /// only then scrolls.
  final double tabLabelSize, tabLabelMinSize;

  static QuantlayReaderTheme of(BuildContext context) =>
      Theme.of(context).extension<QuantlayReaderTheme>() ??
      const QuantlayReaderTheme();

  @override
  QuantlayReaderTheme copyWith({
    double? sheetWidth,
    double? dossierWidth,
    double? accountRailWidth,
    double? expandedWidth,
    double? leadingCorner,
    double? scrimOpacity,
    double? tabHeight,
    double? tabGap,
    double? tabRule,
    double? tabLift,
    double? tabLabelSize,
    double? tabLabelMinSize,
  }) => QuantlayReaderTheme(
    sheetWidth: sheetWidth ?? this.sheetWidth,
    dossierWidth: dossierWidth ?? this.dossierWidth,
    accountRailWidth: accountRailWidth ?? this.accountRailWidth,
    expandedWidth: expandedWidth ?? this.expandedWidth,
    leadingCorner: leadingCorner ?? this.leadingCorner,
    scrimOpacity: scrimOpacity ?? this.scrimOpacity,
    tabHeight: tabHeight ?? this.tabHeight,
    tabGap: tabGap ?? this.tabGap,
    tabRule: tabRule ?? this.tabRule,
    tabLift: tabLift ?? this.tabLift,
    tabLabelSize: tabLabelSize ?? this.tabLabelSize,
    tabLabelMinSize: tabLabelMinSize ?? this.tabLabelMinSize,
  );

  @override
  QuantlayReaderTheme lerp(covariant QuantlayReaderTheme? other, double t) {
    if (other == null) return this;
    double mix(double a, double b) => a + (b - a) * t;
    return QuantlayReaderTheme(
      sheetWidth: mix(sheetWidth, other.sheetWidth),
      dossierWidth: mix(dossierWidth, other.dossierWidth),
      accountRailWidth: mix(accountRailWidth, other.accountRailWidth),
      expandedWidth: mix(expandedWidth, other.expandedWidth),
      leadingCorner: mix(leadingCorner, other.leadingCorner),
      scrimOpacity: mix(scrimOpacity, other.scrimOpacity),
      tabHeight: mix(tabHeight, other.tabHeight),
      tabGap: mix(tabGap, other.tabGap),
      tabRule: mix(tabRule, other.tabRule),
      tabLift: mix(tabLift, other.tabLift),
      tabLabelSize: mix(tabLabelSize, other.tabLabelSize),
      tabLabelMinSize: mix(tabLabelMinSize, other.tabLabelMinSize),
    );
  }
}
