import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart' show QCompact;
import '../../layout/spacing.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/surface.dart';
import '../../widgets/team_split_bar.dart';
import '../../widgets/scroll_field.dart';
import '../demo/demo_panel.dart' show DemoAnchor;
import 'game_reading.dart';
import 'matchup_rings_view.dart';
import 'player_avatar.dart';
import 'prop_groups.dart';
import 'team_evidence_view.dart';
import 'reading_charts.dart';
import 'reading_marks.dart';
import 'reading_model.dart';
import 'reading_sections.dart';

String _fmt(double? v) =>
    v == null ? '—' : v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

/// The props to watch, as cards.
class FeaturedProps extends StatelessWidget {
  const FeaturedProps({
    super.key,
    required this.reading,
    required this.onOpenProp,
    this.across = false,
  });
  final GameReading reading;
  final ValueChanged<String> onOpenProp;

  /// Side by side, each at a card's own width (a desktop's page), rather than
  /// one under another.
  final bool across;
  @override
  Widget build(BuildContext context) {
    final featured = [
      for (final id in reading.game.featured) ?reading.prop(id),
    ];
    if (featured.isEmpty && reading.game.featured.isNotEmpty && !reading.propsLoaded) {
      // The forecast names its props to watch; the page is reading the player rows they are cards of.
      return Text('Reading the props to watch…', style: context.qlType.body);
    }
    if (featured.isEmpty) {
      return Text(
        reading.isMarginal ? 'Player forecasts are listed on Props.' : 'Player lines for this game aren’t in our odds yet.',
        style: context.qlType.body,
      );
    }
    final cards = [
      for (final (i, p) in featured.indexed)
        // The demo's step on the dots lights the first.
        i == 0
            ? DemoAnchor(
                id: 'prop-card',
                child: PropCard(prop: p, onOpen: () => onOpenProp(p.id)),
              )
            : PropCard(prop: p, onOpen: () => onOpenProp(p.id)),
    ];
    if (across) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: context.qlSpacing.horizontal(QSpace.base),
        children: [for (final card in cards) Expanded(child: card)],
      );
    }
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.tight,
      children: cards,
    );
  }
}

/// Overview: who wins, where the edge is, what swings it, the watch list,
/// how it might go and the props to watch.
class OverviewTab extends StatelessWidget {
  const OverviewTab({
    super.key,
    required this.reading,
    required this.wide,
    required this.onOpenProp,
    required this.onShow,
  });
  final GameReading reading;
  final bool wide;
  final ValueChanged<String> onOpenProp;
  final ValueChanged<GameTab> onShow;

  @override
  Widget build(BuildContext context) {
    final r = reading;
    // Who wins hangs under the page's hero now, as the landing's card carries
    // it (owner 2026-10-11).
    // The demo's step on the bars' one language points here.
    final edges = DemoAnchor(
      id: 'edge',
      child: ReadingSection(
      kicker: 'Where the edge is',
      trailing: Text(
        'Biggest first',
        style: context.qlType.caption.copyWith(
          color: context.qlScheme.onSurfaceVariant,
        ),
      ),
      child: EdgeList(reading: r),
    ),
    );
    final points = ReadingSection(
      kicker: 'Where the points come from',
      note: 'Against an average matchup, in points',
      child: MatchupRingsView(reading: r),
    );
    final also = ReadingSection(
      kicker: 'Also in the model',
      child: AlsoInTheModel(reading: r),
    );
    final tipping = ReadingSection(
      kicker: 'Tipping points',
      child: TippingPoints(reading: r),
    );
    final watch = ReadingSection(
      kicker: 'Watch list',
      note: 'Not in tonight’s numbers',
      child: WatchList(reading: r),
    );
    final flow = ReadingSection(
      kicker: 'How it might go',
      trailing: ActionLink('Game flow', onTap: () => onShow(GameTab.matchup)),
      child: ScriptRows(reading: r, onOpen: () => onShow(GameTab.matchup)),
    );
    final props = ReadingSection(
      kicker: 'Props to watch',
      trailing: ActionLink('All props', onTap: () => onShow(GameTab.props)),
      child: FeaturedProps(reading: r, onOpenProp: onOpenProp, across: wide),
    );
    final record = Text(
      r.record == null ? 'Validation results are not published for this forecast.' : 'Track record: tested on the ${r.record!.season} season it never saw. ${r.record!.summary}',
      style: context.qlType.caption,
    );
    if (QCompact.of(context)) {
      return QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.section,
        children: [
          edges,
          points,
          also,
          tipping,
          watch,
          flow,
          props,
          record,
        ],
      );
    }
    // Wider, rows of sections that belong together, each section starting on
    // the row's line, rather than columns that run to different depths (owner
    // 2026-10-22: "look at the overall layout and improve it"): why the
    // numbers are what they are; how the game might go; the props to watch,
    // side by side at a desktop's width; what else the model knows.
    final gap = context.qlSpacing.horizontal(QSpace.section);
    Widget row(List<(int, Widget)> sections) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: gap,
      children: [
        for (final (share, section) in sections)
          Expanded(flex: share, child: section),
      ],
    );
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.section,
      children: wide
          ? [
              row([(5, edges), (7, points)]),
              row([(1, tipping), (1, flow)]),
              props,
              row([(1, also), (1, watch)]),
              record,
            ]
          : [
              row([(1, edges), (1, points)]),
              row([(1, tipping), (1, flow)]),
              row([(1, also), (1, watch)]),
              props,
              record,
            ],
    );
  }
}

/// The stat families the props filter offers.
/// The markets filter, organised as a sportsbook files a game (owner
/// 2026-09-29): one chip per group in the books' order, each with how many
/// markets it holds; the site's finder finds a market or a player. Any number may be on, and
/// none on is every group; a group this game has no market in stays in its
/// place, disabled. One row that scrolls sideways from the page's edge
/// (M3's filter chips).
class PropGroupBar extends StatelessWidget {
  const PropGroupBar({
    super.key,
    required this.groups,
    required this.counts,
    required this.selected,
    required this.onChanged,
  });
  final List<PropGroup> groups;
  final Map<PropGroup, int> counts;
  final Set<PropGroup> selected;
  final ValueChanged<Set<PropGroup>> onChanged;
  @override
  Widget build(BuildContext context) => QuantlayComponentThemes.readingSelection(
    child: QScrollPolicy(
      kind: QScrollKind.custom,
      child: SizedBox(
        width: double.infinity,
        child: SingleChildScrollView(
          key: const ValueKey('prop-groups'),
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            spacing: 8,
            children: [
              FilterChip(
                label: const Text('All'),
                selected: selected.isEmpty,
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onSelected: (_) => onChanged(const {}),
              ),
              for (final g in groups)
                FilterChip(
                  key: ValueKey('prop-group-${g.name}'),
                  label: Text(
                    (counts[g] ?? 0) == 0 ? g.label : '${g.label} · ${counts[g]}',
                  ),
                  selected: selected.contains(g),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onSelected: (counts[g] ?? 0) == 0
                      ? null
                      : (on) => onChanged(
                          on ? {...selected, g} : ({...selected}..remove(g)),
                        ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A heading in the markets' and players' lists: a kicker the width of the
/// list.
class PropGroupHeadingText extends StatelessWidget {
  const PropGroupHeadingText(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: context.qlSpacing.vertical(QSpace.snug)),
    child: Semantics(
      header: true,
      child: SizedBox(
        width: double.infinity,
        child: Text(text, style: context.qlType.kicker),
      ),
    ),
  );
}

/// A group's heading in the markets list: its name and how many markets it
/// holds. Not a control: the chips choose the groups.
class PropGroupHeading extends StatelessWidget {
  const PropGroupHeading({super.key, required this.group, required this.count});
  final PropGroup group;
  final int count;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: context.qlSpacing.vertical(QSpace.snug)),
    child: Semantics(
      header: true,
      child: SizedBox(
        width: double.infinity,
        child: Text(
          '${group.label} · $count',
          style: context.qlType.kicker,
        ),
      ),
    ),
  );
}

/// The game's flow: the halftime scripts, the props in each, and where the
/// total lands. The Matchup tab's first topic.
class GameFlow extends StatelessWidget {
  const GameFlow({
    super.key,
    required this.reading,
    required this.wide,
    required this.onOpenProp,
  });
  final GameReading reading;
  final bool wide;
  final ValueChanged<String> onOpenProp;

  @override
  Widget build(BuildContext context) {
    final r = reading, g = r.game, type = context.qlType;
    final ink = QuantlayReadingColors.of(context);
    final bars = QuantlayBarTokens.of(context);
    String name(ReadingScript s) => switch (s.key) {
      'away_lead_half' => '${teamName(r, r.away)} lead at half',
      'home_lead_half' => '${teamName(r, r.home)} lead at half',
      _ => 'Close at half',
    };
    final happened = r.settlement?.halftimeScript;
    final half = r.settlement?.periods;
    final cards = [
      for (final s in g.scripts)
        ReadingCard(
          role: QSurfaceRole.sheet,
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            gap: QSpace.tight,
            children: [
              Text(name(s), style: type.kicker),
              if (s.key == happened && half != null && half.length >= 2)
                Text(
                  'How it went: ${r.away} ${half[0].away + half[1].away} – ${r.home} ${half[0].home + half[1].home} at half',
                  style: type.label.copyWith(color: ink.over),
                ),
              InHundred(s.share, unit: 'in 100 sims'),
              Text(
                '${teamName(r, r.away)} win ${s.win[r.away]} · ${teamName(r, r.home)} win ${s.win[r.home]}',
                style: type.body,
              ),
              // Who wins from this script, in the two teams' colours.
              TeamSplitBar(
                away: s.win[r.away]!,
                home: s.win[r.home]!,
                tie: math.max(0, 100 - s.win[r.away]! - s.win[r.home]!),
                awayColor: bars.teamBar(r.away, ink.over),
                homeColor: bars.teamBar(r.home, ink.dotRest),
                height: bars.bar,
              ),
              Text(
                'Typical final ${r.away} ${_fmt(s.finalScore[r.away]!)} – ${r.home} ${_fmt(s.finalScore[r.home]!)}',
                style: type.caption,
              ),
            ],
          ),
        ),
    ];
    final featured = [
      for (final id in g.featured)
        if (r.prop(id) case final p? when p.byScript.isNotEmpty) p,
    ];
    final byScript = ReadingSection(
      kicker: 'Props by script',
      note: 'How often each over hits in each halftime script.',
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.tight,
        children: [
          Row(
            children: [
              const Expanded(child: SizedBox.shrink()),
              for (final s in g.scripts)
                SizedBox(
                  width: 64,
                  child: Text(
                    switch (s.key) {
                      'away_lead_half' => r.away,
                      'home_lead_half' => r.home,
                      _ => 'Close',
                    },
                    textAlign: TextAlign.end,
                    style: type.kicker,
                  ),
                ),
            ],
          ),
          for (final p in featured)
            InkWell(
              onTap: () => onOpenProp(p.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${p.player.name} · over ${_fmt(p.line)} ${p.words}',
                        style: type.body,
                      ),
                    ),
                    for (final s in g.scripts)
                      ReadingFigure(
                        '${p.byScript[s.key] ?? '—'}',
                        width: 64,
                        style: type.dataStrong.copyWith(
                          color: (p.byScript[s.key] ?? 0) >= 50
                              ? ink.over
                              : ink.under,
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    // Whatever the engine sends decides what is drawn, never which engine made it: the twenty dots of the simulated
    // games when the forecast counts them (the old reading's), else its range.
    final counted = g.total?.dots != null;
    final total = ReadingSection(
      kicker: 'Total points',
      note:
          g.total == null ? 'Unavailable' : 'Middle ${_fmt(g.total!.middle)} · ${counted ? 'most sims' : 'middle half'} ${_fmt(g.total!.likely[0])}–${_fmt(g.total!.likely[1])}'
          '${g.board?.total == null ? '' : ' · the board: ${_fmt(g.board!.total!)}'}',
      child: g.total == null
          ? const SizedBox.shrink()
          : counted
          ? QuantileDotPlot(
              dots: g.total!.dots!,
              line: g.board?.total ?? g.total!.middle,
              unit: 'points',
            )
          : MarginalRangePlot(range: g.total!, unit: 'points'),
    );
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.section,
      children: [
        ReadingSection(
          kicker: 'How it might go',
          note: g.scripts.isEmpty ? null : 'Three halftime scripts, and who wins from each.',
          child: g.scripts.isEmpty
              ? Text('Not available for this forecast.', style: type.body)
              : wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: context.qlSpacing.horizontal(QSpace.base),
                  children: [for (final c in cards) Expanded(child: c)],
                )
              : QColumn(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  gap: QSpace.tight,
                  children: cards,
                ),
        ),
        if (featured.isNotEmpty) byScript,
        total,
      ],
    );
  }
}

/// Matchup: how the game might go, then each offence against the other's
/// defence, rates against the league, and each side's coaches as the
/// hypervolumes read them. Flow and Teams were two tabs (owner 2026-10-15:
/// "these feel like they can be one tab"). One topic at a time (owner
/// 2026-10-05: the two long columns "scroll forever"; "make the info easier
/// to view and look at without losing it"): the game's flow, then tonight's
/// sims, the offense, the defense, the coach, the flags. On a wide page the
/// two sides stand beside each other block by block, so each block reads
/// against its match; a phone shows one side behind its pill switch.
class MatchupTab extends StatefulWidget {
  const MatchupTab({
    super.key,
    required this.reading,
    required this.wide,
    required this.onOpenProp,
  });
  final GameReading reading;
  final bool wide;
  final ValueChanged<String> onOpenProp;
  @override
  State<MatchupTab> createState() => _MatchupTabState();
}

class _MatchupTabState extends State<MatchupTab> {
  /// The side a phone shows (none yet: the away side).
  String? side;

  /// The team topic shown; none is the game's flow, both sides at once,
  /// which comes first.
  TeamTopic? topic;

  @override
  Widget build(BuildContext context) {
    final r = widget.reading, type = context.qlType;
    final codes = [
      for (final code in [r.away, r.home])
        if (r.teams.containsKey(code)) code,
    ];
    // Each side's column speaks for its team: its bars wear the team's
    // colour (owner 2026-10-08).
    Map<String, Widget> parts(TeamTopic t, String code) => {
      for (final MapEntry(:key, :value)
          in TeamEvidenceView.parts(t, r.teams[code]!, r).entries)
        key: QuantlayTeamBars(team: code, child: value),
    };
    final topics = <TeamTopic?>[
      null,
      for (final t in TeamTopic.values)
        if (codes.any((code) => parts(t, code).isNotEmpty)) t,
    ];
    final shown = topics.contains(topic) ? topic : null;
    // M3's choice chips, one per topic, in the sideways row the Players
    // tab's positions use.
    final chips = topics.length < 2
        ? null
        // The demo's step on density lights the topics.
        : DemoAnchor(
            id: 'matchup-topics',
            child: QuantlayComponentThemes.readingSelection(
            child: QScrollPolicy(
              kind: QScrollKind.custom,
              child: SizedBox(
                width: double.infinity,
                child: SingleChildScrollView(
                  key: const ValueKey('matchup-topics'),
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  child: Row(
                    spacing: context.qlSpacing.horizontal(QSpace.tight),
                    children: [
                      for (final t in topics)
                        ChoiceChip(
                          key: ValueKey('matchup-topic-${t?.name ?? 'flow'}'),
                          label: Text(t?.label ?? 'Flow'),
                          selected: t == shown,
                          showCheckmark: false,
                          materialTapTargetSize: MaterialTapTargetSize.padded,
                          onSelected: (_) => setState(() => topic = t),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          );
    if (shown == null) {
      return QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: [
          ?chips,
          GameFlow(reading: r, wide: widget.wide, onOpenProp: widget.onOpenProp),
        ],
      );
    }
    Widget blocks(Iterable<Widget> children) => QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.roomy,
      children: [...children],
    );
    if (widget.wide && codes.length == 2) {
      final away = parts(shown, codes[0]), home = parts(shown, codes[1]);
      final keys = [
        ...away.keys,
        for (final k in home.keys)
          if (!away.containsKey(k)) k,
      ];
      Widget pair(Widget? left, Widget? right) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: context.qlSpacing.horizontal(QSpace.section),
        children: [
          Expanded(child: left ?? const SizedBox.shrink()),
          Expanded(child: right ?? const SizedBox.shrink()),
        ],
      );
      return QColumn(
        key: const ValueKey('teams-wide'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: [
          ?chips,
          pair(
            PropGroupHeadingText(teamName(r, codes[0])),
            PropGroupHeadingText(teamName(r, codes[1])),
          ),
          blocks([for (final k in keys) pair(away[k], home[k])]),
        ],
      );
    }
    // A phone shows one side at a time behind a pill switch (owner
    // 2026-09-29: "make teams on mobile a pill switch"): M3's segmented
    // button, one segment per team, under the topics, since the flow is both
    // sides at once.
    final code = codes.contains(side) ? side! : codes.first;
    final mine = parts(shown, code);
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.snug,
      children: [
        ?chips,
        if (codes.length > 1)
          QuantlayComponentThemes.readingSelection(
            child: SegmentedButton<String>(
              key: const ValueKey('teams-switch'),
              segments: [
                for (final c in codes)
                  ButtonSegment(value: c, label: Text(teamName(r, c))),
              ],
              selected: {code},
              onSelectionChanged: (v) => setState(() => side = v.first),
            ),
          ),
        if (mine.isEmpty)
          Text(
            'No ${shown.label.toLowerCase()} reading for the '
            '${teamName(r, code)} yet.',
            style: type.body,
          )
        else
          blocks(mine.values),
      ],
    );
  }
}

/// Players: every player the sims give a workload, by side and grouped by
/// position (owner 2026-10-16: "show only players with usage and also like
/// group by position"), each opening his sheet (his lines, the chosen one's
/// detail, his alternates, his other markets). The positions filter the list
/// (owner 2026-09-29: "add position filters"): M3's filter chips in one
/// sideways row, any number on, none on is everyone.
class PlayersTab extends StatefulWidget {
  const PlayersTab({super.key, required this.reading, required this.onOpen});
  final GameReading reading;

  /// Opens a player's sheet.
  final ValueChanged<ReadingPlayer> onOpen;

  static const positions = ['QB', 'RB', 'FB', 'WR', 'TE', 'K', 'P'];

  @override
  State<PlayersTab> createState() => _PlayersTabState();
}

class _PlayersTabState extends State<PlayersTab> {
  Set<String> on = const {};

  @override
  Widget build(BuildContext context) {
    final r = widget.reading, type = context.qlType;
    // Everyone the sims play at a skill position (their evidence), and
    // everyone with a line; with how many lines each has tonight.
    final who = <String, ReadingPlayer>{};
    final lines = <String, int>{};
    for (final p in r.props) {
      who[p.player.id] = p.player;
      lines[p.player.id] = (lines[p.player.id] ?? 0) + 1;
    }
    who.addAll(r.playerIdentities);
    for (final MapEntry(key: id, value: e) in r.players.entries) {
      who.putIfAbsent(
        id,
        () => ReadingPlayer(
          id: id,
          name: e.name.isEmpty ? id : e.name,
          team: e.team,
          position: e.position,
        ),
      );
    }
    // Only the players the sims give something to do; a reading that reads
    // no workload keeps everyone.
    final work = r.workloads();
    if (work.isNotEmpty) who.removeWhere((id, _) => (work[id] ?? 0) <= 0);
    if (who.isEmpty) {
      return Text(
        'No players are read for this game yet.',
        style: type.body,
      );
    }
    String position(ReadingPlayer p) => p.position ?? '—';
    int rank(String position) {
      final i = PlayersTab.positions.indexOf(position);
      return i < 0 ? PlayersTab.positions.length : i;
    }

    final counts = <String, int>{};
    for (final p in who.values) {
      counts[position(p)] = (counts[position(p)] ?? 0) + 1;
    }
    final chips = counts.keys.toList()
      ..sort((a, b) => rank(a).compareTo(rank(b)));
    final shown = {
      for (final p in on)
        if (counts.containsKey(p)) p,
    };
    Widget? block(String team) {
      final side = [
            for (final p in who.values)
              if (p.team == team &&
                  (shown.isEmpty || shown.contains(position(p))))
                p,
      ];
      if (side.isEmpty) return null;
      // Each position together, in the filter's order; within one, the most
      // the sims give him to do first, then the most lines.
      final groups = <String, List<ReadingPlayer>>{};
      for (final p in side) {
        groups.putIfAbsent(position(p), () => []).add(p);
      }
      final order = groups.keys.toList()
        ..sort((a, b) => rank(a).compareTo(rank(b)));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: context.qlSpacing.vertical(QSpace.base),
        children: [
            PropGroupHeadingText('${teamName(r, team)} · ${side.length}'),
            QSurface(
              role: QSurfaceRole.sheet,
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (g, at) in order.indexed) ...[
                    if (g > 0) const Divider(height: 1),
                    _PositionHeading(
                      key: ValueKey('players-$team-$at'),
                      position: at,
                      count: groups[at]!.length,
                    ),
                    for (final (i, p) in (groups[at]!
                          ..sort(
                            (a, b) => (work[a.id] ?? 0) != (work[b.id] ?? 0)
                                ? (work[b.id] ?? 0).compareTo(work[a.id] ?? 0)
                                : (lines[b.id] ?? 0).compareTo(lines[a.id] ?? 0),
                          ))
                        .indexed) ...[
                      if (i > 0)
                        const Divider(height: 1, indent: 16, endIndent: 16),
                      _PlayerRow(
                        player: p,
                        lines: lines[p.id] ?? 0,
                        selected: false,
                        onTap: () => widget.onOpen(p),
                      ),
                    ],
                  ],
                ],
              ),
            ),
        ],
      );
    }

    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.snug,
      children: [
        QuantlayComponentThemes.readingSelection(
          child: QScrollPolicy(
            kind: QScrollKind.custom,
            child: SizedBox(
              width: double.infinity,
              child: SingleChildScrollView(
                key: const ValueKey('player-positions'),
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: Row(
                  spacing: 8,
                  children: [
                    FilterChip(
                      label: const Text('All'),
                      selected: shown.isEmpty,
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      onSelected: (_) => setState(() => on = const {}),
                    ),
                    for (final p in chips)
                      FilterChip(
                        key: ValueKey('position-$p'),
                        // The position in words, as "All" is: no shape of
                        // its own (owner 2026-10-17: the shapes add nothing).
                        label: Text('$p · ${counts[p]}'),
                        selected: shown.contains(p),
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onSelected: (yes) => setState(
                          () => on = yes ? {...shown, p} : ({...shown}..remove(p)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        // On a wide page the two teams stand side by side (owner
        // 2026-10-05, the desktop's wide formatting); narrower, one above
        // the other.
        LayoutBuilder(
          builder: (context, box) {
            final teams = [
              for (final team in [r.away, r.home]) ?block(team),
            ];
            if (box.maxWidth < 900 || teams.length < 2) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: context.qlSpacing.vertical(QSpace.base),
                children: teams,
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: context.qlSpacing.horizontal(QSpace.section),
              children: [for (final t in teams) Expanded(child: t)],
            );
          },
        ),
      ],
    );
  }
}

/// A position's heading in a side's list: its name and how many.
class _PositionHeading extends StatelessWidget {
  const _PositionHeading({
    super.key,
    required this.position,
    required this.count,
  });
  final String position;
  final int count;
  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Text('$position · $count', style: context.qlType.kicker),
    ),
  );
}

class _PlayerRow extends StatelessWidget {
  const _PlayerRow({
    required this.player,
    required this.lines,
    required this.selected,
    required this.onTap,
  });
  final ReadingPlayer player;
  final int lines;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType, list = QuantlayListTheme.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        key: ValueKey('player-${player.id}'),
        onTap: onTap,
        child: Container(
          color: selected ? QuantlaySurfaces.of(context).well : null,
          constraints: BoxConstraints(minHeight: list.twoLine - 8),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            spacing: 12,
            children: [
              PlayerAvatar(player: player, size: list.avatar),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(player.name, style: type.label),
                    // His position is his group's heading.
                    Text(
                      lines == 0
                          ? 'No line in our odds yet'
                          : '$lines ${lines == 1 ? 'line' : 'lines'} tonight',
                      style: type.caption,
                    ),
                  ],
                ),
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
    );
  }
}

