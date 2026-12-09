import 'package:flutter/material.dart';

/// Geometry for a state rail, a working field and a run rail. Type, surfaces,
/// spacing and controls continue to come from the shared product theme.
@immutable
class QuantlayWorkspaceTheme extends ThemeExtension<QuantlayWorkspaceTheme> {
  const QuantlayWorkspaceTheme({
    this.railWidth = 250,
    this.minimumFieldWidth = 360,
    this.fieldHeight = 480,
    this.compactFieldHeight = 300,
    this.maximumWidth = 1600,
    this.stickyHeaders = true,
    this.stickyHeaderFade = true,
  });
  final double railWidth,
      minimumFieldWidth,
      fieldHeight,
      compactFieldHeight,
      maximumWidth;

  /// A card's heading pins beneath the viewport's top while the card is in
  /// view and leaves with its trailing edge, as the Games scene header does;
  /// the fade lets it go as the card scrolls away.
  final bool stickyHeaders, stickyHeaderFade;

  bool fitsColumns(double width, double gap, double textScale) =>
      textScale <= 1.3 && width >= railWidth * 2 + minimumFieldWidth + gap * 2;

  static QuantlayWorkspaceTheme of(BuildContext context) =>
      Theme.of(context).extension<QuantlayWorkspaceTheme>() ??
      const QuantlayWorkspaceTheme();

  @override
  QuantlayWorkspaceTheme copyWith({
    double? railWidth,
    double? minimumFieldWidth,
    double? fieldHeight,
    double? compactFieldHeight,
    double? maximumWidth,
    bool? stickyHeaders,
    bool? stickyHeaderFade,
  }) => QuantlayWorkspaceTheme(
    railWidth: railWidth ?? this.railWidth,
    minimumFieldWidth: minimumFieldWidth ?? this.minimumFieldWidth,
    fieldHeight: fieldHeight ?? this.fieldHeight,
    compactFieldHeight: compactFieldHeight ?? this.compactFieldHeight,
    maximumWidth: maximumWidth ?? this.maximumWidth,
    stickyHeaders: stickyHeaders ?? this.stickyHeaders,
    stickyHeaderFade: stickyHeaderFade ?? this.stickyHeaderFade,
  );

  @override
  QuantlayWorkspaceTheme lerp(
    covariant QuantlayWorkspaceTheme? other,
    double t,
  ) => other == null
      ? this
      : QuantlayWorkspaceTheme(
          railWidth: railWidth + (other.railWidth - railWidth) * t,
          minimumFieldWidth:
              minimumFieldWidth +
              (other.minimumFieldWidth - minimumFieldWidth) * t,
          fieldHeight: fieldHeight + (other.fieldHeight - fieldHeight) * t,
          compactFieldHeight:
              compactFieldHeight +
              (other.compactFieldHeight - compactFieldHeight) * t,
          maximumWidth: maximumWidth + (other.maximumWidth - maximumWidth) * t,
          stickyHeaders: t < .5 ? stickyHeaders : other.stickyHeaders,
          stickyHeaderFade: t < .5 ? stickyHeaderFade : other.stickyHeaderFade,
        );
}
