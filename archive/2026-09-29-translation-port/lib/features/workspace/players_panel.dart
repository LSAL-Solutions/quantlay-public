import '../walkthrough/reading_guide.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../layout/compact_layout.dart';

import '../../theme.dart';
import '../../layout/spacing.dart';
import '../../widgets/player_portrait.dart';
import '../../widgets/team_identity_mark.dart';
import '../../widgets/surface.dart';
import '../../widgets/tactile_finish.dart';
import '../../widgets/quantlay_carousel.dart';
import '../loading/loading_surface.dart';
import '../players/player_directory_data.dart';
import '../players/player_portrait_reading.dart';
import '../state/state_words.dart';
import 'aligned_workspace_row.dart';
import 'analyst_controller.dart';
import 'workspace_data.dart';
import 'workspace_panel.dart';

/// Three cards per team in the existing frame; all players stay in the sheet.
class PlayersPanel extends StatelessWidget {
  const PlayersPanel({
    super.key,
    required this.analyst,
    required this.onSelect,
    this.onAllPlayers,
    this.onContentChanged,
    this.vertical = false,
  });
  final WorkspaceAnalyst analyst;
  final ValueChanged<WorkspacePlayer> onSelect;
  final VoidCallback? onAllPlayers, onContentChanged;

  /// The phone's block at any width: the lead over its snapping rows, with
  /// the team filter. Given a height to fill, its rows take the rest.
  final bool vertical;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([analyst, analyst.explorer]),
    builder: (context, _) {
      final phone = MediaQuery.sizeOf(context).width < 760;
      final facts = analyst.facts;
      if (facts == null) {
        // Facts on their way wear the page's loading treatment, and a call
        // that threw is the Loading board's failed state, both in the
        // block's own footprint. Only facts that came back empty are the
        // block's nothing.
        if (analyst.factsLoading || analyst.factsFailed) {
          return ReadingRegion(
            topic: ReadingTopics.players,
            child: LoadingSurface(
              label: 'Players',
              height: QCompact.of(context) ? 300 : 320,
              layout: SkeletonLayout.players,
              error: analyst.factsFailed ? LoadWords.failed : null,
              onRetry: analyst.refreshFacts,
            ),
          );
        }
        // Nothing on this card to explain: no help.
        return const WorkspacePanel(
          reading: ReadingTopics.players,
          showHelp: false,
          title: Text('Player records are unavailable.'),
        );
      }
      final entries = playerDirectory(facts, analyst.explorer);
      final sheetCount = playerLines(facts, analyst.explorer, recorded: entries).length;
      final entity = analyst.explorer.selectedDefinition?.entity;
      final selected = entries.any((e) => e.player.id == entity)
          ? entity
          : null;
      // Keep the site's existing compact and desktop treatments; the roster
      // is never filtered by line, price or comparison-band availability.
      final compact = QCompact.of(context);
      if (compact || vertical) {
        final lead = <PlayerDirectoryEntry>[
          for (final team in [facts.away, facts.home])
            ...entries.where((e) => e.player.teamCode == team.code).take(3),
        ];
        final rest = entries
            .where((e) => !lead.any((l) => l.player.id == e.player.id))
            .toList();
        return CompactPlayersBlock(
          key: ValueKey('players-compact:${facts.bundle.snapshotKey}'),
          padding: compact ? context.qlSpacing.horizontal(QSpace.base) : null,
          lead: lead,
          rest: rest,
          total: sheetCount,
          status: PlayerLinesStatus(facts: facts, entries: entries),
          away: facts.away,
          home: facts.home,
          selected: selected,
          onSelect: onSelect,
          onAllPlayers: onAllPlayers,
        );
      }
      final shown = <String>{};
      Widget team(WorkspaceTeam team, bool home) {
        final top = entries
            .where((e) => e.player.teamCode == team.code)
            .take(3)
            .toList();
        shown.addAll(top.map((e) => e.player.id));
        return QColumn(
          key: ValueKey('player-team:${team.code}'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          gap: phone ? QSpace.tight : QSpace.snug,
          children: [
            Text(
              '${team.name} · ${home ? 'Home' : 'Away'}',
              style: context.qlType.labelMultiline,
            ),
            if (top.isNotEmpty)
              QRow(
                crossAxisAlignment: CrossAxisAlignment.start,
                gap: QSpace.tight,
                children: [
                  for (var i = 0; i < 3; i++)
                    Expanded(
                      child: i >= top.length
                          ? const SizedBox()
                          : Align(
                              alignment: Alignment.topCenter,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 152,
                                ),
                                child: PlayerReadingCard(
                                  reading: top[i].reading,
                                  home: home,
                                  team: team.name,
                                  variation: i,
                                  selected: selected,
                                  onSelect: onSelect,
                                ),
                              ),
                            ),
                    ),
                ],
              ),
          ],
        );
      }

      return WorkspacePanel(
        padding: phone ? context.qlSpacing.horizontal(QSpace.base) : null,
        reading: ReadingTopics.players,
        // The heading treatment every card has.
        titleGap: QSpace.snug,
        title: Text('PLAYERS', style: context.qlType.kicker),
        child: QColumn(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Saved player lines from the full forecast. Open a player to explore your current question.',
              style: context.qlType.caption,
            ),
            // The theme's layered card: the heading on the band, the roster
            // on a recessed paper inset.
            QSurface(
              role: QSurfaceRole.sheet,
              padding: phone
                  ? EdgeInsets.all(context.qlSpacing.horizontal(QSpace.base))
                  : context.qlSpacing.sheetPadding,
              child: QTeamIdentityScope(
                teams: [facts.away.code, facts.home.code],
                child: LayoutBuilder(
                builder: (context, box) {
                  final away = team(facts.away, false),
                      home = team(facts.home, true);
                  final rest = entries
                      .where((e) => !shown.contains(e.player.id))
                      .toList();
                  return QColumn(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (MediaQuery.sizeOf(context).width < 900 ||
                          box.maxWidth < 620)
                        QColumn(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          gap: phone ? QSpace.base : QSpace.roomy,
                          children: [away, home],
                        )
                      else
                        QRow(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: away),
                            Expanded(
                              child: Container(
                                padding: EdgeInsetsDirectional.only(
                                  start: context.qlSpacing.horizontal(
                                    QSpace.base,
                                  ),
                                ),
                                decoration: BoxDecoration(
                                  border: Border(
                                    left: BorderSide(
                                      color: context.qlScheme.outlineVariant,
                                    ),
                                  ),
                                ),
                                child: home,
                              ),
                            ),
                          ],
                        ),
                      const Divider(),
                      if (rest.isNotEmpty)
                        Text(
                          'Also recorded: ${rest.take(6).map((e) => e.player.name).join(', ')}${rest.length > 6 ? ' and ${rest.length - 6} more' : ''}.',
                          style: context.qlType.caption,
                        ),
                      PlayerLinesStatus(facts: facts, entries: entries),
                      Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton(
                          onPressed: onAllPlayers,
                          child: Text('All $sheetCount players →'),
                        ),
                      ),
                    ],
                  );
                },
              ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// One status in the existing footer. Never a spinner for absent data and never
/// a proxy for whether a probability or a book quote has been admitted.
class PlayerLinesStatus extends StatelessWidget {
  const PlayerLinesStatus({
    super.key,
    required this.facts,
    required this.entries,
  });
  final WorkspaceFacts facts;
  final List<PlayerDirectoryEntry> entries;
  @override
  Widget build(BuildContext context) {
    final delivery = facts.playerLineDelivery;
    final message = delivery.message(
      players: entries.length,
      withLines: entries.where((e) => e.hasLine).length,
      withPrices: entries.where((e) => e.hasLine && e.hasPrice).length,
    );
    return QColumn(
      key: const ValueKey('player-lines-status'),
      crossAxisAlignment: CrossAxisAlignment.start,
      gap: QSpace.hair,
      children: [
        if (delivery.readout case final readout?)
          Semantics(
            liveRegion: true,
            child: Text(
              readout,
              key: const ValueKey('player-lines-progress'),
              style: context.qlType.data,
            ),
          ),
        if (message != null) Text(message, style: context.qlType.caption),
      ],
    );
  }
}

/// Compact: the card's heading, as every card's, with a team filter at its
/// end; the lead and its rows, the players also recorded, and the counted
/// footer.
class CompactPlayersBlock extends StatefulWidget {
  const CompactPlayersBlock({
    super.key,
    required this.lead,
    required this.rest,
    required this.total,
    required this.away,
    required this.home,
    required this.selected,
    required this.onSelect,
    this.onAllPlayers,
    this.status,
    this.padding,
  });

  final Widget? status;

  /// The card's padding: the phone's margin, or the card's own.
  final double? padding;
  final List<PlayerDirectoryEntry> lead, rest;
  final int total;
  final WorkspaceTeam away, home;
  final String? selected;
  final ValueChanged<WorkspacePlayer> onSelect;
  final VoidCallback? onAllPlayers;
  @override
  State<CompactPlayersBlock> createState() => _CompactPlayersBlockState();
}

class _CompactPlayersBlockState extends State<CompactPlayersBlock> {
  /// The team in the filter; none means both sides.
  String? team;
  @override
  Widget build(BuildContext context) {
    final shown = team == null
        ? widget.lead
        : widget.lead.where((e) => e.player.teamCode == team).toList();
    final filterStyle = QCompactControlTheme.segmented(context);
    final gap = QuantlaySpacing.of(context).vertical(QSpace.base);
    // The heading treatment every card has: the kicker on the band, pinning
    // beneath the page's chrome while the card is read, the filter at its
    // end and the reading help after it. Any height the card is given
    // beyond its own goes to the roster's sheet.
    return WorkspacePanel(
      padding: widget.padding,
      reading: ReadingTopics.players,
      titleGap: QSpace.snug,
      fillBody: true,
      title: Row(
        children: [
          Expanded(child: Text('PLAYERS', style: context.qlType.kicker)),
          const SizedBox(width: QCompact.gap),
          TactileSegmentedButton<String>(
            key: const ValueKey('players-team-filter'),
            style: filterStyle,
            emptySelectionAllowed: true,
            showSelectedIcon: false,
            segments: [
              for (final t in [widget.away, widget.home])
                ButtonSegment(value: t.code, label: Text(t.code)),
            ],
            selected: {?team},
            onSelectionChanged: (value) =>
                setState(() => team = value.firstOrNull),
          ),
        ],
      ),
      child: FillColumn(
      grow: 1,
      gap: gap,
      children: [
        Text(
          'Saved player lines from the full forecast. Open a player to explore your current question.',
          style: context.qlType.caption,
        ),
        // The theme's layered card, as on the wide page: the heading on the
        // band, the roster on a recessed paper inset. The portrait's ground
        // is the band's own colour, so only against the sheet does it show.
        QSurface(
          role: QSurfaceRole.sheet,
          padding: EdgeInsets.all(context.qlSpacing.horizontal(QSpace.base)),
          // ... and in the sheet, to the rows beneath the lead.
          child: FillColumn(
            grow: shown.isNotEmpty ? 0 : -1,
            gap: gap,
            children: [
              if (shown.isNotEmpty)
                PlayersLeadList(
                  key: ValueKey('players-lead:${team ?? 'all'}'),
                  entries: shown,
                  homeCode: widget.home.code,
                  selected: widget.selected,
                  onSelect: widget.onSelect,
                ),
              if (widget.rest.isNotEmpty)
                Text(
                  'Also recorded: ${widget.rest.take(6).map((e) => e.player.name).join(', ')}${widget.rest.length > 6 ? ' and ${widget.rest.length - 6} more' : ''}.',
                  style: context.qlType.caption,
                ),
              if (widget.status != null) widget.status!,
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton(
                  onPressed: widget.onAllPlayers,
                  child: Text('All ${widget.total} players →'),
                ),
              ),
            ],
          ),
        ),
      ],
      ),
    );
  }
}

/// Compact: one player at portrait size with the finding in words, the rest
/// as rows with initials that scroll in a window beneath, snapping one row
/// at a time. The row at the top is the lead: scrolling, tapping a row and
/// the arrow keys all move it, swapping the portrait, the arc and the
/// sentence in a 180 ms crossfade; tapping the lead opens the player. Under
/// reduced motion the image cuts, and the sentence is a live region.
class PlayersLeadList extends StatefulWidget {
  const PlayersLeadList({
    super.key,
    required this.entries,
    required this.homeCode,
    required this.selected,
    required this.onSelect,
  });
  final List<PlayerDirectoryEntry> entries;
  final String homeCode;
  final String? selected;
  final ValueChanged<WorkspacePlayer> onSelect;
  static const swap = Duration(milliseconds: 180);

  /// One row's extent in the list, and how many rows the window shows.
  static const rowExtent = 44.0, windowRows = 3;
  @override
  State<PlayersLeadList> createState() => _PlayersLeadListState();
}

class _PlayersLeadListState extends State<PlayersLeadList> {
  /// The list scrolls under the fixed portrait; the row snapped to the top
  /// holds the focus and is the lead.
  final scroll = ScrollController();
  final focus = FocusNode(debugLabel: 'Players list');
  int focused = 0;

  PlayerDirectoryEntry get lead =>
      widget.entries[focused.clamp(0, widget.entries.length - 1)];

  @override
  void initState() {
    super.initState();
    focused = math.max(
      0,
      widget.entries.indexWhere((e) => e.player.id == widget.selected),
    );
    scroll.addListener(scrolled);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && scroll.hasClients && focused > 0) {
        scroll.jumpTo(focused * PlayersLeadList.rowExtent);
      }
    });
  }

  @override
  void dispose() {
    scroll.removeListener(scrolled);
    scroll.dispose();
    focus.dispose();
    super.dispose();
  }

  void scrolled() {
    if (!scroll.hasClients) return;
    final next = (scroll.offset / PlayersLeadList.rowExtent).round().clamp(
      0,
      widget.entries.length - 1,
    );
    if (next != focused) setState(() => focused = next);
  }

  /// Tap, arrow keys and scroll all drive the same focus: the row comes to
  /// the top of the window and becomes the lead.
  void go(int index) {
    final target =
        index.clamp(0, widget.entries.length - 1) * PlayersLeadList.rowExtent;
    if (!scroll.hasClients) return;
    if (QuantlayCarouselTheme.reducedMotion(context)) {
      scroll.jumpTo(target);
    } else {
      scroll.animateTo(
        target,
        duration: PlayersLeadList.swap,
        curve: Curves.easeOutCubic,
      );
    }
  }

  KeyEventResult keyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      go(focused + 1);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      go(focused - 1);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.space) {
      widget.onSelect(lead.player);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final current = lead;
    final p = current.player, reading = current.reading;
    final variation = widget.entries.indexOf(current) % 3;
    final colors = PlayerPortraitColors.of(
      context,
      p.teamCode,
      variation: variation,
      muted: !reading.hasLine,
    );
    final reduced = QuantlayCarouselTheme.reducedMotion(context);
    final marker = playerPortraitMarker(context);
    final surfaces = QuantlaySurfaces.of(context);
    const portraitWidth = 112.0, portraitHeight = 128.0;
    Widget portrait() => Semantics(
      key: ValueKey('players-lead-portrait:${p.id}'),
      button: true,
      label: 'View ${p.name}. ${reading.sentence}',
      excludeSemantics: true,
      child: SizedBox(
        width: portraitWidth,
        height: portraitHeight,
        child: QCarouselSurface(
          selected: widget.selected == p.id,
          cardCorners: playerCardCorners,
          surfaceColor: colors.tint,
          selectionColor: colors.tint,
          selectedInk: colors.ink,
          onTap: () => widget.onSelect(p),
          previewBuilder: (_, _) => const SizedBox.shrink(),
          builder: (context, ink) => LayoutBuilder(
            builder: (context, bounds) => CustomPaint(
              foregroundPainter: PortraitProbabilityArc(
                reading.chance,
                colors.arc,
                playerCardCorners(bounds.maxWidth),
              ),
              child: PlayerPortrait(
                name: p.name,
                teamCode: p.teamCode,
                image: p.image?['path'] as String?,
                position: p.position,
                variation: variation,
                background: colors.tint,
                framed: false,
                padding: EdgeInsets.zero,
              ),
            ),
          ),
        ),
      ),
    );
    // The lead's slot is as tall as the tallest lead it can hold, measured
    // once across the roster, so choosing a player swaps what is in the slot
    // and never moves the rows beneath a reader.
    Widget slot(Widget child) => LayoutBuilder(
      builder: (context, box) {
        final width = math.max(1.0, box.maxWidth - portraitWidth - 14);
        final type = context.qlType;
        double measure(String text, TextStyle style, {int? lines}) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: lines,
            ellipsis: lines == null ? null : '…',
          )..layout(maxWidth: width);
          final height = painter.height;
          painter.dispose();
          return height;
        }

        var tallest = portraitHeight;
        for (final e in widget.entries) {
          tallest = math.max(
            tallest,
            measure(e.player.name, type.headline, lines: 1) +
                4 +
                measure(e.reading.metadata, type.metadata, lines: 2) +
                8 +
                measure(e.reading.sentence, type.labelMultiline),
          );
        }
        return SizedBox(height: tallest, child: child);
      },
    );
    return QTeamIdentityScope(
      teams: widget.entries.map((e) => e.player.teamCode).toList(),
      // Any height beyond the list's own lengthens the rows' window.
      child: FillColumn(
      key: const ValueKey('players-lead-list'),
      grow: 2,
      children: [
        slot(Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedSwitcher(
              duration: reduced ? Duration.zero : PlayersLeadList.swap,
              child: portrait(),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: AnimatedSwitcher(
                duration: reduced ? Duration.zero : PlayersLeadList.swap,
                child: Column(
                  key: ValueKey('players-lead-text:${p.id}'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      p.name,
                      style: context.qlType.headline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      reading.metadata,
                      style: context.qlType.metadata,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        reading.sentence,
                        style: context.qlType.labelMultiline,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        )),
        const SizedBox(height: QCompact.gap),
        // The rows scroll in their own window and snap one row at a time;
        // the row at the top is the lead. A tap brings a row to the top and
        // opens the player, as the desktop cards do.
        Focus(
          focusNode: focus,
          onKeyEvent: keyEvent,
          child: SizedBox(
            key: const ValueKey('players-lead-rows'),
            height: PlayersLeadList.rowExtent * PlayersLeadList.windowRows,
            // Room after the last row for it to reach the top, however
            // tall the window is.
            child: LayoutBuilder(
            builder: (context, window) => ListView.builder(
              controller: scroll,
              physics: _RowSnapPhysics(extent: PlayersLeadList.rowExtent),
              itemExtent: PlayersLeadList.rowExtent,
              padding: EdgeInsets.only(
                bottom: math.max(
                  0,
                  window.maxHeight - PlayersLeadList.rowExtent,
                ),
              ),
              itemCount: widget.entries.length,
              itemBuilder: (context, i) {
                final e = widget.entries[i];
                final isLead = i == focused;
                return Semantics(
                  button: true,
                  selected: isLead,
                  label: '${e.player.name}. ${e.reading.sentence}',
                  child: InkWell(
                    key: ValueKey('players-lead-row:${e.player.id}'),
                    onTap: () {
                      go(i);
                      widget.onSelect(e.player);
                    },
                    borderRadius: BorderRadius.circular(context.qlShapes.sm),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: ExcludeSemantics(
                        child: Row(
                          children: [
                            QTeamAvatar(
                              teamCode: e.player.teamCode,
                              size: 32,
                              child: Text(
                                e.player.initials,
                                style: context.qlType.metadata,
                              ),
                            ),
                            const SizedBox(width: 10),
                            // A name is identity: one weight on every row.
                            // The lead is the row at the top of the window.
                            Expanded(
                              child: Text(
                                [e.player.name, if (e.reading.lineLabel.isNotEmpty) e.reading.lineLabel.toLowerCase()].join(' · '),
                                style: context.qlType.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              e.reading.readout,
                              style: e.reading.chance == null
                                  ? context.qlType.caption
                                  : context.qlType.data.copyWith(color: marker),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            ),
          ),
        ),
        Divider(height: QCompact.gap, color: surfaces.rule),
      ],
      ),
    );
  }
}

/// The rows never rest between two of them: a release or a fling lands on
/// the nearest row boundary, in the direction of travel.
class _RowSnapPhysics extends ScrollPhysics {
  const _RowSnapPhysics({required this.extent, super.parent});
  final double extent;
  @override
  _RowSnapPhysics applyTo(ScrollPhysics? ancestor) =>
      _RowSnapPhysics(extent: extent, parent: buildParent(ancestor));
  double _target(ScrollMetrics position, double velocity) {
    var row = position.pixels / extent;
    if (velocity < -toleranceFor(position).velocity) {
      row -= .5;
    } else if (velocity > toleranceFor(position).velocity) {
      row += .5;
    }
    return (row.roundToDouble() * extent).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if ((velocity <= 0 && position.pixels <= position.minScrollExtent) ||
        (velocity >= 0 && position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, velocity);
    }
    final target = _target(position, velocity);
    if (target == position.pixels) return null;
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      target,
      velocity,
      tolerance: toleranceFor(position),
    );
  }

  @override
  bool get allowImplicitScrolling => false;
}

/// The existing card treatment, independent of the page's list layout.
class PlayerReadingCard extends StatelessWidget {
  const PlayerReadingCard({
    super.key,
    required this.reading,
    required this.home,
    required this.team,
    required this.variation,
    required this.selected,
    required this.onSelect,
  });
  final PlayerPortraitReading reading;
  final bool home;
  final String team;
  final int variation;
  final String? selected;
  final ValueChanged<WorkspacePlayer> onSelect;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, area) {
      final p = reading.player, i = variation;
      final muted = !reading.hasLine;
      final colors = PlayerPortraitColors.of(
        context,
        p.teamCode,
        variation: i,
        muted: muted,
      );
      final phone = MediaQuery.sizeOf(context).width < 760;
      final portraitWidth = math.min(112.0, area.maxWidth),
          portraitHeight = phone ? portraitWidth * .8 : 112.0;
      final labelGap = context.qlSpacing.vertical(QSpace.hair),
          photoGap = context.qlSpacing.vertical(
            phone ? QSpace.hair : QSpace.tight,
          );
      final metaStyle = context.qlType.metadata;
      Widget photo() => PlayerPortrait(
        name: p.name,
        teamCode: p.teamCode,
        image: p.image?['path'] as String?,
        position: p.position,
        variation: i,
        background: colors.tint,
        framed: false,
        // The frame narrows; the original photo keeps its width.
        padding: EdgeInsets.only(top: phone ? 0 : 12),
      );
      final marker = playerPortraitMarker(context);
      return Semantics(
        key: ValueKey('player-card:${p.id}'),
        button: true,
        selected: selected == p.id,
        label: 'View ${p.name}. ${reading.sentence}',
        onTap: () => onSelect(p),
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onSelect(p),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    width: portraitWidth,
                    height: portraitHeight,
                    child: QCarouselSurface(
                      selected: selected == p.id,
                      cardCorners: playerCardCorners,
                      surfaceColor: colors.tint,
                      selectionColor: colors.tint,
                      selectedInk: colors.ink,
                      previewBuilder: (_, _) => photo(),
                      onTap: () => onSelect(p),
                      builder: (context, ink) => LayoutBuilder(
                        builder: (context, bounds) => CustomPaint(
                          foregroundPainter: PortraitProbabilityArc(
                            reading.chance,
                            colors.arc,
                            playerCardCorners(bounds.maxWidth),
                          ),
                          child: photo(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(height: photoGap),
              // The name, contract and count sit below the frame.
              // They never share the photograph's coloured ground.
              LayoutBuilder(
                builder: (context, box) => Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: labelGap,
                    children: [
                      Text(p.name, style: context.qlType.label),
                      Text(reading.metadata, style: metaStyle),
                      Text(
                        reading.readout,
                        style: reading.chance == null
                            ? context.qlType.caption
                            : context.qlType.data.copyWith(color: marker),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
