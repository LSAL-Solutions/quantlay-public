import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../layout/compact_layout.dart';
import '../layout/page_format.dart';
import 'bounded_hero_header.dart';
import '../theme.dart';
import '../features/explorer/explorer_controller.dart';
import '../features/homepage/featured_game_header.dart';
import '../features/homepage/featured_weather_player.dart';
import '../features/venue/game_horizon.dart';
import '../features/venue/weather_timeline.dart';
import 'scene_text.dart';

/// One hero treatment for the weekly landing and the game reader. Weather,
/// stadium identity, team marks, silhouette and body insets change together.
class GameHeroCard extends StatelessWidget {
  const GameHeroCard({
    super.key,
    required this.controller,
    required this.builder,
    this.frameKey,
  });
  final ExplorerController controller;
  final Widget Function(BuildContext, GameHeroLayout) builder;
  final Key? frameKey;

  @override
  Widget build(BuildContext context) {
    final b = controller.cardIdentity!;
    // Compact: the scene is the top of the page's hero card; this card is
    // the body alone, on the same surface with the compact radius.
    if (QCompact.of(context)) {
      return LayoutBuilder(
        builder: (context, bounds) {
          final layout = GameHeroLayout(context, bounds.maxWidth, controller);
          return DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(QCompact.radius),
              boxShadow: QuantlaySurfaces.of(context)
                  .shadowOf(QSurfaceRole.sheet),
            ),
            child: Material(
              key: frameKey,
              color: QuantlaySurfaces.of(context).sheet,
              clipBehavior: Clip.antiAlias,
              animationDuration: Duration.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(QCompact.radius),
              ),
              child: Builder(
                builder: (cardContext) => builder(cardContext, layout),
              ),
            ),
          );
        },
      );
    }
    return GameWeatherBuilder(
      bundle: b,
      assets: controller.repository.assets,
      builder: (context, weather) => LayoutBuilder(
        builder: (context, bounds) {
          final layout = GameHeroLayout(context, bounds.maxWidth, controller);
          final headerExtent = _featuredHeaderExtent(
            context,
            bounds.maxWidth,
            weather,
          );
          return FeaturedWeatherPlayer(
            bundle: b,
            weather: weather,
            child: Builder(
              builder: (cardContext) => builder(cardContext, layout),
            ),
            builder: (context, playback, child) {
              return DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(
                      math.max(playback.radius, QuantlaySurfaces.cardRadius),
                    ),
                    bottom: Radius.circular(context.qlShapes.md),
                  ),
                  boxShadow: QuantlaySurfaces.of(context)
                      .shadowOf(QSurfaceRole.sheet),
                ),
                child: Material(
                  key: frameKey,
                  // Weather belongs to the sky. The body inherits the site theme.
                  color: QuantlaySurfaces.of(context).sheet,
                  clipBehavior: Clip.antiAlias,
                  animationDuration: Duration.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(
                        math.max(playback.radius, QuantlaySurfaces.cardRadius),
                      ),
                      bottom: Radius.circular(context.qlShapes.md),
                    ),
                  ),
                  child: BoundedHeroHeader(
                    restingExtent: headerExtent,
                    indoor: weather.skyless,
                    // The scene carries the theme's shadow shell too.
                    headerBuilder: (context, sceneLayout) => ColoredBox(
                      // The page ground behind the scene's rounded corners: at rest nothing
                      // else is there, but pinned, the card slides up beneath the header and
                      // would show square through them.
                      color: Theme.of(context).scaffoldBackgroundColor,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(
                              math.max(
                                playback.radius,
                                QuantlaySurfaces.cardRadius,
                              ),
                            ),
                          ),
                          boxShadow: QuantlaySurfaces.of(context)
                              .shadowOf(QSurfaceRole.sheet),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(
                              math.max(
                                playback.radius,
                                QuantlaySurfaces.cardRadius,
                              ),
                            ),
                          ),
                          child: FeaturedGameHeader(
                            bundle: b,
                            weather: weather,
                            inset: layout.inset,
                            compact: layout.compact,
                            compactDesktop: layout.fit.compact,
                            playback: playback,
                            layout: sceneLayout,
                          ),
                        ),
                      ),
                    ),
                    child: child!,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// The Game of the week scene ends after its last content row. The Games
/// reader keeps its own header budget. Measure all weather-stage labels so
/// selecting a stage never resizes the card or shifts its chart.
double _featuredHeaderExtent(
  BuildContext context,
  double width,
  GameHorizon weather,
) {
  final scale =
      MediaQuery.textScalerOf(context).scale(13).clamp(13.0, double.infinity) /
      13;
  final hero = context.qlHeroHeader.resolved(width, scale);
  if (!hero.centerStages) {
    return (weather.skyless ? hero.forDome() : hero).fullHeight;
  }
  final narrow = hero.narrow(width, scale);
  final contentWidth = width - 2 * hero.inset(width, scale);
  double measure(String text, TextStyle style, double available, {int? lines}) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: lines,
    )..layout(maxWidth: math.max(1.0, available));
    final height = painter.height;
    painter.dispose();
    return height;
  }

  final timeline = WeatherTimeline(weather);
  final hasControls = timeline.stages.isNotEmpty || weather.skyless;
  final conditions = weather.conditions;
  // These are the same two row origins used by GameReaderScene: the narrow
  // layout stacks the venue below the identities; the wide one centres it.
  var bottom = (narrow ? 80 : 60) * scale;
  if (narrow) {
    bottom +=
        measure(
          (weather.venue?.stadium ?? 'Venue unavailable').toUpperCase(),
          context.qlType[hero.placeRole],
          contentWidth,
        ) +
        measure(
          weather.kickoffLabel ?? 'Time unavailable',
          context.qlType[hero.dateRole],
          contentWidth,
        ) +
        8;
  }
  bottom += measure(
    conditions,
    SceneText.style(context.qlType.kicker),
    contentWidth,
  );
  if (hasControls) {
    final groups = math.max(1, timeline.groups.length);
    final labelWidth =
        (narrow ? contentWidth : contentWidth * .6) -
        groups * hero.stageTarget -
        (groups - 1) * 15 -
        3;
    final labels = timeline.stages.isEmpty
        ? ['Indoors, conditions steady']
        : timeline.stages.map((stage) => stage.label);
    final controlsHeight = labels.fold<double>(
      hero.stageTarget,
      (height, label) => math.max(
        height,
        measure(label, context.qlType.body, labelWidth, lines: 2),
      ),
    );
    bottom += 8 + controlsHeight;
  }
  // Keep the complete identity layout, with the normal themed gap beneath
  // the last line/control instead of the former unused sky band.
  return math
      .max(
        narrow ? 150.0 : 114.0,
        (bottom + context.qlSpacing.vertical(QSpace.snug)) / scale,
      )
      .ceilToDouble();
}

class GameHeroLayout {
  GameHeroLayout(
    BuildContext context,
    double width,
    ExplorerController controller,
  ) : fit = QuantlayPageFormat.of(context),
      compact = width / MediaQuery.textScalerOf(context).scale(1) < 650 {
    inset = context.qlHeroHeader.inset(
      width,
      MediaQuery.textScalerOf(context).scale(1),
    );
    final bundle = controller.cardIdentity!;
    final pair = QuantlayMatchupStyle.pair(
      QuantlayTeams.of(bundle.away),
      QuantlayTeams.of(bundle.home),
    );
    Color accent(Color field) {
      final color = HSLColor.fromColor(
        Color.lerp(field, context.qlScheme.onSurface, .42)!,
      );
      return color.withSaturation(color.saturation * .40).toColor();
    }

    away = accent(pair.$1.field);
    home = accent(pair.$2.field);
  }
  final QuantlayPageFormat fit;
  final bool compact;
  late final double inset;
  late final Color away, home;
  EdgeInsets get bodyPadding => EdgeInsets.fromLTRB(
    inset,
    fit.heroBodyTop,
    inset,
    fit.tight
        ? 8
        : fit.compact
        ? 12
        : (compact ? 24 : 32),
  );
}
