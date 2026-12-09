import 'package:flutter/material.dart';

import 'quantlay_surfaces.dart';

/// The paper chart family: one palette and one set of plotting proportions.
/// Layout measurements describe the supplied three-zone chart, not text sizes.
@immutable
class QuantlayChartTheme extends ThemeExtension<QuantlayChartTheme> {
  const QuantlayChartTheme({
    required this.frame,
    required this.paper,
    required this.rule,
    required this.context,
    required this.accent,
    required this.onAccent,
    required this.pinned,
    required this.answer,
    this.selectionFill,
    this.selectionForeground,
  });
  final Color frame, paper, rule, context, accent, onAccent, pinned, answer;
  final Color? selectionFill, selectionForeground;

  // Keep published constants compatible with an already-running Flutter app.
  // Rendering uses inherited card padding and the proportional widths below.
  @Deprecated('Use inherited card padding.')
  static const frameInset = 20.0, paperInset = 18.0;
  @Deprecated('Use marginalWidthFor for the shared 8:5 plot ratio.')
  static const marginalWidth = 200.0;
  static const railWidth = 260.0, axisInset = 40.0;
  // Fan-page layout contract: padding never collapses to make a viewport fit.
  static const fanMinimumHeight = 240.0,
      fanMetaHeight = 20.0,
      fanAxisHeight = 28.0;
  static const fanSectionGap = 20.0, fanLowerHeight = 230.0;
  static const marketRowHeight = 36.0, marketHeaderHeight = 28.0;
  static const columnGap = 18.0, rowGap = 7.0, rowHeight = 50.0;
  static const plotHeight = 360.0, compactPlotHeight = 276.0;

  /// The evidence and its integrated count curve share one axis, without a gap.
  static const marketHistogramHeight = 110.0, marketCurveHeight = 56.0;
  static const reviewMaximumBars = 48;
  static const reviewPlotHeight = 180.0, settlementRangeHeight = 36.0;
  static const pathWeight = 8, marginalWeight = 5;

  /// Adjacent Fibonacci weights share the available plotting width, excluding
  /// the score labels and gutter. Neither graph stays a fixed-width thumbnail.
  static double marginalWidthFor(double width) =>
      (width - axisInset - columnGap).clamp(0.0, double.infinity) *
      marginalWeight /
      (pathWeight + marginalWeight);

  factory QuantlayChartTheme.fromScheme(ColorScheme s) {
    final light = s.brightness == Brightness.light;
    final surface = QuantlaySurfaces.fromScheme(s);
    return QuantlayChartTheme(
      frame: surface.band,
      paper: surface.sheet,
      rule: surface.rule,
      context: light
          ? const Color(0xff8c8578).withValues(alpha: .28)
          : s.outline.withValues(alpha: .22),
      accent: s.primary,
      onAccent: light ? const Color(0xfff5f1e9) : s.onPrimary,
      pinned: s.onSurface,
      answer: s.onSurface,
    );
  }
  Color selection(ColorScheme scheme) =>
      selectionFill ??
      (scheme.brightness == Brightness.dark ? accent : scheme.onSurface);
  Color selectionInk(ColorScheme scheme) =>
      selectionForeground ??
      (scheme.brightness == Brightness.dark ? onAccent : scheme.surface);

  /// Population controls inherit the chart's selected state in either theme.
  ChipThemeData questionChips(ThemeData theme) => theme.chipTheme.copyWith(
    selectedColor: selection(theme.colorScheme),
    secondarySelectedColor: selection(theme.colorScheme),
    checkmarkColor: selectionInk(theme.colorScheme),
    labelStyle: theme.textTheme.labelLarge!.copyWith(
      color: WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? selectionInk(theme.colorScheme)
            : theme.colorScheme.onSurface,
      ),
    ),
    secondaryLabelStyle: theme.textTheme.labelLarge!.copyWith(
      color: WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? selectionInk(theme.colorScheme)
            : theme.colorScheme.onSurface,
      ),
    ),
  );

  static QuantlayChartTheme of(BuildContext context) =>
      Theme.of(context).extension<QuantlayChartTheme>() ??
      QuantlayChartTheme.fromScheme(Theme.of(context).colorScheme);

  @override
  QuantlayChartTheme copyWith({
    Color? frame,
    Color? paper,
    Color? rule,
    Color? context,
    Color? accent,
    Color? onAccent,
    Color? pinned,
    Color? answer,
    Color? selectionFill,
    Color? selectionForeground,
  }) => QuantlayChartTheme(
    frame: frame ?? this.frame,
    paper: paper ?? this.paper,
    rule: rule ?? this.rule,
    context: context ?? this.context,
    accent: accent ?? this.accent,
    onAccent: onAccent ?? this.onAccent,
    pinned: pinned ?? this.pinned,
    answer: answer ?? this.answer,
    selectionFill: selectionFill ?? this.selectionFill,
    selectionForeground: selectionForeground ?? this.selectionForeground,
  );
  @override
  QuantlayChartTheme lerp(covariant QuantlayChartTheme? other, double t) =>
      other == null
      ? this
      : QuantlayChartTheme(
          frame: Color.lerp(frame, other.frame, t)!,
          paper: Color.lerp(paper, other.paper, t)!,
          rule: Color.lerp(rule, other.rule, t)!,
          context: Color.lerp(context, other.context, t)!,
          accent: Color.lerp(accent, other.accent, t)!,
          onAccent: Color.lerp(onAccent, other.onAccent, t)!,
          pinned: Color.lerp(pinned, other.pinned, t)!,
          answer: Color.lerp(answer, other.answer, t)!,
          selectionFill: Color.lerp(selectionFill, other.selectionFill, t),
          selectionForeground: Color.lerp(
            selectionForeground,
            other.selectionForeground,
            t,
          ),
        );
}
