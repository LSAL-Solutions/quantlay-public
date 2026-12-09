import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data.dart';
import '../theme.dart';
import 'matchup_geometry.dart';
import 'matchup_scene.dart';

/// One matchup as a small editorial cover: two opposing team portraits, the
/// matchup title, its kickoff, and one model readout on a solid surface.
///
/// Media and smooth caption share one seeded outer silhouette.
class GameCard extends StatelessWidget {
  const GameCard({
    super.key,
    required this.game,
    required this.selected,
    required this.onOpen,
    this.family,
  });
  final Game game;

  /// Previews and tests only; production resolves the family from the id.
  final MatchupContourFamily? family;

  /// True for the game this row is currently showing.
  final bool selected;

  /// Activating the card opens the game, which is what this product's cards
  /// have always done.
  final ValueChanged<Game> onOpen;

  /// Roughly 1.6:1, about 185px high on a 320px card.
  static const mediaAspect = 1.6;

  static const textInset = 24.0;

  /// Reserved around the card for the focus outline, so focus never moves it.
  static const focusRing = 4.0;

  /// The team named by the fixture's favourite, which is one of the two sides.
  static String favourite(Game game) {
    for (final team in [game.away, game.home]) {
      if (QuantlayTeams.of(team).abbreviation == game.favorite) return team;
    }
    return game.favorite;
  }

  /// The card's height for a box [width]: the image, plus the text block
  /// measured for the longest matchup in the row. Every card in a row gets the
  /// same height, so their image areas stay aligned and a wrapping title never
  /// shifts its neighbours.
  static double heightFor(
    BuildContext context,
    double width, {
    List<Game> items = games,
  }) {
    final text = context.qlText;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final available = width - focusRing * 2 - textInset * 2;
    double measure(String value, TextStyle style, int? maxLines) {
      final painter = TextPainter(
        text: TextSpan(text: value, style: style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: maxLines,
      )..layout(maxWidth: available < 0 ? 0 : available);
      final height = painter.height;
      painter.dispose();
      return height;
    }

    var block = 0.0;
    for (final game in items) {
      final title = measure(
        '${game.away} at ${game.home}',
        text.titleLarge!,
        null,
      );
      final readout = measure(readoutFor(game), text.bodySmall!, null);
      final kickoff = measure(game.time, text.bodySmall!, null);
      final tallest = title + 6 + kickoff + 6 + readout;
      if (tallest > block) block = tallest;
    }
    return focusRing * 2 +
        (width - focusRing * 2) / mediaAspect +
        16 +
        block +
        10 +
        measure('Selected', text.labelSmall!, 1) +
        QuantlayMatchupShapes.captionInset.bottom +
        // Slack for font leading, so a card never overflows its slot.
        2;
  }

  /// The model readout. The fixtures record wins among 100 sample outcomes for
  /// the favoured side only; the remainder is not inferred here.
  static String readoutFor(Game game) => game.retainedCount != null
      ? '${favourite(game)} wins in ${game.retainedCount} of ${game.populationCount} retained games'
      : '${favourite(game)} wins in ${game.probability} of 100 sample outcomes';

  /// The pigment band's height for a card [width]: what the frame's contour
  /// and the caption's clearance are both evaluated against.
  static double mediaHeightFor(double width) =>
      math.max(0, width - focusRing * 2) / mediaAspect;

  @override
  Widget build(BuildContext context) {
    final text = context.qlText;
    final title = '${game.away} at ${game.home}';
    return Semantics(
      button: true,
      selected: selected,
      label: 'Explore $title',
      value: '${game.time}. ${readoutFor(game)}',
      onTap: () => onOpen(game),
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, bounds) => MatchupFrame(
        gameKey: game.id,
        prominence: MatchupProminence.card,
        selected: selected,
        tapKey: ValueKey('game-${game.id}'),
        onTap: () => onOpen(game),
        mediaHeight: mediaHeightFor(bounds.maxWidth),
        family: family,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: mediaAspect,
              child: MatchupScene(
                away: QuantlayTeams.of(game.away),
                home: QuantlayTeams.of(game.home),
                season: int.tryParse(game.id.split('_').first),
              ),
            ),
            ShapeSafeCaption(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: text.titleLarge),
                  const SizedBox(height: 6),
                  Text(
                    game.time,
                    style: text.bodySmall?.copyWith(
                      color: context.qlScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(readoutFor(game), style: text.bodySmall),
                  const SizedBox(height: 10),
                  // Reserved in both states. Only the perimeter morphs.
                  SizedBox(
                    height:
                        MediaQuery.textScalerOf(context)
                            .scale(text.labelSmall!.fontSize!) *
                        text.labelSmall!.height!,
                    child: Opacity(
                      opacity: selected ? 1 : 0,
                      child: ExcludeSemantics(
                        child: Text(
                          'Selected',
                          style: text.labelSmall?.copyWith(
                            color: context.qlNav.selectedLabel,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }
}

/// The smooth caption, padded from the contour rather than the rectangle:
/// the standard inset, widened wherever the lower corners reach into the
/// caption's own vertical band, so the last line clears an expressive
/// corner without wrapping around it.
class ShapeSafeCaption extends StatelessWidget {
  const ShapeSafeCaption({super.key, required this.child});
  final Widget child;

  /// The caption's horizontal padding in a card of [size] whose caption
  /// occupies [top]…[size.height]: never less than the standard inset.
  static EdgeInsets insetFor(MatchupContour contour, Size size, double top) {
    final standard = QuantlayMatchupShapes.captionInset;
    final safe = contour.safeRegion(
      size,
      top + standard.top,
      math.max(top + standard.top, size.height - standard.bottom),
      clearance: 0,
    );
    return EdgeInsets.fromLTRB(
      math.max(standard.left, safe.left),
      standard.top,
      math.max(standard.right, size.width - safe.right),
      standard.bottom,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = MatchupShapeScope.maybeOf(context);
    if (scope == null) {
      return Padding(padding: QuantlayMatchupShapes.captionInset, child: child);
    }
    return Padding(
      padding: insetFor(
        scope.contour,
        scope.size,
        scope.border.mediaOf(scope.size),
      ),
      child: child,
    );
  }
}
