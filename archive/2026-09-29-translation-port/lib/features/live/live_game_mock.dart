import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../homepage/slate_schedule.dart';
import '../homepage/week_games.dart';
import 'live_feed.dart';
import '../explorer/explorer_bundle.dart';
import '../published_week/game_card_read.dart';
import 'live_game_read.dart';

/// Development only: the Games page's live read, mocked for the eye until a
/// live game is on. Three moments from the board "Support is a second axis,
/// and it moves both ways": sealed at kickoff, a third-quarter state matched
/// through the kernel, and a rare state conditioned from the tail reservoir.
/// These are read fixtures, not separate selected states. The shared week
/// override chooses the in-play fixture; automatic mode reads the real feed.
enum LiveMockState { pregame, kernel, rare }

/// One state selection drives both the week and game readers. Explicit dev
/// week states override real scores consistently; automatic mode follows the
/// fresh feed. No second notifier or persisted game override is involved.
LiveGameRead? liveGameReadForState(
  GameIdentity? game,
  ExplorerQuestion question,
  WeekPageState? state,
  LiveFeedRepository? feed,
) {
  if (game == null) return null;
  if (kDebugMode && state != null) {
    if (state != WeekPageState.inPlay || GameCardRead(game).paths.isEmpty) {
      return null;
    }
    return mockedLiveRead(game, question, LiveMockState.kernel);
  }
  final score = feed == null || feed.preview
      ? null
      : WeekGames.scoreFor(game, feed.scores);
  if (score == null || !feed!.scoreIsLive(score)) return null;
  return LiveGameRead.fromScore(game, question, score);
}

/// The mocked read: the game is one saved path followed to a mocked clock.
/// At kickoff, one that meets the claim; in the third quarter, the first
/// state above the middle of the bank where exact and cell matches run thin
/// and the kernel has to count; in the rare state, the path at the very top
/// of the tail. Support reads from the shown paths, as the live read does.
LiveGameRead mockedLiveRead(
  GameIdentity bundle,
  ExplorerQuestion question,
  LiveMockState state,
) {
  final asked = LiveGameRead.questionFor(question, bundle);
  final card = GameCardRead(bundle);
  final metric = card.metricFor(asked);
  final paths = card.paths;
  final live = state != LiveMockState.pregame;
  final completed = live ? 1 : -1;
  final at = LiveGameRead.checkpoint(bundle, metric, 1);
  final byState = [...paths]
    ..sort((a, b) => a.values(metric)[1].compareTo(b.values(metric)[1]));
  final ExplorerPath game;
  switch (state) {
    case LiveMockState.pregame:
      game = paths.firstWhere(
        (p) => card.matches(p, asked),
        orElse: () => paths.first,
      );
    case LiveMockState.kernel:
      var chosen = byState[((byState.length - 1) * .95).round()];
      for (var r = byState.length ~/ 2; r < byState.length; r++) {
        final s = LiveSupport.resolve(at, byState[r].values(metric)[1]);
        if (s.tier == LiveMatchTier.kernel) {
          chosen = byState[r];
          break;
        }
      }
      game = chosen;
    case LiveMockState.rare:
      game = byState.last;
  }
  // Q3 06:14: between the half and the end of the third quarter.
  final progress = live ? .5 + .25 * (1 - 374 / 900) : 0.0;
  double along(List<int> values) {
    if (!live) return 0;
    final x = progress * 4;
    final k = x.floor().clamp(0, 3);
    final from = k == 0 ? 0 : values[k - 1];
    final to = values[math.min(k, values.length - 1)];
    return from + (to - from) * (x - k);
  }

  final marginNow = along(game.margin), totalNow = along(game.total);
  final homeScore = ((totalNow + marginNow) / 2).round();
  final awayScore = ((totalNow - marginNow) / 2).round();
  return LiveGameRead(
    bundle: bundle,
    question: asked,
    live: live,
    game: game,
    completed: completed,
    progress: progress,
    marginNow: marginNow,
    totalNow: totalNow,
    scoreboard: live
        ? '${bundle.awayCode} $awayScore · ${bundle.homeCode} $homeScore  Q3 · 6:14'
        : bundle.timeLabel,
    sourceLine:
        'Mock · the game is one saved path followed to the clock; support reads from the ${grouped(paths.length)} shown paths.',
    mock: true,
  );
}
