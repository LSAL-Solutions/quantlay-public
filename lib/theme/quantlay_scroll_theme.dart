import 'package:flutter/material.dart';

/// Geometry of the scroll boundary, independent of content padding. These
/// strips live outside the readable viewport, never over its text or controls.
enum QScrollKind { automatic, page, sheet, panel, rail, custom }

enum QScrollExpression { sag, tail, sections, nodes }

@immutable
class QuantlayScrollMechanics {
  const QuantlayScrollMechanics({
    this.rows = 4,
    this.sag = .28,
    this.stretch = .12,
    this.release = const Duration(milliseconds: 260),
    this.pullDistance = 120,
    this.nodeSpacing = 1.7,
    this.nodeGap = 7,
    this.stroke = .7,
  });
  final int rows;
  final double sag, stretch, pullDistance, nodeSpacing, stroke;

  /// The least distance between two nodes' centres at which they still read
  /// as two: a list longer than its rail can space draws one node per run of
  /// rows, never a solid bar.
  final double nodeGap;
  final Duration release;
}

@immutable
class QuantlayScrollTheme extends ThemeExtension<QuantlayScrollTheme> {
  const QuantlayScrollTheme({
    this.page = 28,
    this.sheet = 24,
    this.panel = 12,
    this.rail = 8,
    this.mechanics = const QuantlayScrollMechanics(),
    this.compactPagePeek = 20,
    this.hideCompactPageField = true,
    this.pageExpression = QScrollExpression.sag,
    this.panelExpression = QScrollExpression.sag,
    this.railExpression = QScrollExpression.sag,
  });
  final double page, sheet, panel, rail, compactPagePeek;
  final QuantlayScrollMechanics mechanics;
  final bool hideCompactPageField;
  final QScrollExpression pageExpression, panelExpression, railExpression;
  QScrollExpression expression(QScrollKind kind) => switch (kind) {
    QScrollKind.rail => railExpression,
    QScrollKind.panel => panelExpression,
    _ => pageExpression,
  };
  static const release = Duration(milliseconds: 260);
  double extent(QScrollKind kind, {bool compact = false}) => switch (kind) {
    QScrollKind.sheet => sheet,
    QScrollKind.panel => panel,
    QScrollKind.rail => rail,
    QScrollKind.custom => 0,
    _ => compact ? panel : page,
  };
  static QuantlayScrollTheme of(BuildContext context) =>
      Theme.of(context).extension<QuantlayScrollTheme>() ??
      const QuantlayScrollTheme();
  @override
  QuantlayScrollTheme copyWith({
    double? page,
    double? sheet,
    double? panel,
    double? rail,
    double? compactPagePeek,
    bool? hideCompactPageField,
    QuantlayScrollMechanics? mechanics,
    QScrollExpression? pageExpression,
    QScrollExpression? panelExpression,
    QScrollExpression? railExpression,
  }) => QuantlayScrollTheme(
    page: page ?? this.page,
    sheet: sheet ?? this.sheet,
    panel: panel ?? this.panel,
    rail: rail ?? this.rail,
    compactPagePeek: compactPagePeek ?? this.compactPagePeek,
    hideCompactPageField: hideCompactPageField ?? this.hideCompactPageField,
    mechanics: mechanics ?? this.mechanics,
    pageExpression: pageExpression ?? this.pageExpression,
    panelExpression: panelExpression ?? this.panelExpression,
    railExpression: railExpression ?? this.railExpression,
  );
  @override
  QuantlayScrollTheme lerp(covariant QuantlayScrollTheme? other, double t) =>
      other == null
      ? this
      : QuantlayScrollTheme(
          page: page + (other.page - page) * t,
          sheet: sheet + (other.sheet - sheet) * t,
          panel: panel + (other.panel - panel) * t,
          rail: rail + (other.rail - rail) * t,
          compactPagePeek:
              compactPagePeek + (other.compactPagePeek - compactPagePeek) * t,
          hideCompactPageField: t < .5
              ? hideCompactPageField
              : other.hideCompactPageField,
          mechanics: t < .5 ? mechanics : other.mechanics,
          pageExpression: t < .5 ? pageExpression : other.pageExpression,
          panelExpression: t < .5 ? panelExpression : other.panelExpression,
          railExpression: t < .5 ? railExpression : other.railExpression,
        );
}
