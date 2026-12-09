import 'package:flutter/material.dart';

import 'quantlay_colors.dart';
import 'quantlay_navigation_colors.dart';
import 'quantlay_typography.dart';
import 'quantlay_spacing.dart';
import 'quantlay_type_tokens.dart';
import 'quantlay_action_tokens.dart';
import 'quantlay_hero_header_theme.dart';

@immutable
class QuantlaySemanticColors extends ThemeExtension<QuantlaySemanticColors> {
  const QuantlaySemanticColors({
    required this.simulation,
    required this.simulationSoft,
    required this.realized,
    required this.realizedSoft,
    required this.market,
    required this.marketSoft,
    required this.scenario,
    required this.scenarioSoft,
    required this.neutralGeometry,
    required this.chartContext,
    required this.neutralGeometrySoft,
    required this.evidence,
    required this.attention,
    required this.pathDefault,
    required this.pathSelected,
    required this.pathPinned,
    required this.pathDimmed,
    required this.teamBodyPrimary,
    required this.teamBodySecondary,
    required this.propagatorSource,
    required this.propagatorLanding,
  });
  final Color simulation,
      simulationSoft,
      realized,
      realizedSoft,
      market,
      marketSoft,
      scenario,
      scenarioSoft,
      neutralGeometry,
      chartContext,
      neutralGeometrySoft,
      evidence,
      attention,
      pathDefault,
      pathSelected,
      pathPinned,
      pathDimmed,
      teamBodyPrimary,
      teamBodySecondary,
      propagatorSource,
      propagatorLanding;

  /// Saved reference, nonmatching data and quoted prices have distinct roles.
  Color get forecastReference => realized;
  Color get marketQuote => evidence;
  @override
  QuantlaySemanticColors copyWith({
    Color? simulation,
    Color? simulationSoft,
    Color? realized,
    Color? realizedSoft,
    Color? market,
    Color? marketSoft,
    Color? scenario,
    Color? scenarioSoft,
    Color? neutralGeometry,
    Color? chartContext,
    Color? neutralGeometrySoft,
    Color? evidence,
    Color? attention,
    Color? pathDefault,
    Color? pathSelected,
    Color? pathPinned,
    Color? pathDimmed,
    Color? teamBodyPrimary,
    Color? teamBodySecondary,
    Color? propagatorSource,
    Color? propagatorLanding,
  }) => QuantlaySemanticColors(
    simulation: simulation ?? this.simulation,
    simulationSoft: simulationSoft ?? this.simulationSoft,
    realized: realized ?? this.realized,
    realizedSoft: realizedSoft ?? this.realizedSoft,
    market: market ?? this.market,
    marketSoft: marketSoft ?? this.marketSoft,
    scenario: scenario ?? this.scenario,
    scenarioSoft: scenarioSoft ?? this.scenarioSoft,
    neutralGeometry: neutralGeometry ?? this.neutralGeometry,
    chartContext: chartContext ?? this.chartContext,
    neutralGeometrySoft: neutralGeometrySoft ?? this.neutralGeometrySoft,
    evidence: evidence ?? this.evidence,
    attention: attention ?? this.attention,
    pathDefault: pathDefault ?? this.pathDefault,
    pathSelected: pathSelected ?? this.pathSelected,
    pathPinned: pathPinned ?? this.pathPinned,
    pathDimmed: pathDimmed ?? this.pathDimmed,
    teamBodyPrimary: teamBodyPrimary ?? this.teamBodyPrimary,
    teamBodySecondary: teamBodySecondary ?? this.teamBodySecondary,
    propagatorSource: propagatorSource ?? this.propagatorSource,
    propagatorLanding: propagatorLanding ?? this.propagatorLanding,
  );
  @override
  QuantlaySemanticColors lerp(
    covariant QuantlaySemanticColors? other,
    double t,
  ) {
    if (other == null) return this;
    return QuantlaySemanticColors(
      simulation: Color.lerp(simulation, other.simulation, t)!,
      simulationSoft: Color.lerp(simulationSoft, other.simulationSoft, t)!,
      realized: Color.lerp(realized, other.realized, t)!,
      realizedSoft: Color.lerp(realizedSoft, other.realizedSoft, t)!,
      market: Color.lerp(market, other.market, t)!,
      marketSoft: Color.lerp(marketSoft, other.marketSoft, t)!,
      scenario: Color.lerp(scenario, other.scenario, t)!,
      scenarioSoft: Color.lerp(scenarioSoft, other.scenarioSoft, t)!,
      neutralGeometry: Color.lerp(neutralGeometry, other.neutralGeometry, t)!,
      chartContext: Color.lerp(chartContext, other.chartContext, t)!,
      neutralGeometrySoft: Color.lerp(
        neutralGeometrySoft,
        other.neutralGeometrySoft,
        t,
      )!,
      evidence: Color.lerp(evidence, other.evidence, t)!,
      attention: Color.lerp(attention, other.attention, t)!,
      pathDefault: Color.lerp(pathDefault, other.pathDefault, t)!,
      pathSelected: Color.lerp(pathSelected, other.pathSelected, t)!,
      pathPinned: Color.lerp(pathPinned, other.pathPinned, t)!,
      pathDimmed: Color.lerp(pathDimmed, other.pathDimmed, t)!,
      teamBodyPrimary: Color.lerp(teamBodyPrimary, other.teamBodyPrimary, t)!,
      teamBodySecondary: Color.lerp(
        teamBodySecondary,
        other.teamBodySecondary,
        t,
      )!,
      propagatorSource: Color.lerp(
        propagatorSource,
        other.propagatorSource,
        t,
      )!,
      propagatorLanding: Color.lerp(
        propagatorLanding,
        other.propagatorLanding,
        t,
      )!,
    );
  }

  factory QuantlaySemanticColors.fromScheme(ColorScheme s) {
    final dark = s.brightness == Brightness.dark;
    final geometry = dark
        ? QuantlayColors.darkContext
        : const Color(0xff6e6153);
    final realized = dark ? s.onSurface : const Color(0xff4c583b);
    return QuantlaySemanticColors(
      simulation: s.primary,
      simulationSoft: s.primaryContainer,
      realized: realized,
      realizedSoft: dark ? QuantlayColors.quietOf(s) : const Color(0xffd9deca),
      market: dark ? Colors.white : s.onSurface,
      marketSoft: s.tertiaryContainer,
      scenario: s.secondary,
      scenarioSoft: s.secondaryContainer,
      neutralGeometry: geometry,
      chartContext: geometry,
      neutralGeometrySoft: geometry.withValues(alpha: .18),
      evidence: s.onSurfaceVariant,
      attention: dark ? QuantlayColors.darkLive : s.tertiary,
      pathDefault: dark ? geometry : const Color(0xff8c8578),
      pathSelected: s.primary,
      pathPinned: s.onSurface,
      pathDimmed: geometry.withValues(alpha: .20),
      teamBodyPrimary: s.primary,
      teamBodySecondary: realized,
      propagatorSource: s.onSurface,
      propagatorLanding: s.primary,
    );
  }
}

@immutable
class QuantlayShapes extends ThemeExtension<QuantlayShapes> {
  /// Material 3's corner scale (the owner follows M3's guide): extra small
  /// 4, small 8, medium 12, large 16, large increased 20, extra large 28,
  /// extra large increased 32, extra extra large 48, and full (a pill).
  /// Controls sit at small, panels at medium, cards, sheets and the tools at
  /// large increased, dialogs and bottom sheets at extra large. Every
  /// rectangular surface draws from it, which is what keeps a row's panels
  /// continuous with the panels above them.
  const QuantlayShapes({
    this.xs = 4,
    this.sm = 8,
    this.md = 12,
    this.lg = 16,
    this.lgInc = 20,
    this.xl = 28,
    this.xlInc = 32,
    this.xxl = 48,
  });
  final double xs, sm, md, lg, lgInc, xl, xlInc, xxl;

  /// The expressive corner marks the origin of the data axis.
  BorderRadius axisOrigin(Axis axis) => BorderRadius.only(
    topLeft: Radius.circular(axis == Axis.horizontal ? xl : sm),
    topRight: Radius.circular(sm),
    bottomLeft: Radius.circular(axis == Axis.vertical ? xl : sm),
    bottomRight: Radius.circular(sm),
  );
  RoundedRectangleBorder get control =>
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(sm));
  RoundedRectangleBorder get panel =>
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(md));

  /// M3's full corner: the ends round fully whatever the height (a pill).
  RoundedRectangleBorder get pill => const RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(999)),
  );

  /// An oval: the ellipse its box holds.
  OvalBorder get oval => const OvalBorder();

  /// The editorial family borrows the matchup's opposing corners. A quiet
  /// supporting surface reverses the gesture at a smaller scale. Text insets
  /// are fixed for both the resting and focused/hovered forms.
  RoundedRectangleBorder editorial({
    bool compact = false,
    bool supporting = false,
    bool active = false,
  }) {
    final broad = supporting
        ? (compact ? 40.0 : 64.0)
        : (compact ? 56.0 : 96.0);
    final quiet = active ? 24.0 : md;
    return RoundedRectangleBorder(
      borderRadius: supporting
          ? BorderRadius.only(
              topLeft: Radius.circular(md),
              topRight: Radius.circular(broad),
              bottomLeft: Radius.circular(broad),
              bottomRight: Radius.circular(md),
            )
          : BorderRadius.only(
              topLeft: Radius.circular(broad),
              topRight: Radius.circular(quiet),
              bottomLeft: Radius.circular(quiet),
              bottomRight: Radius.circular(broad),
            ),
    );
  }

  /// A small portrait window; surrounding captions remain smooth.
  RoundedRectangleBorder playerMedia({bool selected = false}) =>
      RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(selected ? 34 : 40),
          topRight: Radius.circular(selected ? 34 : 40),
          bottomLeft: Radius.circular(sm),
          bottomRight: Radius.circular(sm),
        ),
      );

  @override
  QuantlayShapes copyWith({
    double? xs,
    double? sm,
    double? md,
    double? lg,
    double? lgInc,
    double? xl,
    double? xlInc,
    double? xxl,
  }) => QuantlayShapes(
    xs: xs ?? this.xs,
    sm: sm ?? this.sm,
    md: md ?? this.md,
    lg: lg ?? this.lg,
    lgInc: lgInc ?? this.lgInc,
    xl: xl ?? this.xl,
    xlInc: xlInc ?? this.xlInc,
    xxl: xxl ?? this.xxl,
  );
  @override
  QuantlayShapes lerp(covariant QuantlayShapes? other, double t) =>
      other == null
      ? this
      : QuantlayShapes(
          xs: xs + (other.xs - xs) * t,
          sm: sm + (other.sm - sm) * t,
          md: md + (other.md - md) * t,
          lg: lg + (other.lg - lg) * t,
          lgInc: lgInc + (other.lgInc - lgInc) * t,
          xl: xl + (other.xl - xl) * t,
          xlInc: xlInc + (other.xlInc - xlInc) * t,
          xxl: xxl + (other.xxl - xxl) * t,
        );
}

extension QuantlayThemeAccess on BuildContext {
  ColorScheme get qlScheme => Theme.of(this).colorScheme;
  TextTheme get qlText => Theme.of(this).textTheme;
  QuantlaySpacing get qlSpacing => QuantlaySpacing.of(this);
  QuantlayTypeTokens get qlType => QuantlayTypeTokens.of(this);
  QuantlayActionTokens get qlActions =>
      Theme.of(this).extension<QuantlayActionTokens>() ??
      const QuantlayActionTokens();

  QuantlayHeroHeaderTheme get qlHeroHeader =>
      Theme.of(this).extension<QuantlayHeroHeaderTheme>() ??
      const QuantlayHeroHeaderTheme();

  /// The support row's type roles, from the shared hierarchy.
  QuantlaySupportType get qlSupport => QuantlaySupportType(qlText);
  QuantlaySemanticColors get qlColors =>
      Theme.of(this).extension<QuantlaySemanticColors>()!;
  QuantlayShapes get qlShapes => Theme.of(this).extension<QuantlayShapes>()!;
  QuantlayNavigationColors get qlNav =>
      Theme.of(this).extension<QuantlayNavigationColors>()!;
  Duration get qlStoryMotion => MediaQuery.disableAnimationsOf(this)
      ? Duration.zero
      : const Duration(milliseconds: 400);
  Duration get qlMotion => MediaQuery.disableAnimationsOf(this)
      ? Duration.zero
      : const Duration(milliseconds: 200);
}
