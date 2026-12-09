import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data.dart';
import '../theme.dart';
import 'game_card.dart';
import 'matchup_scene.dart';

/// One matchup as a compact list row: a small matchup thumbnail, the title,
/// its kickoff, and the same model readout the cards carry.
///
/// This is the phone arrangement of the card: the same content, colours, and
/// selection language in a row, so a narrow screen shows the whole week
/// without horizontal scrolling.
class MatchupRow extends StatelessWidget {
  const MatchupRow({
    super.key,
    required this.game,
    required this.selected,
    required this.onOpen,
  });
  final Game game;

  /// True for the game this list is currently showing.
  final bool selected;
  final ValueChanged<Game> onOpen;

  /// Thumbnail metrics, and the row's own corner.
  static const thumbnailWidth = 84.0, thumbnailHeight = 64.0;
  static const padding = 10.0, gap = 8.0;

  /// Reserved around the row for the focus outline.
  static const focusRing = 4.0, thumbnailGap = 14.0, markerWidth = 24.0;

  /// One row's height at a given [width], measured for the longest matchup so
  /// every row in the list is the same height and the vertical carousel can
  /// snap to it.
  static double heightFor(
    BuildContext context,
    double width, {
    List<Game> items = games,
  }) {
    final text = context.qlText;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final available =
        width -
        focusRing * 2 -
        padding -
        thumbnailWidth -
        thumbnailGap -
        markerWidth;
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
      final tallest =
          measure('${game.away} at ${game.home}', text.titleSmall!, null) +
          2 +
          measure(game.time, text.bodySmall!, null) +
          measure(GameCard.readoutFor(game), text.bodySmall!, null);
      if (tallest > block) block = tallest;
    }
    return focusRing * 2 +
        padding * 2 +
        math.max(thumbnailHeight, block) +
        // Slack for font leading, so a row never overflows its slot.
        2;
  }

  @override
  Widget build(BuildContext context) {
    final text = context.qlText;
    return LayoutBuilder(
      builder: (context, bounds) {
        final height = bounds.hasBoundedHeight
            ? bounds.maxHeight
            : heightFor(context, bounds.maxWidth);
        return SizedBox(
        height: height,
        child: Semantics(
          button: true,
          selected: selected,
          label: 'Explore ${game.away} at ${game.home}',
          value: '${game.time}. ${GameCard.readoutFor(game)}',
          onTap: () => onOpen(game),
          excludeSemantics: true,
          child: MatchupFrame(
            gameKey: game.id,
            selected: selected,
            tapKey: ValueKey('game-${game.id}'),
            onTap: () => onOpen(game),
            // The thumbnail runs the row's full height: the band is the row.
            mediaHeight: height - focusRing * 2,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: thumbnailWidth,
                  child: MatchupScene(
                    away: QuantlayTeams.of(game.away),
                    home: QuantlayTeams.of(game.home),
                    season: int.tryParse(game.id.split('_').first),
                  ),
                ),
                const SizedBox(width: thumbnailGap),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: padding),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${game.away} at ${game.home}',
                          style: text.titleSmall,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          game.time,
                          style: text.bodySmall?.copyWith(
                            color: context.qlScheme.onSurfaceVariant,
                          ),
                        ),
                        Text(GameCard.readoutFor(game), style: text.bodySmall),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  width: markerWidth + padding,
                  child: Center(
                    child: Opacity(
                      opacity: selected ? 1 : 0,
                      child: Icon(
                        Icons.check,
                        size: 16,
                        color: context.qlNav.selectedLabel,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      },
    );
  }
}
