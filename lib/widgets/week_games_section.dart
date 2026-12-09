import 'package:flutter/material.dart';

import '../backend/backend_record.dart';
import '../features/live/live_feed.dart';
import '../features/review/placement.dart';
import '../features/walkthrough/reading_guide.dart';
import 'week_cutover_strip.dart';

/// The week block: the week the slate is on, as one strip (WEEK CUTOVER).
/// It renders from the feed's week entry as the page holds it: only facts
/// move it (a game under way, the last final linking, next week's forecasts
/// existing, the 72-hour ceiling), and the page takes a new week only on
/// load or on return. The entry is the week's one resolver: while the feed
/// serves none, the page shows no week block rather than a reading of its
/// own.
class WeekGamesSection extends StatefulWidget {
  const WeekGamesSection({
    super.key,
    required this.entry,
    required this.onOpenGame,
    required this.onSettlementGame,
    this.record,
    this.quiet = false,
  });

  /// The week the page shows.
  final WeekEntry entry;

  /// A game still to be played opens on the Games page; a final opens its
  /// settled game page. A published game need not be a saved bundle, so
  /// games are named by id.
  final ValueChanged<String> onOpenGame, onSettlementGame;

  /// The forecast record, for where each final landed in its forecast.
  final BackendRecord? record;

  /// The game page's live tracker ([WeekCutoverStrip.quiet]).
  final bool quiet;

  @override
  State<WeekGamesSection> createState() => _WeekGamesSectionState();
}

class _WeekGamesSectionState extends State<WeekGamesSection> {
  /// Where each final landed in its pregame forecast, by game, and the
  /// final it was read for: a corrected score reads again.
  final placements = <String, Placement>{};
  final versions = <String, String>{};

  /// Reads where every settled final landed: four quantiles of its forecast's
  /// margin per game, never the forecast itself. A game without a pregame
  /// forecast places nothing.
  void settle(WeekEntry entry, List<LiveScore> scores) {
    final record = widget.record;
    if (record == null) return;
    for (final g in entry.games) {
      if (g.state != WeekGameState.settled) continue;
      final score = scores.where((s) => s.gameId == g.gameId).firstOrNull;
      final home = score?.homeScore, away = score?.awayScore;
      if (score == null || home == null || away == null) continue;
      final version = '$home:$away';
      if (versions[g.gameId] == version) continue;
      versions[g.gameId] = version;
      record
          .placement(g.gameId, home - away)
          .then((placement) {
            if (!mounted || versions[g.gameId] != version || placement == null) return;
            setState(() => placements[g.gameId] = placement);
          })
          .catchError((Object _) {
            versions.remove(g.gameId);
          });
    }
  }

  @override
  Widget build(BuildContext context) {
    final feed = QuantlayLiveScope.maybeOf(context);
    final scores = feed?.preview == true
        ? const <LiveScore>[]
        : feed?.scores ?? const <LiveScore>[];
    final entry = widget.entry;
    settle(entry, scores);
    return ReadingRegion(
      topic: ReadingTopics.slate,
      child: WeekCutoverStrip(
        key: ValueKey('week-${entry.season}-${entry.week}-strip'),
        entry: entry,
        scores: scores,
        placements: {
          for (final g in entry.games) g.gameId: ?placements[g.gameId],
        },
        onOpen: widget.onOpenGame,
        onSettlement: widget.onSettlementGame,
        quiet: widget.quiet,
      ),
    );
  }
}
