import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart';
import '../../layout/spacing.dart';
import '../../theme.dart';
import '../../widgets/team_identity_mark.dart';
import '../../widgets/tactile_finish.dart';
import '../workspace/analyst_controller.dart';
import '../workspace/game_brief.dart';
import '../workspace/workspace_data.dart';
import 'player_directory_data.dart';

/// List content for the existing GameBriefSheet, not a separate sheet or
/// route. Grouped, not sorted-and-labelled: one header per team, football
/// order inside, the qualifiers true of every row said once at the top.
class PlayerDirectoryList extends StatefulWidget {
  const PlayerDirectoryList({
    super.key,
    required this.analyst,
    required this.brief,
    required this.onSelect,
  });
  final WorkspaceAnalyst analyst;
  final GameBriefController brief;
  final ValueChanged<WorkspacePlayer> onSelect;
  @override
  State<PlayerDirectoryList> createState() => _PlayerDirectoryListState();
}

class _PlayerDirectoryListState extends State<PlayerDirectoryList> {
  late final search = TextEditingController(text: widget.brief.playerSearch);
  late final scroll = ScrollController(
    initialScrollOffset: widget.brief.playerListOffset,
  )..addListener(savePosition);
  void savePosition() => widget.brief.playerListOffset = scroll.offset;
  @override
  void dispose() {
    search.dispose();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final facts = widget.analyst.facts;
    if (facts == null) {
      return const Center(child: Text('Player records are unavailable.'));
    }
    final c = widget.analyst.explorer;
    final all = playerLines(facts, c);
    final byGap = widget.brief.playerSortByGap;
    final groups = playerSheet(
      facts,
      c,
      byGap: byGap,
      query: search.text,
      entries: all,
    );
    final withLines = all.where((r) => r.hasLine).length;
    final tails = all.where((r) => r.tail).length;
    final compared = all.where((r) => r.hasLine && r.gap != null).length;
    final sample = all.any((r) => r.gap?.isMock == true);
    final type = context.qlType, space = context.qlSpacing;
    // What is true of every row belongs here, once: the count, the range
    // every saved line sits in, and the synthetic-price flag.
    final summary = [
      '${all.length} PLAYERS',
      '$withLines WITH SAVED LINES',
      if (withLines > 0 && compared == withLines)
        tails == 0
            ? 'ALL INSIDE THE USUAL RANGE'
            : '$tails OUTSIDE THE USUAL RANGE',
    ].join(' · ');
    return QTeamIdentityScope(
      teams: groups.map((g) => g.team.code).toList(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: space.cardPadding,
            child: QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.tight,
              children: [
                TextField(
                  key: const ValueKey('player-sheet-search'),
                  controller: search,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    labelText: 'Search players',
                    floatingLabelBehavior: FloatingLabelBehavior.never,
                  ),
                  onChanged: (value) {
                    widget.brief.playerSearch = value;
                    widget.brief.playerListOffset = 0;
                    if (scroll.hasClients) scroll.jumpTo(0);
                    setState(() {});
                  },
                ),
                Text(
                  summary,
                  key: const ValueKey('player-sheet-summary'),
                  style: type.metadata,
                ),
                if (sample) ...[
                  Text(
                    'SAMPLE BAND',
                    key: const ValueKey('player-sheet-sample-band'),
                    style: type.kicker.copyWith(
                      color: QuantlaySurfaces.of(context).focus,
                    ),
                  ),
                  Text(
                    'Every gap figure here is measured against a number we generated.',
                    style: type.caption,
                  ),
                ],
                // The gap is available as a sort, never as the default.
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TactileSegmentedButton<bool>(
                    key: const ValueKey('player-sheet-sort'),
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: false, label: Text('By position')),
                      ButtonSegment(value: true, label: Text('By gap')),
                    ],
                    selected: {byGap},
                    onSelectionChanged: (v) {
                      widget.brief.playerSortByGap = v.single;
                      setState(() {});
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: CustomScrollView(
              key: const PageStorageKey('player-sheet-list'),
              controller: scroll,
              slivers: [
                if (groups.isEmpty)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('No players match this search.'),
                    ),
                  ),
                for (final group in groups) ...[
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: _GroupHeader(
                      context,
                      '${group.team.name.toUpperCase()} · ${group.home ? 'HOME' : 'AWAY'}',
                    ),
                  ),
                  for (final position in group.positions) ...[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          space.cardPadding.left,
                          space.vertical(
                            QCompact.of(context) ? QSpace.snug : QSpace.base,
                          ),
                          space.cardPadding.right,
                          space.vertical(QSpace.hair),
                        ),
                        child: Text(
                          positionName(position.position).toUpperCase(),
                          style: type.metadata,
                        ),
                      ),
                    ),
                    SliverList.builder(
                      itemCount: position.entries.length,
                      itemBuilder: (context, index) => _PlayerRow(
                        entry: position.entries[index],
                        onTap: () =>
                            widget.onSelect(position.entries[index].player),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Existing player row. A posted line only admits the player; it does not
/// replace the site's numerical reading with a bookmaker price or threshold.
class _PlayerRow extends StatelessWidget {
  const _PlayerRow({required this.entry, required this.onTap});
  final PlayerDirectoryEntry entry;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = entry.player, type = context.qlType, scheme = context.qlScheme;
    final active = entry.hasLine;
    final quiet = scheme.onSurfaceVariant;
    final image = p.image?['path'] as String?;
    final compact = QCompact.of(context);
    return ListTile(
      key: ValueKey('player-sheet-row:${p.id}'),
      onTap: onTap,
      // A phone reads the roster as a list: dense rows on the search field's
      // edge, no card's worth of air above and below each name.
      dense: compact,
      visualDensity: compact ? VisualDensity.compact : null,
      minVerticalPadding: compact ? context.qlSpacing.vertical(QSpace.hair) : null,
      contentPadding: compact
          ? EdgeInsets.symmetric(horizontal: context.qlSpacing.cardPadding.left)
          : context.qlSpacing.cardPadding,
      leading: QTeamAvatar(
        teamCode: p.teamCode,
        size: 28,
        child: image != null
            ? Image.asset(
                image,
                fit: BoxFit.contain,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) =>
                    Text(p.initials, style: type.metadata),
              )
            : Text(p.initials, style: type.metadata),
      ),
      title: Text(
        p.name,
        style: type.labelMultiline.copyWith(color: active ? null : quiet),
      ),
      subtitle: active
          ? QColumn(
              crossAxisAlignment: CrossAxisAlignment.start,
              gap: QSpace.hair,
              children: [
                Text(
                  entry.reading.lineLabel.isEmpty
                      ? entry.reading.metadata
                      : entry.reading.lineLabel,
                  style: type.metadata,
                ),
                if (entry.tail)
                  Text('Outside the usual range', style: type.caption),
              ],
            )
          : Text(entry.lineStatus, style: type.metadata.copyWith(color: quiet)),
      trailing: !active || entry.reading.perHundred == null
          ? null
          : QColumn(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              gap: QSpace.hair,
              children: [
                Text(
                  '${entry.reading.perHundred} / 100',
                  style: type.data.copyWith(
                    color: QuantlayChartTheme.of(context).accent,
                  ),
                ),
                if (entry.gap != null)
                  Text(
                    '${entry.gap!.gapPoints >= 0 ? '+' : '−'}${entry.gap!.gapPoints.abs().round()} gap',
                    style: type.metadata,
                  ),
              ],
            ),
    );
  }
}

class _GroupHeader extends SliverPersistentHeaderDelegate {
  _GroupHeader(this.context, this.label);
  final BuildContext context;
  final String label;
  @override
  double get maxExtent => math.max(
    44,
    MediaQuery.textScalerOf(context).scale(context.qlType.label.fontSize!) *
        2.6,
  );
  @override
  double get minExtent => maxExtent;
  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => Container(
    alignment: Alignment.centerLeft,
    padding: EdgeInsets.symmetric(
      horizontal: context.qlSpacing.horizontal(QSpace.roomy),
    ),
    color: context.qlScheme.surfaceContainerLow,
    child: Text(label, style: context.qlType.kicker),
  );
  @override
  bool shouldRebuild(_GroupHeader old) =>
      old.label != label || old.context != context;
}
