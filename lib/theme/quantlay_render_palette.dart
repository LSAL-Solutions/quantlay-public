import 'package:flutter/material.dart';

import 'quantlay_colors.dart';

import 'quantlay_extensions.dart';
import 'quantlay_chart_theme.dart';
import 'quantlay_visual_layers.dart';

/// Immutable snapshot for Canvas/SVG renderers. No independent renderer palette.
@immutable
class QuantlayRenderPalette {
  QuantlayRenderPalette(
    this.scheme,
    this.semantic, {
    QuantlayVisualLayers? layers,
  }) : layers = layers ?? QuantlayVisualLayers.fromScheme(scheme);
  final QuantlayVisualLayers layers;
  factory QuantlayRenderPalette.of(BuildContext context) {
    final layers = QuantlayVisualLayers.of(context);
    return QuantlayRenderPalette(
      context.qlScheme,
      context.qlColors.copyWith(
        pathDefault: layers.contextData,
        pathSelected: layers.litData,
        pathPinned: layers.answer,
      ),
      layers: layers,
    );
  }
  factory QuantlayRenderPalette.identity(BuildContext context) =>
      QuantlayRenderPalette.of(context);
  factory QuantlayRenderPalette.chart(BuildContext context) {
    final chart = QuantlayChartTheme.of(context);
    return QuantlayRenderPalette(
      context.qlScheme.copyWith(surface: chart.paper),
      context.qlColors.copyWith(
        pathDefault: QuantlayVisualLayers.of(context).contextData,
        pathSelected: QuantlayVisualLayers.of(context).litData,
        pathPinned: QuantlayVisualLayers.of(context).answer,
      ),
      layers: QuantlayVisualLayers.of(context),
    );
  }

  /// A read-only baseline behind a working or proposed population uses the
  /// existing context ink, so it stays visible without competing with a result.
  factory QuantlayRenderPalette.reference(BuildContext context) {
    final palette = QuantlayRenderPalette.chart(context);
    return QuantlayRenderPalette(
      palette.scheme,
      palette.semantic.copyWith(pathDefault: palette.pathDimmed),
      layers: palette.layers,
    );
  }
  final ColorScheme scheme;
  final QuantlaySemanticColors semantic;
  bool get dark => scheme.brightness == Brightness.dark;

  /// One path ladder, shared by the Flutter and web renderers and the hero.
  double pathOpacity({
    required bool lit,
    bool all = false,
    bool focus = false,
  }) {
    return layers
        .path(
          lit
              ? (focus ? QPathState.litHover : QPathState.lit)
              : (focus ? QPathState.contextHover : QPathState.context),
        )
        .opacity;
  }

  double pathWidth({bool focus = false, bool pinned = false}) => layers
      .path(
        pinned
            ? QPathState.pinned
            : focus
            ? QPathState.litHover
            : QPathState.lit,
      )
      .width;
  double get pinnedOpacity => 1;

  Color get ground => scheme.surface;
  Color get ink => scheme.onSurface;
  Color get edge => scheme.outlineVariant;
  Color get geometry => semantic.neutralGeometry;
  Color get geometrySoft => semantic.neutralGeometrySoft;
  Color get pathDefault => semantic.pathDefault;
  Color get pathSelected => semantic.pathSelected;
  Color get pathPinned => semantic.pathPinned;
  Color get pathDimmed => semantic.pathDimmed;
  Color get realized => semantic.realized;
  Color get market => layers.marketMarker;
  bool get hollowMarketMarker => layers.hollowMarketMarker;
  Color get scenario => semantic.scenario;
  Color get bodyPrimary => semantic.teamBodyPrimary;
  Color get bodySecondary => semantic.teamBodySecondary;
  Color get source => semantic.propagatorSource;
  Color get landing => semantic.propagatorLanding;

  /// Map tiles are contextual imagery. Map their luminance into the same
  /// paper/ink range as the app without recoloring scientific quantities.
  ColorFilter get mapTiles {
    if (scheme.brightness == Brightness.light) {
      return ColorFilter.mode(scheme.surface, BlendMode.saturation);
    }
    final paper = QuantlayColors.paperOf(scheme), text = scheme.onSurface;
    List<double> channel(double foreground, double background) {
      final delta = background - foreground;
      return [delta * .2126, delta * .7152, delta * .0722, 0, foreground * 255];
    }

    return ColorFilter.matrix([
      ...channel(text.r, paper.r),
      ...channel(text.g, paper.g),
      ...channel(text.b, paper.b),
      0,
      0,
      0,
      1,
      0,
    ]);
  }

  @override
  bool operator ==(Object other) =>
      other is QuantlayRenderPalette &&
      other.scheme == scheme &&
      other.semantic == semantic &&
      other.layers == layers;
  @override
  int get hashCode => Object.hash(scheme, semantic, layers);
}
