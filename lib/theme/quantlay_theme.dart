import 'quantlay_team_color_theme.dart';
import 'quantlay_register_theme.dart';
import 'quantlay_reading_colors.dart';
import 'quantlay_visual_layers.dart';
import 'quantlay_shape_library.dart';
import 'quantlay_action_language.dart';
import 'quantlay_bar_tokens.dart';
import 'quantlay_coach_tokens.dart';
import 'quantlay_surfaces.dart';
import 'quantlay_reader_theme.dart';

import 'package:flutter/material.dart';

import 'quantlay_colors.dart';
import 'quantlay_chart_theme.dart';
import 'quantlay_carousel_theme.dart';
import 'quantlay_chat_theme.dart';
import 'quantlay_glass_theme.dart';
import 'quantlay_navigation_colors.dart';
import 'quantlay_navigation_layout.dart';
import 'quantlay_typography.dart';
import 'quantlay_extensions.dart';
import 'quantlay_component_themes.dart';
import 'quantlay_tactile.dart';
import 'quantlay_motion.dart';
import 'quantlay_expression.dart';
import 'quantlay_collapse.dart';
import 'quantlay_spacing.dart';
import 'quantlay_scroll_theme.dart';
import 'quantlay_list_theme.dart';
import 'quantlay_type_tokens.dart';
import 'quantlay_action_tokens.dart';
import 'quantlay_hero_header_theme.dart';
import 'quantlay_landing_tokens.dart';
import 'quantlay_workspace_theme.dart';

abstract final class QuantlayTheme {
  static final light = build(QuantlayColors.light);
  static final dark = build(QuantlayColors.dark);

  /// Material defaults and product widgets receive the same token instances.
  static ThemeData build(
    ColorScheme scheme, {
    QuantlayTypeTokens? type,
    QuantlayActionTokens actions = const QuantlayActionTokens(),
    QuantlayNavigationLayout navigation = const QuantlayNavigationLayout(),
    QuantlayHeroHeaderTheme heroHeader = const QuantlayHeroHeaderTheme(),
    QuantlayVisualLayers? visualLayers,
    QuantlayCarouselTheme? carousel,
    QuantlayTeamColorTheme teamColor = const QuantlayTeamColorTheme(),
    QuantlayScrollTheme scroll = const QuantlayScrollTheme(),
    QuantlayShapeLibrary shapeLibrary = const QuantlayShapeLibrary(),
    QuantlayActionLanguage actionLanguage = const QuantlayActionLanguage(),
  }) {
    final inheritedType = type ?? QuantlayTypeTokens.fromScheme(scheme);
    final layers = (visualLayers ?? QuantlayVisualLayers.fromScheme(scheme))
        .copyWith(identityPolicy: teamColor);
    return QuantlayComponentThemes.apply(
      ThemeData(
        useMaterial3: true,
        pageTransitionsTheme: QuantlayMotion.pageTheme,
        brightness: scheme.brightness,
        colorScheme: scheme,
        fontFamily: QuantlayTypography.family,
        textTheme: inheritedType.material,
        scaffoldBackgroundColor: scheme.surface,
        canvasColor: scheme.surface,
        applyElevationOverlayColor: false,
        shadowColor: Colors.transparent,
        // M3: disabled content at .38; state layers .08 hover, .10 focus
        // and press.
        // The product's readable disabled ink (text-contrast gate), not
        // M3's .38.
        disabledColor: scheme.onSurfaceVariant.withValues(alpha: .74),
        focusColor: scheme.onSurface.withValues(alpha: .10),
        hoverColor: scheme.onSurface.withValues(alpha: .08),
        splashColor: scheme.onSurface.withValues(alpha: .10),
        extensions: [
          QuantlaySemanticColors.fromScheme(scheme),
          QuantlayChartTheme.fromScheme(scheme).copyWith(
            context: layers.contextData.withValues(
              alpha: layers.contextOpacity,
            ),
            accent: layers.litData,
            onAccent: layers.readableOn(layers.litData),
            pinned: layers.answer,
            answer: layers.answer,
            selectionFill: layers.selection,
            selectionForeground: layers.onSelection,
          ),
          layers,
          teamColor,
          QuantlayRegisterTheme.fromScheme(scheme),
          QuantlayReadingColors.fromScheme(scheme),
          QuantlaySurfaces.fromScheme(scheme),
          QuantlayBarTokens.fromScheme(scheme),
          QuantlayCoachTokens.fromScheme(scheme),
          QuantlayLandingTokens.fromScheme(scheme),
          carousel ?? QuantlayCarouselTheme.fromScheme(scheme),
          QuantlayNavigationColors.fromScheme(scheme),
          navigation,
          QuantlayChatTheme.fromScheme(scheme),
          QuantlayGlassTheme.fromScheme(scheme),
          QuantlayTactile.fromScheme(scheme),
          const QuantlayShapes(),
          const QuantlaySpacing(),
          const QuantlayExpression(),
          const QuantlayCollapse(),
          scroll,
          const QuantlayListTheme(),
          const QuantlayWorkspaceTheme(),
          const QuantlayReaderTheme(),
          actionLanguage,
          shapeLibrary,
          actions,
          heroHeader,
          inheritedType,
        ],
      ),
    );
  }
}
