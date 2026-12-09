import '../account/season_pass_sheet.dart';
import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart';
import '../../layout/spacing.dart';
import '../../theme.dart';
import '../../widgets/team_crest.dart';
import '../live/game_result.dart';
import '../live/live_counts.dart';
import '../live/live_feed.dart';
import '../live/live_game.dart';
import '../reading/game_reading.dart';
import '../reading/reading_sections.dart';
import 'live_picks.dart';
import 'picks.dart';

/// The reader's picks across games: each game's picks on a card under its
/// matchup, each pick with the count it was picked at and, once its game
/// settles, won, lost, push or void. The matchup takes the reader back to
/// the game. Nothing here is priced.
class PicksTracker extends StatefulWidget {
  const PicksTracker({
    super.key,
    required this.readingOf,
    required this.onOpenGame,
  });

  /// The published reading of a game, for its settlement; null when the game
  /// has none.
  final Future<GameReading?> Function(String gameId) readingOf;
  final ValueChanged<String> onOpenGame;
  @override
  State<PicksTracker> createState() => _PicksTrackerState();
}

class _PicksTrackerState extends State<PicksTracker> {
  final _readings = <String, Future<GameReading?>>{};
  Future<GameReading?> reading(String gameId) =>
      _readings.putIfAbsent(gameId, () => widget.readingOf(gameId));

  @override
  Widget build(BuildContext context) {
    final picks = PicksScope.maybeOf(context);
    if (picks == null) return const SizedBox.shrink();
    final type = context.qlType;
    final all = picks.all;
    if (all.isEmpty) {
      return ReadingCard(
        child: QColumn(
          crossAxisAlignment: CrossAxisAlignment.start,
          gap: QSpace.hair,
          children: [
            Text('No picks yet', style: type.label),
            Text(
              'Pick a side on any prop or game line and it lands here, across games. Each one settles with its game’s final: won, lost, push or void.',
              style: type.caption,
            ),
          ],
        ),
      );
    }
    // Games in the order of their latest pick, newest first.
    final games = <String, List<Pick>>{};
    for (final pick in all.reversed) {
      games.putIfAbsent(pick.gameId, () => []).add(pick);
    }
    return QColumn(
      key: const ValueKey('picks-tracker'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.snug,
      children: [
        Text(
          '${all.length} ${all.length == 1 ? 'pick' : 'picks'} · ${games.length} ${games.length == 1 ? 'game' : 'games'}',
          style: type.caption,
        ),
        for (final MapEntry(key: gameId, value: list) in games.entries)
          _GamePicks(
            key: ValueKey('picks-$gameId'),
            picks: list,
            reading: reading(gameId),
            onOpen: () => widget.onOpenGame(gameId),
            onRemove: picks.remove,
          ),
        if (picks.persistenceError case final error?)
          Text(error, style: type.caption),
      ],
    );
  }
}

class _GamePicks extends StatelessWidget {
  const _GamePicks({
    super.key,
    required this.picks,
    required this.reading,
    required this.onOpen,
    required this.onRemove,
  });
  final List<Pick> picks;
  final Future<GameReading?> reading;
  final VoidCallback onOpen;
  final ValueChanged<String> onRemove;
  @override
  Widget build(BuildContext context) {
    final feed = QuantlayLiveScope.maybeOf(context);
    final repo = feed?.liveSummaries;
    return FutureBuilder<GameReading?>(
      future: reading,
      builder: (context, read) => repo == null
          ? _card(context, read, feed)
          : ListenableBuilder(
              listenable: repo,
              builder: (context, _) => _card(context, read, feed),
            ),
    );
  }

  /// The game's picks: settled from the feed's final (board lines) and the
  /// final box score (props) the moment the game ends, with the reading's
  /// settlement as the backstop; while it is in play, each pick's count in
  /// 100 live sims, the ticket they make and the hold-or-cash-out check.
  Widget _card(
    BuildContext context,
    AsyncSnapshot<GameReading?> read,
    LiveFeedRepository? feed,
  ) {
    final type = context.qlType;
    final first = picks.first;
    final repo = feed?.liveSummaries;
    final entry = feed == null || feed.preview
        ? null
        : feed.liveFor(first.gameId);
    if (entry != null && repo != null) {
      repo.place(entry);
      if (entry.over) {
        repo.wantFinalState(entry);
      } else if (entry.inPlay) {
        repo.want(entry);
      }
    }
    final result = GameResult.of(feed, first.gameId);
    final settlement = pickSettlement(
      reading: read.data?.settlement,
      feedFinal: result.over ? result.score : null,
      finalState: repo?.finalStateOf(first.gameId),
      requireObservedEvidence: entry?.sourceKind == 'tensorlens_marginal',
    );
    final summary =
        settlement == null && (entry?.inPlay ?? false)
        ? repo?.summaryOf(first.gameId)
        : null;
    final ticket = summary == null
        ? null
        : liveTicket(picks: picks, summary: summary, repository: repo);
    String name(String code) =>
        read.data == null ? code : teamName(read.data!, code);
    final states = [for (final p in picks) pickState(p, settlement)];
    final won = states.where((s) => s == PickState.won).length;
    final lost = states.where((s) => s == PickState.lost).length;
    return ReadingCard(
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.tight,
        children: [
          Semantics(
            button: true,
            label: 'Open ${first.away} at ${first.home}',
            excludeSemantics: true,
            child: InkWell(
              onTap: onOpen,
              borderRadius: BorderRadius.circular(context.qlShapes.sm),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: QCompact.touch,
                ),
                child: Row(
                  spacing: 8,
                  children: [
                    QTeamCrest(first.away),
                    QTeamCrest(first.home),
                    Expanded(
                      child: QColumn(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        gap: QSpace.hair,
                        children: [
                          Text(
                            '${first.away} at ${first.home}',
                            style: type.label,
                          ),
                          // In play: the clock and the score under the
                          // matchup.
                          if (settlement == null && summary != null)
                            Text(
                              'Live · ${livePeriodWords(phase: summary.state.phase, period: summary.state.period, clockSeconds: summary.state.clockSeconds)} · '
                              '${summary.state.away ?? '—'}–${summary.state.home ?? '—'}',
                              style: type.kicker,
                            ),
                        ],
                      ),
                    ),
                    if (settlement != null || summary == null)
                      Text(
                        settlement == null
                            ? 'Open'
                            : 'Final ${settlement.away}–${settlement.home}',
                        style: type.caption,
                      ),
                    Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: context.qlScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (ticket != null) ...[
            for (final leg in ticket.legs)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Expanded(
                    child: LivePickRow(
                      leg: leg,
                      soFar: legSoFarWords(leg.pick, summary!, name: name),
                      sentence: true,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove pick',
                    onPressed: () => onRemove(leg.pick.id),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                ],
              ),
            if (ticket.legs.length > 1) LiveTicketCard(ticket: ticket),
            HoldOrCashOut(ticket: ticket),
          ] else
            for (final (i, pick) in picks.indexed)
              _PickRow(
                pick: pick,
                state: states[i],
                onRemove: () => onRemove(pick.id),
              ),
          if (settlement != null && won + lost > 0)
            Text(
              '$won of ${won + lost} settled ${won + lost == 1 ? 'pick' : 'picks'} won.',
              style: type.caption,
            ),
        ],
      ),
    );
  }
}

class _PickRow extends StatelessWidget {
  const _PickRow({
    required this.pick,
    required this.state,
    required this.onRemove,
  });
  final Pick pick;
  final PickState state;
  final VoidCallback onRemove;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType, scheme = context.qlScheme;
    final (words, icon, ink) = switch (state) {
      PickState.open => ('Open', null, scheme.onSurfaceVariant),
      PickState.won => ('Won', Icons.check, scheme.onSurface),
      PickState.lost => ('Lost', Icons.close, scheme.onSurfaceVariant),
      PickState.push => ('Push', null, scheme.onSurfaceVariant),
      PickState.voided => ('Void', null, scheme.onSurfaceVariant),
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      spacing: 8,
      children: [
        Expanded(
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.start,
            gap: QSpace.hair,
            children: [
              Text(pick.label, style: type.body),
              Text(
                '${pick.chanceWords}${pick.source == PickSource.ticket ? ' · from a ticket' : ''}',
                style: type.caption,
              ),
            ],
          ),
        ),
        Semantics(
          label: 'State: $words',
          excludeSemantics: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              if (icon != null) Icon(icon, size: 18, color: ink),
              Text(words, style: type.label.copyWith(color: ink)),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Remove pick',
          onPressed: onRemove,
          icon: const Icon(Icons.remove_circle_outline),
        ),
      ],
    );
  }
}

/// What the conversation's add button offers: a ticket's legs (once the
/// ticket reader is connected), a side picked on any prop, and the picks
/// themselves.
Future<void> showAddToPicks(BuildContext context) async {
  // Saved picks come with the Season Pass.
  if (!await seasonPassAllows(
        context,
        reason: 'Saved picks come with the Season Pass.',
      ) ||
      !context.mounted) {
    return;
  }
  return _showAddToPicks(context);
}

Future<void> _showAddToPicks(BuildContext context) {
  final open = PicksLauncher.maybeOf(context);
  final picks = PicksScope.maybeOf(context);
  final count = picks?.all.length ?? 0;
  final games = {for (final p in picks?.all ?? const <Pick>[]) p.gameId}.length;
  Widget body(BuildContext sheet) => Column(
    key: const ValueKey('add-to-picks'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text('Add to your picks', style: sheet.qlText.titleLarge),
      const SizedBox(height: 8),
      const ListTile(
        key: ValueKey('add-ticket'),
        enabled: false,
        contentPadding: EdgeInsets.zero,
        leading: Icon(Icons.document_scanner_outlined),
        title: Text('Read a ticket photo'),
        subtitle: Text(
          'Reads each leg off your ticket, binds it to its line and tracks it here. The ticket reader is not connected yet.',
        ),
      ),
      ListTile(
        key: const ValueKey('add-from-prop'),
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.touch_app_outlined),
        title: const Text('Pick a side on a prop or a game line'),
        subtitle: const Text(
          'On any game, open a prop and choose over or under, or pick a spread, winner or total under the game’s lines.',
        ),
        onTap: () => Navigator.pop(sheet),
      ),
      ListTile(
        key: const ValueKey('add-open-picks'),
        contentPadding: EdgeInsets.zero,
        enabled: open != null,
        leading: const Icon(Icons.checklist),
        title: const Text('Your picks'),
        subtitle: Text(
          count == 0
              ? 'None yet'
              : '$count ${count == 1 ? 'pick' : 'picks'} across $games ${games == 1 ? 'game' : 'games'}',
        ),
        onTap: () {
          Navigator.pop(sheet);
          open?.call();
        },
      ),
    ],
  );
  return QCompact.of(context)
      ? showQCompactSheet<void>(
          context,
          label: 'Add to your picks',
          fit: true,
          child: Builder(builder: body),
        )
      : showDialog<void>(
          context: context,
          builder: (dialog) => Dialog(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Builder(builder: body),
              ),
            ),
          ),
        );
}
