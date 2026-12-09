import 'package:flutter/widgets.dart';

import 'live_feed.dart';

/// One game's own state, whatever week the site leads with: to come, in
/// play, or over with its final. The week's cutover moves the site; each
/// game settles on its own evidence, so a game's card never waits on its
/// week and a game from an earlier week still reads its result.
///
/// Read from the feed: its live scoreboard first (this week's games, the
/// freshest record), then its finals (every game over this season). A game
/// neither names is still to come, or the feed has not answered; the sample
/// feed is never a result.
class GameResult {
  const GameResult._(this.score);
  static const none = GameResult._(null);

  /// The record the state is read from, when the feed has one.
  final LiveScore? score;

  bool get live => score?.phase == GamePhase.live;
  bool get over => score?.phase == GamePhase.finalScore;

  /// A final's points, only once the game is over.
  int? get away => over ? score!.awayScore : null;
  int? get home => over ? score!.homeScore : null;

  static GameResult of(LiveFeedRepository? feed, String? gameId) {
    if (feed == null || feed.preview || gameId == null) return none;
    for (final s in feed.scores) {
      if (s.gameId == gameId) return GameResult._(s);
    }
    final kept = feed.finals[gameId];
    return kept == null ? none : GameResult._(kept);
  }

  static GameResult read(BuildContext context, String? gameId) =>
      of(QuantlayLiveScope.maybeOf(context), gameId);
}
