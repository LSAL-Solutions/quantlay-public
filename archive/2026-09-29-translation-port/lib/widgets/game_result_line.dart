import 'package:flutter/material.dart';

import '../features/explorer/explorer_bundle.dart';
import '../features/live/game_result.dart';
import '../theme.dart';
import 'final_score.dart';

/// A game's own result in its title row: the score and clock while it is
/// played, the final in the weight treatment once it is over, and nothing
/// before kickoff. Read per game (GameResult), never from the week.
class QGameResultLine extends StatelessWidget {
  const QGameResultLine._(this.game, this.result, this.style);
  final GameIdentity game;
  final GameResult result;

  /// The line's size where it sits: the title row's score role unless a
  /// smaller bar names its own.
  final TextStyle? style;

  /// The line for [game], or null while it has no score to show.
  static Widget? maybe(
    BuildContext context,
    GameIdentity? game, {
    TextStyle? style,
  }) {
    if (game == null) return null;
    final result = GameResult.read(context, game.member.gameId);
    final s = result.score;
    return (result.live || result.over) &&
            s?.awayScore != null &&
            s?.homeScore != null
        ? QGameResultLine._(game, result, style)
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final s = result.score!;
    final score =
        '${game.awayCode} ${s.awayScore} · ${game.homeCode} ${s.homeScore}';
    final full = '$score · ${s.status}';
    final type = style ?? context.qlType.score;
    Widget line(String text) => QFinalScoreText(
      text,
      key: const ValueKey('game-result-line'),
      away: result.away,
      home: result.home,
      style: type,
      maxLines: 1,
    );
    // The whole line where it fits; short of room the score alone, never
    // cut to dots, and a score that still does not fit scales down.
    return LayoutBuilder(
      builder: (context, box) {
        if (!box.hasBoundedWidth) return line(full);
        final painter = TextPainter(
          text: QFinalScoreText.span(
            context,
            full,
            away: result.away,
            home: result.home,
            style: DefaultTextStyle.of(context).style.merge(type),
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final fits = painter.width <= box.maxWidth;
        painter.dispose();
        return fits
            ? line(full)
            : FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: line(score),
              );
      },
    );
  }
}
