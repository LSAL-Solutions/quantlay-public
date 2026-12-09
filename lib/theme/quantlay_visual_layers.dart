import 'package:flutter/material.dart';

import 'quantlay_extensions.dart';
import 'quantlay_surfaces.dart';
import 'quantlay_team_color_theme.dart';

/// Meanings, not a replacement palette. The site's scheme supplies every ink.
enum QVisualLayer {
  ground,
  surface,
  scene,
  contextData,
  litData,
  identity,
  answer,
  live,
}

enum QPathState { context, contextHover, lit, litHover, pinned }

@immutable
class QPathTreatment {
  const QPathTreatment(this.opacity, this.width);
  final double opacity, width;
}

@immutable
class QuantlayVisualLayers extends ThemeExtension<QuantlayVisualLayers> {
  const QuantlayVisualLayers({
    required this.ground,
    required this.surface,
    required this.contextData,
    required this.litData,
    required this.answer,
    required this.live,
    required this.selection,
    required this.onSelection,
    required this.hairline,
    required this.dark,
    this.identityPolicy = const QuantlayTeamColorTheme(),
    this.identityCap = 4,
    this.sceneSaturationLimit = .26,
    this.chromaticBudget = 3,
    this.contextOpacity = .28,
    this.contextHoverOpacity = .45,
    this.litOpacity = .70,
    this.litHoverOpacity = .90,
    this.stroke = 1,
    this.hoverStroke = 1.6,
    this.pinnedStroke = 2,
  });
  final Color ground, surface, contextData, litData, answer, live;
  final Color selection, onSelection, hairline;
  final bool dark;
  final QuantlayTeamColorTheme identityPolicy;
  final double identityCap, sceneSaturationLimit;
  final int chromaticBudget;
  final double contextOpacity, contextHoverOpacity, litOpacity, litHoverOpacity;
  final double stroke, hoverStroke, pinnedStroke;

  factory QuantlayVisualLayers.fromScheme(ColorScheme s) {
    final semantic = QuantlaySemanticColors.fromScheme(s);
    final surfaces = QuantlaySurfaces.fromScheme(s);
    final dark = s.brightness == Brightness.dark;
    return QuantlayVisualLayers(
      ground: s.surface,
      surface: surfaces.sheet,
      contextData: semantic.pathDefault,
      litData: semantic.pathSelected,
      answer: s.onSurface,
      live: semantic.attention,
      selection: dark ? s.primary : s.onSurface,
      onSelection: dark ? s.onPrimary : s.surface,
      hairline: surfaces.rule,
      dark: dark,
      contextOpacity: dark ? .18 : .28,
      contextHoverOpacity: dark ? .36 : .45,
      litOpacity: dark ? .55 : .70,
    );
  }
  static QuantlayVisualLayers of(BuildContext context) =>
      Theme.of(context).extension<QuantlayVisualLayers>() ??
      QuantlayVisualLayers.fromScheme(Theme.of(context).colorScheme);

  Color color(QVisualLayer role, {Color? pigment}) => switch (role) {
    QVisualLayer.ground => ground,
    QVisualLayer.surface => surface,
    QVisualLayer.contextData => contextData,
    QVisualLayer.litData => litData,
    QVisualLayer.answer => answer,
    QVisualLayer.live => live,
    QVisualLayer.scene => scene(pigment ?? surface),
    QVisualLayer.identity => identity(pigment ?? contextData),
  };
  bool chromatic(QVisualLayer role) => const {
    QVisualLayer.litData,
    QVisualLayer.identity,
    QVisualLayer.live,
  }.contains(role);

  QPathTreatment path(QPathState state) => switch (state) {
    QPathState.context => QPathTreatment(contextOpacity, stroke),
    QPathState.contextHover => QPathTreatment(contextHoverOpacity, stroke),
    QPathState.lit => QPathTreatment(litOpacity, stroke),
    QPathState.litHover => QPathTreatment(litHoverOpacity, hoverStroke),
    QPathState.pinned => QPathTreatment(1, pinnedStroke),
  };
  Color pathInk(QPathState state) => switch (state) {
    QPathState.context || QPathState.contextHover => contextData,
    QPathState.lit || QPathState.litHover => litData,
    QPathState.pinned => answer,
  };

  /// Identity is confined to crests and end caps, never the data track.
  Color identity(Color pigment, {Color? background}) =>
      identityPolicy.adapt(pigment, background ?? surface);

  /// Scene hues retain their meaning in both appearances, below the data layer.
  Color scene(Color pigment) {
    final hsl = HSLColor.fromColor(pigment);
    return hsl
        .withSaturation(hsl.saturation.clamp(0, sceneSaturationLimit))
        .toColor();
  }

  bool get hollowMarketMarker => !dark;
  Color get marketMarker => answer;
  static double contrast(Color foreground, Color background) {
    final a = Color.alphaBlend(foreground, background).computeLuminance();
    final b = background.computeLuminance();
    return (a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05));
  }

  /// Select an existing site ink; the color board never contributes a hex code.
  Color readableOn(Color background) =>
      contrast(answer, background) >= contrast(ground, background)
      ? answer
      : ground;

  @override
  QuantlayVisualLayers copyWith({
    Color? ground,
    Color? surface,
    Color? contextData,
    Color? litData,
    Color? answer,
    Color? live,
    Color? selection,
    Color? onSelection,
    Color? hairline,
    bool? dark,
    QuantlayTeamColorTheme? identityPolicy,
    double? identityCap,
    double? sceneSaturationLimit,
    int? chromaticBudget,
    double? contextOpacity,
    double? contextHoverOpacity,
    double? litOpacity,
    double? litHoverOpacity,
    double? stroke,
    double? hoverStroke,
    double? pinnedStroke,
  }) => QuantlayVisualLayers(
    ground: ground ?? this.ground,
    surface: surface ?? this.surface,
    contextData: contextData ?? this.contextData,
    litData: litData ?? this.litData,
    answer: answer ?? this.answer,
    live: live ?? this.live,
    selection: selection ?? this.selection,
    onSelection: onSelection ?? this.onSelection,
    hairline: hairline ?? this.hairline,
    dark: dark ?? this.dark,
    identityPolicy: identityPolicy ?? this.identityPolicy,
    identityCap: identityCap ?? this.identityCap,
    sceneSaturationLimit: sceneSaturationLimit ?? this.sceneSaturationLimit,
    chromaticBudget: chromaticBudget ?? this.chromaticBudget,
    contextOpacity: contextOpacity ?? this.contextOpacity,
    contextHoverOpacity: contextHoverOpacity ?? this.contextHoverOpacity,
    litOpacity: litOpacity ?? this.litOpacity,
    litHoverOpacity: litHoverOpacity ?? this.litHoverOpacity,
    stroke: stroke ?? this.stroke,
    hoverStroke: hoverStroke ?? this.hoverStroke,
    pinnedStroke: pinnedStroke ?? this.pinnedStroke,
  );
  @override
  QuantlayVisualLayers lerp(covariant QuantlayVisualLayers? other, double t) {
    if (other == null) return this;
    double n(double a, double b) => a + (b - a) * t;
    return copyWith(
      ground: Color.lerp(ground, other.ground, t),
      surface: Color.lerp(surface, other.surface, t),
      contextData: Color.lerp(contextData, other.contextData, t),
      litData: Color.lerp(litData, other.litData, t),
      answer: Color.lerp(answer, other.answer, t),
      live: Color.lerp(live, other.live, t),
      selection: Color.lerp(selection, other.selection, t),
      onSelection: Color.lerp(onSelection, other.onSelection, t),
      hairline: Color.lerp(hairline, other.hairline, t),
      dark: t < .5 ? dark : other.dark,
      identityPolicy: identityPolicy.lerp(other.identityPolicy, t),
      identityCap: n(identityCap, other.identityCap),
      sceneSaturationLimit: n(sceneSaturationLimit, other.sceneSaturationLimit),
      chromaticBudget: t < .5 ? chromaticBudget : other.chromaticBudget,
      contextOpacity: n(contextOpacity, other.contextOpacity),
      contextHoverOpacity: n(contextHoverOpacity, other.contextHoverOpacity),
      litOpacity: n(litOpacity, other.litOpacity),
      litHoverOpacity: n(litHoverOpacity, other.litHoverOpacity),
      stroke: n(stroke, other.stroke),
      hoverStroke: n(hoverStroke, other.hoverStroke),
      pinnedStroke: n(pinnedStroke, other.pinnedStroke),
    );
  }
}
