import 'package:flutter/widgets.dart';

import '../picks/picks.dart';
import 'live_counts.dart';
import 'live_feed.dart';
import 'live_game.dart';
import 'live_summary_repository.dart';

/// A game in play as a surface reads it: the feed's entry for it, the live
/// files' repository, and the summary held for it (the feed's revision once
/// read, the one before meanwhile; none before the first).
@immutable
class LiveNow {
  const LiveNow({required this.entry, required this.repository, this.summary});
  final LiveGameState entry;
  final LiveSummaryRepository repository;
  final LiveSummary? summary;

  /// The clock the numbers stand at, as a pick records it: "Q3 6:14",
  /// "Halftime".
  String get clock {
    final s = summary?.state;
    return livePeriodWords(
      phase: s?.phase ?? entry.phase,
      period: s?.period ?? entry.period,
      clockSeconds: s?.clockSeconds ?? entry.clockSeconds,
    ).replaceAll(' · ', ' ');
  }

  /// [pick]'s count in 100 live sims now: the summary's where it carries it
  /// (a prop at its posted line, a side to win), else on the live paths.
  /// Null while the paths are read, or when none can settle it.
  int? countOf(Pick pick) {
    final s = summary;
    if (s == null) return null;
    final quick = summaryCount(pick, s);
    if (quick != null) return quick;
    final clause = pickClause(pick);
    return clause == null ? null : repository.count(s, [clause]);
  }

  /// [pick] as made now, during the game: its count at this moment and the
  /// state it came from. Waits for the live paths when the summary does not
  /// carry the count.
  Future<Pick> stamp(Pick pick) async {
    final s = summary;
    if (s == null) return pick;
    final clause = pickClause(pick);
    final n =
        summaryCount(pick, s) ??
        (clause == null ? null : await repository.countWhenRead(s, [clause]));
    return pick.pickedLive(
      chance: n,
      at: (stateRevision: s.stateRevision, clock: clock),
    );
  }
}

/// The game [gameId] in play, or null when it is not (or the feed does not
/// follow it). Asks for its summary on the way; [listen] false reads the
/// feed without depending on it (a tap handler).
LiveNow? liveNowOf(BuildContext context, String gameId, {bool listen = true}) {
  final feed = listen
      ? QuantlayLiveScope.maybeOf(context)
      : context.getInheritedWidgetOfExactType<QuantlayLiveScope>()?.notifier;
  if (feed == null || feed.preview) return null;
  final entry = feed.liveFor(gameId);
  if (entry == null || !entry.inPlay) return null;
  final repo = feed.liveSummaries
    ..place(entry)
    ..want(entry);
  return LiveNow(
    entry: entry,
    repository: repo,
    summary: repo.summaryOf(gameId),
  );
}

/// Builds with [liveNowOf] and again whenever the live files it reads move
/// (a summary, the paths, a count). Null while the game is not in play.
class LiveNowBuilder extends StatelessWidget {
  const LiveNowBuilder({
    super.key,
    required this.gameId,
    required this.builder,
  });
  final String gameId;
  final Widget Function(BuildContext context, LiveNow? live) builder;

  @override
  Widget build(BuildContext context) {
    final feed = QuantlayLiveScope.maybeOf(context);
    if (feed == null || feed.preview || !(feed.liveFor(gameId)?.inPlay ?? false)) {
      return builder(context, null);
    }
    return ListenableBuilder(
      listenable: feed.liveSummaries,
      builder: (context, _) => builder(context, liveNowOf(context, gameId)),
    );
  }
}
