import 'dart:math' as math;

import '../account/season_pass_sheet.dart';
import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import '../live/live_now.dart';
import '../reading/game_reading.dart';
import 'picks.dart';
import '../../layout/compact_layout.dart';

/// A prop's two sides as picks: M3 filter chips, each with the side and its
/// count in 100 sims. Choosing one keeps it in the reader's picks, across
/// games; choosing it again lets it go, and the other side replaces it. A
/// settled game takes no new picks.
class PickSides extends StatelessWidget {
  const PickSides({super.key, required this.reading, required this.prop});
  final GameReading reading;
  final ReadingProp prop;
  @override
  Widget build(BuildContext context) => LiveNowBuilder(
    gameId: reading.gameId,
    builder: _sides,
  );

  /// The two sides; while the game is in play each chip carries its live
  /// count, and a side picked then keeps that count and the clock (a pick
  /// made mid-game is never stamped with the count from before kickoff).
  Widget _sides(BuildContext context, LiveNow? live) {
    final picks = PicksScope.maybeOf(context);
    if (picks == null || reading.settlement != null || reading.isMarginal || prop.lean == null || prop.line == null) {
      return const SizedBox.shrink();
    }
    final type = context.qlType;
    final current = picks.of(reading.gameId, prop.id);
    final now = live?.summary?.props[prop.id];
    final liveProp = now != null && now.line == prop.line ? now : null;
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.start,
      gap: QSpace.tight,
      children: [
        Text('Your pick', style: type.kicker),
        PickGrid(
          labels: [
            for (final side in PickSide.values)
              liveProp == null
                  ? '${Pick.of(reading, prop, side).sideWords} · '
                        '${side == PickSide.over ? prop.lean!.over : prop.lean!.under} in 100'
                  : '${Pick.of(reading, prop, side).sideWords} · '
                        '${side == PickSide.over ? liveProp.over : liveProp.under} in 100 live',
          ],
          chip: (i, label) {
            final side = PickSide.values[i];
            return FilterChip(
              key: ValueKey('pick-${side.name}-${prop.id}'),
              label: label,
              // the chosen side shows by its fill: a check would widen
              // one chip and pull its column out of line
              showCheckmark: false,
              selected: current?.side == side,
              onSelected: (on) async {
                if (!on) return picks.remove('${reading.gameId}|${prop.id}');
                // Saved picks come with the Season Pass.
                if (await seasonPassAllows(
                  context,
                  reason: 'Saved picks come with the Season Pass.',
                )) {
                  final pick = Pick.of(reading, prop, side);
                  picks.pick(live == null ? pick : await live.stamp(pick));
                }
              },
            );
          },
        ),
        Text(
          current == null
              ? live != null
                    ? 'Pick a side now and it keeps its live count at ${live.clock}. It settles with the box score.'
                    : 'Pick a side and it joins your picks, across games. It settles with the box score.'
              : 'In your picks. It settles with the box score.',
          style: type.caption,
        ),
      ],
    );
  }
}

/// One of the game's board sides a reader can pick: its market, its team
/// (a spread or a winner) or side (the total), its line from that side and
/// its count in 100 sims where the sims give one.
typedef BoardOption = ({
  PickMarket market,
  String? team,
  PickSide side,
  double line,
  int? per100,
});

/// The game's board lines as picks (owner 2026-09-30: "yes all"), as a
/// prop's sides are: M3 filter chips, each with its line and its count in
/// 100. One side per line per game: choosing another replaces it, choosing
/// it again lets it go. Each settles with the final score. A settled game
/// takes no new picks.
class BoardPickSides extends StatelessWidget {
  const BoardPickSides({
    super.key,
    required this.reading,
    required this.options,
  });
  final GameReading reading;
  final List<BoardOption> options;
  @override
  Widget build(BuildContext context) => LiveNowBuilder(
    gameId: reading.gameId,
    builder: _sides,
  );

  /// The board's sides; while the game is in play each chip carries its
  /// count on the live sims, and a side picked then keeps it and the clock.
  Widget _sides(BuildContext context, LiveNow? live) {
    final picks = PicksScope.maybeOf(context);
    if (picks == null || reading.settlement != null || options.isEmpty) {
      return const SizedBox.shrink();
    }
    final type = context.qlType;
    Pick of(BoardOption o) => Pick.board(
      reading,
      o.market,
      team: o.team,
      side: o.side,
      line: o.line,
      chance: o.per100,
    );
    bool chosen(BoardOption o) {
      final current = picks.of(reading.gameId, o.market.name.toUpperCase());
      final pick = of(o);
      return current != null &&
          current.team == pick.team &&
          current.side == pick.side &&
          current.line == pick.line;
    }

    final any = options.any(chosen);
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.start,
      gap: QSpace.tight,
      children: [
        Text('Your pick', style: type.kicker),
        PickGrid(
          labels: [
            for (final o in options)
              switch (live) {
                final l? => switch (l.countOf(of(o))) {
                  final n? => '${of(o).sideWords} · $n in 100 live',
                  null => of(o).sideWords,
                },
                null =>
                  '${of(o).sideWords}'
                      '${o.per100 == null ? '' : ' · ${o.per100} in 100'}',
              },
          ],
          chip: (i, label) {
            final o = options[i];
            return FilterChip(
              key: ValueKey('pick-${o.market.name}-${o.team ?? o.side.name}'),
              label: label,
              // the chosen side shows by its fill: a check would widen
              // one chip and pull its column out of line
              showCheckmark: false,
              selected: chosen(o),
              onSelected: (on) async {
                final pick = of(o);
                if (!on) return picks.remove(pick.id);
                // Saved picks come with the Season Pass.
                if (await seasonPassAllows(
                  context,
                  reason: 'Saved picks come with the Season Pass.',
                )) {
                  picks.pick(live == null ? pick : await live.stamp(pick));
                }
              },
            );
          },
        ),
        Text(
          any
              ? 'In your picks. It settles with the final score.'
              : live != null
              ? 'Pick a side now and it keeps its live count at ${live.clock}. It settles with the final score.'
              : 'Pick a side and it joins your picks, across games. It settles with the final score.',
          style: type.caption,
        ),
      ],
    );
  }
}

/// Pick chips in two equal columns (owner 2026-10-01: "align the space
/// between"): each pair's sides line up row under row, every chip is as wide
/// as its column and the gap between them is the same on each row. On a phone
/// they are two columns at every phone width (owner 2026-10-03: "make sure
/// that all compact have same formatting ... make it fit 2 column like pro
/// max"): a side too long for its column shrinks to fit it, never cut, down to
/// [minScale]. A column narrower than that (a 320 zoomed display) and a wider
/// screen whose columns cannot hold the longest side stack the chips in one
/// column at full width rather than shrink the words past reading or cut one.
class PickGrid extends StatelessWidget {
  const PickGrid({super.key, required this.labels, required this.chip});

  /// Each chip's words, in order: pairs sit side by side.
  final List<String> labels;

  /// The chip for side [index], with its centred [label].
  final Widget Function(int index, Widget label) chip;

  static const gap = 8.0;

  /// A chip's own room beside its words: its padding and its label's
  /// padding (34 in the site's theme; the chips show no check), and slack.
  static const padding = 34.0, chrome = padding + 4;

  /// The least a phone's sides shrink to keep two columns: 14 → about 10
  /// px. Every phone width from 360 holds the board's longest side above it.
  static const minScale = .7;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final style =
          ChipTheme.of(context).labelStyle ??
          Theme.of(context).textTheme.labelLarge;
      final scaler = MediaQuery.textScalerOf(context);
      final direction = Directionality.of(context);
      var widest = 0.0;
      for (final words in labels) {
        final painter = TextPainter(
          text: TextSpan(text: words, style: style),
          textDirection: direction,
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        widest = math.max(widest, painter.width);
        painter.dispose();
      }
      final half = (constraints.maxWidth - gap) / 2;
      final legible =
          (half - padding) / (widest.ceilToDouble() + 1) >= minScale;
      final twoColumns =
          widest + chrome <= half || (QCompact.of(context) && legible);
      final width = twoColumns ? half : constraints.maxWidth;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (var i = 0; i < labels.length; i++)
            SizedBox(
              width: width,
              child: chip(
                i,
                SizedBox(
                  width: double.infinity,
                  // Every side sits in the longest side's width, so when that
                  // one must shrink to its column they all shrink alike: one
                  // type size across the grid.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: widest.ceilToDouble() + 1,
                      child: Text(
                        labels[i],
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        softWrap: false,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}
