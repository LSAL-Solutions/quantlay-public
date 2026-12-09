import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart';
import '../../layout/page_format.dart';
import '../../layout/spacing.dart';
import '../../theme.dart';
import '../../widgets/reveal.dart';
import '../../widgets/surface.dart';
import '../../widgets/scroll_field.dart';
import '../explorer/explorer_controller.dart';
import '../homepage/slate_schedule.dart' show SlateSchedule;
import 'game_reading.dart';
import 'game_markets.dart';
import 'alternates_heat.dart';
import 'player_avatar.dart';
import 'player_evidence_view.dart';
import 'player_hero.dart';
import 'prop_detail.dart';
import 'reading_charts.dart';
import 'reading_sections.dart';

String _fmt(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

/// His lines in the reading, strongest lean first (the reading's own order).
List<ReadingProp> playerLinesOf(GameReading r, ReadingPlayer pl) => [
  for (final other in r.props)
    if (other.player.id == pl.id) other,
];

/// A line as its chip and the page's bar name it.
String lineLabel(ReadingProp line) =>
    line.line == null || line.binary ? line.words : '${line.words} ${_fmt(line.line!)}';

/// A player's sheet on tonight's game (owner 2026-09-29: "a better version
/// of the last player side sheet"): his headshot in his position's shape,
/// his lines as one row of chips, the chosen line's detail (its call, dots,
/// what if, his games), every other line the books offer him in that stat
/// on one curve, then every other market the books offer on him, counted in
/// the same sims. The side sheet on a wide screen; a phone lays the same
/// parts out as [PlayerLinesPage]. The chosen line is the reader's choice,
/// held by the page's model.
class PlayerLines extends StatelessWidget {
  const PlayerLines({
    super.key,
    required this.reading,
    required this.player,
    required this.explorer,
    required this.onSelect,
    this.prop,
    this.named = true,
  });
  final GameReading reading;

  /// The sheet's player.
  final ReadingPlayer player;

  /// The line in view, his; none while the books post him no line (the
  /// sheet then holds his evidence and his other markets).
  final ReadingProp? prop;
  final ExplorerController explorer;
  final ValueChanged<String> onSelect;

  /// Whether the sheet names him (a side sheet's own heading does).
  final bool named;

  @override
  Widget build(BuildContext context) {
    final lines = playerLinesOf(reading, player);
    // M3's chips and segmented buttons on the player's sheet, as in the What
    // if… sheet it opens.
    return QuantlayComponentThemes.readingSelection(
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.roomy,
        children: [
          PlayerHeading(reading: reading, player: player, named: named),
          if (lines.length > 1)
            PlayerLineChips(lines: lines, selected: prop?.id, onSelect: onSelect),
          ...playerLinesSections(context, reading, player, prop, explorer),
        ],
      ),
    );
  }
}

/// His heading: his headshot in his position's shape, as the overview and
/// the props rows show him, his name and who he is tonight. The chosen line
/// is the chips' to show, and its call the detail's (owner 2026-10-02: the
/// heading repeating the line beside its highlighted chip said it twice).
class PlayerHeading extends StatelessWidget {
  const PlayerHeading({
    super.key,
    required this.reading,
    required this.player,
    this.named = true,
  });
  final GameReading reading;
  final ReadingPlayer player;
  final bool named;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: context.qlSpacing.horizontal(QSpace.base),
      children: [
        PlayerAvatar(player: player, size: 88),
        Expanded(
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.start,
            gap: QSpace.hair,
            children: [
              if (named)
                Semantics(
                  header: true,
                  child: Text(player.name, style: type.headline),
                ),
              Text(
                playerWho(reading, player),
                style: type.caption.copyWith(
                  color: context.qlScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Who he is tonight: his team, his position and how many lines he has.
String playerWho(GameReading r, ReadingPlayer pl) {
  final lines = playerLinesOf(r, pl);
  return [
    teamName(r, pl.team),
    ?pl.position,
    lines.isEmpty
        ? 'no line in our odds yet'
        : '${lines.length} ${r.isMarginal ? 'forecasts' : lines.length == 1 ? 'line' : 'lines'} tonight',
  ].join(' · ');
}

/// His lines as one row of M3 filter chips, the chosen one selected.
class PlayerLineChips extends StatelessWidget {
  const PlayerLineChips({
    super.key,
    required this.lines,
    required this.selected,
    required this.onSelect,
  });
  final List<ReadingProp> lines;
  final String? selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) => QScrollPolicy(
    kind: QScrollKind.custom,
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        spacing: 8,
        children: [
          for (final line in lines)
            FilterChip(
              key: ValueKey('player-line-${line.id}'),
              label: Text(lineLabel(line)),
              selected: line.id == selected,
              showCheckmark: false,
              materialTapTargetSize: MaterialTapTargetSize.padded,
              onSelected: (_) => onSelect(line.id),
            ),
        ],
      ),
    ),
  );
}

/// Everything under his chips: the chosen line's detail and its other lines,
/// how he plays, and his other markets.
List<Widget> playerLinesSections(
  BuildContext context,
  GameReading r,
  ReadingPlayer pl,
  ReadingProp? p,
  ExplorerController explorer,
) {
  final type = context.qlType;
  // His other markets: every book market on him the reading does not carry
  // as a line (his touchdowns, his other stats' ladders).
  final filed = GameMarkets.file(explorer, r);
  final more = [
    for (final sections in filed.sections.values)
      for (final section in sections)
        for (final m in section.markets)
          if (m.definition.entity == pl.id) m,
  ];
  final scoring = [
    for (final sections in filed.sections.values)
      for (final section in sections)
        if (section.scorers case final t?)
          for (final row in t.rows)
            if (row.id == pl.id)
              TdTable(period: t.period, columns: t.columns, rows: [row]),
  ];
  return [
    // Another of his lines crossfades in for the last, the sections below
    // gliding to their new place (owner 2026-10-17: the detail swapped at
    // once and shoved what lay below).
    if (p != null)
      QSwap(
        child: QColumn(
          key: ValueKey('his-line-${p.id}'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          gap: QSpace.roomy,
          children: [
            PropDetail(
              key: ValueKey(p.id),
              reading: r,
              prop: p,
              explorer: explorer,
              showPlayer: false,
            ),
            if (p.alternates.isNotEmpty)
              AlternatesLadder(prop: p, settlement: r.settlement),
          ],
        ),
      ),
    // How he plays, by his position's questions (the old sheet's
    // evidence): his coverage, his lanes, his dropbacks.
    if (r.players[pl.id] case final evidence?)
      PlayerEvidenceView(
        evidence: evidence,
        reading: r,
        position: pl.position ?? evidence.position,
      ),
    if (scoring.isNotEmpty || more.isNotEmpty)
      QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.tight,
        children: [
          Text('More of his markets', style: type.kicker),
          QSurface(
            role: QSurfaceRole.sheet,
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, row) in [
                  for (final t in scoring) TdScorersTable(table: t),
                  for (final m in more)
                    MarketRow(
                      key: ValueKey('his-market-${m.id}'),
                      market: m,
                      reading: r,
                    ),
                ].indexed) ...[
                  if (i > 0)
                    const Divider(height: 1, indent: 16, endIndent: 16),
                  row,
                ],
              ],
            ),
          ),
        ],
      ),
  ];
}

/// A player's page on a phone, pushed over the game from one of his props
/// (owner 2026-10-02, a reader's feedback: they "scrolled down the page,
/// forgot the player they were looking at"; "keep the player and the props
/// filters fixed"). His own header ([PlayerHero]) closes into its band as
/// the page scrolls and stays, naming him (owner 2026-10-17: "a larger
/// header like what happened on the game page"); his lines' chips pin
/// beneath it on the page's own surface.
class PlayerLinesPage extends StatelessWidget {
  const PlayerLinesPage({
    super.key,
    required this.reading,
    required this.player,
    required this.explorer,
    required this.onSelect,
    required this.onBack,
    this.prop,
  });
  final GameReading reading;
  final ReadingPlayer player;
  final ReadingProp? prop;
  final ExplorerController explorer;
  final ValueChanged<String> onSelect;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final r = reading, pl = player;
    final scheme = context.qlScheme;
    final lines = playerLinesOf(r, pl);
    final surface = scheme.surface;
    // The game he plays tonight, its kickoff where the schedule says it.
    final member = explorer.cardIdentity?.member;
    final kickoff = member?.gameId == r.gameId ? member?.kickoff : null;
    final game = [
      '${r.away} at ${r.home}',
      if (kickoff != null) SlateSchedule.kickoffLabel(kickoff),
    ].join(' · ');
    return QuantlayComponentThemes.readingSelection(
      child: CustomScrollView(
          slivers: [
            // His own header, closing into its band as the page scrolls
            // (owner 2026-10-17: "like what happened on the game page").
            SliverPersistentHeader(
              pinned: true,
              delegate: PlayerHeroBand(
                top: MediaQuery.viewPaddingOf(context).top,
                scale: MediaQuery.textScalerOf(context).scale(13) / 13,
                builder: (context, collapse) => PlayerHero(
                  reading: r,
                  player: pl,
                  collapse: collapse,
                  lines: lines.length,
                  game: game,
                  onBack: onBack,
                ),
              ),
            ),
            if (lines.length > 1)
              PinnedHeaderSliver(
                // The page's own surface over what scrolls under it: no rule
                // (owner 2026-10-17, the polish pass) and no tint beside the
                // scene's band.
                child: ColoredBox(
                  key: const ValueKey('player-page-chips'),
                  color: surface,
                  child: QPageFrame(
                    top: context.qlSpacing.vertical(QSpace.tight),
                    bottom: context.qlSpacing.vertical(QSpace.tight),
                    child: PlayerLineChips(
                      lines: lines,
                      selected: prop?.id,
                      onSelect: onSelect,
                    ),
                  ),
                ),
              )
            else
              SliverToBoxAdapter(
                child: SizedBox(height: context.qlSpacing.vertical(QSpace.roomy)),
              ),
            SliverToBoxAdapter(
              child: QPageFrame(
                top: context.qlSpacing.vertical(QSpace.tight),
                bottom: 40,
                child: QColumn(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  gap: QSpace.roomy,
                  children: playerLinesSections(
                    context,
                    r,
                    pl,
                    prop,
                    explorer,
                  ),
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: SizedBox(height: QCompactScrollViewport.tail(context)),
          ),
        ],
      ),
    );
  }
}

/// Every line the books offer him in this stat, the main one among them,
/// as one curve ([OverCurve]): each line's over in 100 in tonight's sims,
/// the main line ringed and, once settled, the final number as a rule. A tap
/// reads one line. The lines are a heat map (owner 2026-10-18): each
/// cell's shade its over in 100, its words the line and the books that
/// quote it ([AlternatesHeat]).
class AlternatesLadder extends StatefulWidget {
  const AlternatesLadder({super.key, required this.prop, this.settlement});
  final ReadingProp prop;
  final ReadingSettlement? settlement;

  @override
  State<AlternatesLadder> createState() => _AlternatesLadderState();
}

class _AlternatesLadderState extends State<AlternatesLadder> {
  /// The line being read (none: the main line), and whether every line
  /// shows or the twelve about the main one.
  int? picked;
  bool all = false;

  /// The lines shown before "All N lines": three rows of four, the main
  /// line in the middle one.
  static const window = 12;

  @override
  void didUpdateWidget(covariant AlternatesLadder old) {
    super.didUpdateWidget(old);
    if (old.prop.id != widget.prop.id) {
      picked = null;
      all = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.prop, type = context.qlType, scheme = context.qlScheme;
    if (p.line == null || p.lean == null) {
      return Text('Not available for this forecast.', style: type.body);
    }
    final ink = QuantlayReadingColors.of(context);
    final rows = heatLinesOf(p);
    final value = widget.settlement?.values[p.id];
    final main = rows.indexWhere((r) => r.main);
    final read = rows[picked ?? main];
    Color lean(int n) => n >= 55
        ? ink.over
        : n <= 45
        ? ink.under
        : scheme.onSurfaceVariant;
    String result(double line) => value! > line
        ? 'Over'
        : value < line
        ? 'Under'
        : 'Push';
    Color resultInk(double line) => value! > line
        ? ink.over
        : value < line
        ? ink.under
        : scheme.onSurfaceVariant;
    return ReadingCard(
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: [
          QColumn(
            crossAxisAlignment: CrossAxisAlignment.start,
            gap: QSpace.hair,
            children: [
              Text('Alternate lines', style: type.kicker),
              Text(
                '${p.alternates.length} more ${p.words} lines the books offer, each counted in tonight’s sims.',
                style: type.caption.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          // The line being read, in the words the table uses.
          Text.rich(
            key: const ValueKey('alternates-read'),
            TextSpan(
              children: [
                TextSpan(
                  text: read.main
                      ? '${_fmt(read.line)} · main'
                      : _fmt(read.line),
                  style: type.dataStrong,
                ),
                TextSpan(text: '  over ', style: type.caption),
                TextSpan(
                  text: '${read.over}',
                  style: type.dataStrong.copyWith(color: lean(read.over)),
                ),
                TextSpan(text: ' in 100', style: type.caption),
                if (value == null)
                  TextSpan(
                    text:
                        ' · ${read.books} ${read.books == 1 ? 'book' : 'books'}',
                    style: type.caption,
                  )
                else ...[
                  TextSpan(text: ' · went ', style: type.caption),
                  TextSpan(
                    text: result(read.line).toLowerCase(),
                    style: type.label.copyWith(color: resultInk(read.line)),
                  ),
                ],
              ],
            ),
          ),
          Builder(
            builder: (context) {
              final from = all || rows.length <= window
                  ? 0
                  : (main - 5).clamp(0, rows.length - window);
              final to = all ? rows.length : math.min(rows.length, from + window);
              return AlternatesHeat(
                lines: rows.sublist(from, to),
                selected: (picked ?? main) - from,
                onSelect: (i) => setState(() => picked = from + i),
                result: value == null ? null : result,
              );
            },
          ),
          if (rows.length > window)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                key: const ValueKey('alternates-all'),
                onPressed: () => setState(() => all = !all),
                child: Text(
                  all ? 'Fewer lines' : 'All ${rows.length} lines',
                ),
              ),
            ),
          Text(
            'Shade is the over in 100 of tonight’s sims; a dashed edge, a '
            'line one book alone offers. A line never prices a leg.',
            style: type.caption.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
