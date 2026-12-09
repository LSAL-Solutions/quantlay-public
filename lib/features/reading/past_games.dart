import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart';
import '../../theme.dart';
import '../../widgets/side_sheet.dart';
import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_controller.dart';
import '../homepage/slate_schedule.dart';
import '../live/game_result.dart';
import '../live/live_feed.dart';
import 'game_reading_repository.dart';

/// The game page's week, as a control: it opens every game with a
/// published reading, by week, newest first. A settled game stays on the
/// page until the week's cutover; after it, this is how it is reached.
class PastGamesControl extends StatelessWidget {
  const PastGamesControl({
    super.key,
    required this.week,
    required this.readings,
    required this.explorer,
    required this.onOpen,
    this.onWeek,
    this.ink,
  });
  final int week;
  final GameReadingRepository readings;
  final ExplorerController explorer;
  final ValueChanged<String> onOpen;

  /// Opens the week's own page (owner 2026-10-05, the board's "This week");
  /// without it the control opens the sheet of every week's games.
  final VoidCallback? onWeek;

  /// Set on a scene's sky (the game page's full-bleed hero): the control
  /// takes the sky's ink and the scene's capitals, as the scene's own words
  /// do.
  final Color? ink;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    return Semantics(
      button: true,
      label: onWeek == null
          ? 'Week $week. Open another game, this week or a past one.'
          : 'Week $week. Open the whole week.',
      excludeSemantics: true,
      child: InkWell(
        onTap: onWeek ?? () => showPastGames(
          context,
          readings: readings,
          explorer: explorer,
          current: explorer.requestedGameId,
          onOpen: onOpen,
        ),
        borderRadius: BorderRadius.circular(context.qlShapes.sm),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              if (ink case final ink?)
                Text(
                  'WEEK $week',
                  style: type[QTypeRole.scenePlace].copyWith(color: ink),
                )
              else
                Text('Week $week', style: type.kicker),
              Icon(
                onWeek == null ? Icons.expand_more : Icons.chevron_right,
                size: 18,
                color: ink ?? context.qlScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Every game with a reading, by week (newest first): a sheet on a phone, a
/// side sheet elsewhere. Choosing one opens it on the game page.
Future<void> showPastGames(
  BuildContext context, {
  required GameReadingRepository readings,
  required ExplorerController explorer,
  required ValueChanged<String> onOpen,
  String? current,
}) {
  Widget list(BuildContext sheet) => _PastGames(
    readings: readings,
    explorer: explorer,
    current: current,
    onOpen: (id) {
      Navigator.of(sheet).pop();
      onOpen(id);
    },
  );
  if (QCompact.of(context)) {
    return showQCompactSheet<void>(
      context,
      label: 'Games',
      tall: true,
      child: Builder(builder: list),
    );
  }
  return showQuantlaySideSheet<void>(
    context,
    label: 'Games',
    kicker: 'This week and past weeks',
    builder: list,
  );
}

class _PastGames extends StatefulWidget {
  const _PastGames({
    required this.readings,
    required this.explorer,
    required this.onOpen,
    this.current,
  });
  final GameReadingRepository readings;
  final ExplorerController explorer;
  final ValueChanged<String> onOpen;
  final String? current;
  @override
  State<_PastGames> createState() => _PastGamesState();
}

class _PastGamesState extends State<_PastGames> {
  /// The weeks shown open; null until the games are read.
  Set<int>? open;

  late final Future<(List<({String gameId, int week})>, List<ScheduleGame>)>
  games = () async {
    final rows = await widget.readings.rows();
    List<ScheduleGame> schedule;
    try {
      schedule = await widget.explorer.repository.schedule();
    } catch (_) {
      schedule = const [];
    }
    return (rows, schedule);
  }();

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final feed = QuantlayLiveScope.maybeOf(context);
    return FutureBuilder(
      future: games,
      builder: (context, read) {
        final data = read.data;
        if (data == null) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              read.hasError ? 'The games could not be read.' : 'Reading…',
              style: type.body,
            ),
          );
        }
        final (rows, schedule) = data;
        final byId = {for (final g in schedule) g.gameId: g};
        final weeks = <int, List<String>>{};
        for (final r in rows) {
          (weeks[r.week] ??= []).add(r.gameId);
        }
        final order = weeks.keys.toList()..sort((a, b) => b.compareTo(a));
        if (order.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Text('No game has a reading yet.', style: type.body),
          );
        }
        // One week open to start: the one holding the game on the page, else
        // the newest; the rest fold under their headers (owner 2026-09-30:
        // "collapse under week and make expandable for ease").
        open ??= {
          order.firstWhere(
            (w) => weeks[w]!.contains(widget.current),
            orElse: () => order.first,
          ),
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final w in order)
              _WeekSection(
                key: ValueKey('past-games-week-$w'),
                week: w,
                count: weeks[w]!.length,
                open: open!.contains(w),
                onToggle: () => setState(
                  () => open!.contains(w) ? open!.remove(w) : open!.add(w),
                ),
                children: [
                  for (final id
                      in (weeks[w]!..sort(
                        (a, b) =>
                            (byId[a]?.kickoff ?? DateTime(2100)).compareTo(
                              byId[b]?.kickoff ?? DateTime(2100),
                            ),
                      )))
                    _GameRow(
                      gameId: id,
                      game: byId[id],
                      result: GameResult.of(feed, id),
                      selected: id == widget.current,
                      onTap: () => widget.onOpen(id),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}

/// A week's header, a 48 row that opens and folds its games: the week, how
/// many games, and a chevron that turns. The games grow in and out by size,
/// never a fade.
class _WeekSection extends StatelessWidget {
  const _WeekSection({
    super.key,
    required this.week,
    required this.count,
    required this.open,
    required this.onToggle,
    required this.children,
  });
  final int week, count;
  final bool open;
  final VoidCallback onToggle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          expanded: open,
          label: 'Week $week, $count ${count == 1 ? 'game' : 'games'}',
          excludeSemantics: true,
          child: InkWell(
            onTap: onToggle,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: EdgeInsets.only(
                  top: context.qlSpacing.vertical(QSpace.tight),
                ),
                child: Row(
                  children: [
                    Text('Week $week', style: type.kicker),
                    const SizedBox(width: 8),
                    Text(
                      '$count ${count == 1 ? 'game' : 'games'}',
                      style: type.caption.copyWith(
                        color: context.qlScheme.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    AnimatedRotation(
                      turns: open ? .5 : 0,
                      duration: context.qlMotion,
                      child: const Icon(Icons.expand_more),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: context.qlMotion,
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: open
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: children,
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

class _GameRow extends StatelessWidget {
  const _GameRow({
    required this.gameId,
    required this.game,
    required this.result,
    required this.selected,
    required this.onTap,
  });
  final String gameId;
  final ScheduleGame? game;
  final GameResult result;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final parts = gameId.split('_');
    final away = game?.awayCode ?? (parts.length == 4 ? parts[2] : gameId);
    final home = game?.homeCode ?? (parts.length == 4 ? parts[3] : '');
    final state = result.over
        ? 'Final · $away ${result.away} – $home ${result.home}'
        : result.live
        ? 'Live'
        : game == null
        ? ''
        : SlateSchedule.kickoffLabel(game!.kickoff);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      selected: selected,
      minTileHeight: 48,
      title: Text('$away at $home', style: type.label),
      subtitle: state.isEmpty ? null : Text(state, style: type.caption),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
