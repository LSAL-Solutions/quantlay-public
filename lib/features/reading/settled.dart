import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import '../../widgets/surface.dart';
import '../landing/hero_card.dart' show HeroCardFrame;
import '../live/game_result.dart';
import 'game_reading.dart';
import 'reading_charts.dart';
import 'reading_marks.dart';
import 'reading_sections.dart';

/// The game page's settled state: how the game ended beside what tonight's
/// sims said. Everything is counted in the reading's own terms (its twenty
/// dots, its chances in 100) against the settlement's final and box score;
/// nothing is re-simulated after the fact. Shown until the week's cutover,
/// and whenever a past game is opened after it.

String _fmt(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

/// Where a value sits among twenty dots (each 5 of 100 sims), in the words
/// the week's recap used: the middle half, the outer quarter, or outside
/// nine in ten.
({double below, String words}) _placed(List<double> dots, double value) {
  final below =
      dots.where((d) => d < value).length +
      .5 * dots.where((d) => d == value).length;
  final share = below / dots.length;
  final tail = share < .5 ? share : 1 - share;
  final words = tail >= .25
      ? 'inside the middle half of the sims'
      : tail >= .05
      ? 'in the outer quarter of the sims'
      : 'outside nine in ten of the sims';
  return (below: below, words: words);
}

/// The final and what resolved: the settled game's first card.
class SettledSummary extends StatelessWidget {
  const SettledSummary({
    super.key,
    required this.reading,
    required this.settlement,
  });
  final GameReading reading;
  final ReadingSettlement settlement;

  @override
  Widget build(BuildContext context) {
    final r = reading, s = settlement, g = r.game;
    final type = context.qlType, scheme = context.qlScheme;
    final ink = QuantlayReadingColors.of(context);
    final winner = s.home > s.away
        ? r.home
        : s.away > s.home
        ? r.away
        : null;
    final by = (s.home - s.away).abs();
    final headline = winner == null
        ? 'A tie, ${s.away}–${s.home}'
        : '${teamName(r, winner)} won by $by';
    final lead = g.win[r.away]! >= g.win[r.home]! ? r.away : r.home;
    // The margin dots run away minus home.
    final margin = (s.away - s.home).toDouble();
    final marginDots = g.marginDots, totalDots = g.total?.dots ?? const [];
    final landed = marginDots.length == 20 ? _placed(marginDots, margin) : null;
    final total = (s.home + s.away).toDouble();
    int dotsPast(List<double> dots, bool Function(double) past) =>
        5 * dots.where(past).length;
    final rows = <({String question, String sims, String result, bool? held})>[
      (
        question: '${teamName(r, lead)} win',
        sims: '${g.win[lead]} in 100',
        result: winner == lead
            ? 'Won'
            : winner == null
            ? 'Tied'
            : 'Lost',
        held: winner == null ? null : winner == lead,
      ),
      if (g.board?.total case final line?)
        (
          question: 'Over $line points',
          sims: '${dotsPast(totalDots, (d) => d > line)} in 100',
          result: '${_fmt(total)} · ${total > line ? 'over' : 'under'}',
          held:
              totalDots.length != 20 ||
                  totalDots.where((d) => d > line).length * 2 == 20
              ? null
              : (totalDots.where((d) => d > line).length > 10) ==
                    (total > line),
        ),
      if ((g.board?.favourite, g.board?.spread) case (final fav?, final line?)
          when marginDots.length == 20)
        (
          question: '${teamName(r, fav)} by ${_fmt(-line)} or more',
          sims:
              '${dotsPast(marginDots, (d) => fav == r.away ? d > -line : d < line)} in 100',
          result: (fav == r.away ? margin > -line : margin < line)
              ? 'Covered'
              : 'Did not',
          held: null,
        ),
    ];
    final settledProps = [
      for (final p in r.props)
        if (s.leanHeld(p) case final held?) (p, held),
    ];
    final held = settledProps.where((e) => e.$2).length;
    final strong = settledProps.where((e) => (e.$1.lean?.per100 ?? -1) >= 70).toList();
    final strongHeld = strong.where((e) => e.$2).length;
    final bars = QuantlayBarTokens.of(context);
    final surfaces = QuantlaySurfaces.of(context);
    // A part of the card set on the tile, as the hero card sets its figures.
    Widget tile(Widget child) => DecoratedBox(
      decoration: BoxDecoration(
        color: surfaces.tile,
        borderRadius: BorderRadius.circular(QuantlaySurfaces.tileRadius),
      ),
      child: Padding(
        padding: context.qlSpacing.controlPadding,
        child: child,
      ),
    );
    // The hero card's own paper, the card above it on this page, its corners
    // and its tiles (owner 2026-10-13: "does not appear to follow site theme
    // on ground and chroma. its flat"); the winner and the loser in their
    // own colours, as the bars beside them wear them.
    return HeroCardFrame(
      card: true,
      child: QSurfaceScope(
        role: QSurfaceRole.sheet,
        child: QSelectableCard(
          child: Padding(
            padding: context.qlSpacing.cardPadding,
            child: QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.snug,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.official ? 'Final' : 'Final · Provisional',
                        style: type.kicker,
                      ),
                    ),
                    Text(
                      '${r.away} ${s.away} · ${r.home} ${s.home}${s.overtime ? ' · OT' : ''}',
                      style: type.dataStrong,
                    ),
                  ],
                ),
                Semantics(
                  header: true,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        if (winner != null) ...[
                          TextSpan(
                            text: teamName(r, winner),
                            style: TextStyle(
                              color: bars.teamBar(winner, scheme.onSurface),
                            ),
                          ),
                          TextSpan(text: ' won by $by'),
                        ] else
                          TextSpan(text: headline),
                      ],
                    ),
                    style: type.headline,
                  ),
                ),
                tile(_Periods(reading: r, settlement: s)),
                if (landed != null) ...[
                  Text('Where it landed', style: type.kicker),
                  QuantileDotPlot(
                    dots: marginDots,
                    line: margin,
                    unit: 'points, ${r.away} minus ${r.home}',
                    height: 88,
                  ),
                  Text(
                    'The sims had the ${teamName(r, lead)} ${g.win[lead]} in 100. '
                    'The final margin landed ${landed.words}: '
                    '${_fmt(landed.below)} of their 20 dots fell below it.',
                    style: type.body.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
                Text('What resolved', style: type.kicker),
                tile(
                  QColumn(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    gap: QSpace.tight,
                    children: [
                      for (final row in rows)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          spacing: context.qlSpacing.horizontal(QSpace.snug),
                          children: [
                            Expanded(child: Text(row.question, style: type.label)),
                            Text(row.sims, style: type.data),
                            SizedBox(
                              width: 104,
                              child: Text(
                                row.result,
                                textAlign: TextAlign.end,
                                style: type.label.copyWith(
                                  color: row.held == null
                                      ? scheme.onSurface
                                      : row.held!
                                      ? ink.over
                                      : ink.under,
                                ),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                if (settledProps.isNotEmpty)
                  Text(
                    '$held of ${settledProps.length} props went the way they leaned'
                    '${strong.isEmpty ? '' : ' · strong leans $strongHeld of ${strong.length}'}.',
                    style: type.bodyLarge,
                  ),
                Text(
                  s.official
                      ? 'Settled on the league’s record.'
                      : 'Settled on ${s.source}’s box score; official when the league’s record posts.',
                  style: type.caption.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The score by period, the away side above the home side.
class _Periods extends StatelessWidget {
  const _Periods({required this.reading, required this.settlement});
  final GameReading reading;
  final ReadingSettlement settlement;
  @override
  Widget build(BuildContext context) {
    final r = reading, s = settlement, type = context.qlType;
    final bars = QuantlayBarTokens.of(context);
    final onSurface = context.qlScheme.onSurface;
    final heads = [
      for (var i = 0; i < s.periods.length; i++) i < 4 ? 'Q${i + 1}' : 'OT',
      'T',
    ];
    // Each side in its own colour on its game's page, the ink elsewhere.
    TableRow row(String team, List<int> cells, int total) {
      final own = bars.teamBar(team, onSurface);
      return TableRow(
        children: [
          Text(team, style: type.label.copyWith(color: own)),
          for (final c in cells)
            Text('$c', textAlign: TextAlign.end, style: type.data),
          Text(
            '$total',
            textAlign: TextAlign.end,
            style: type.dataStrong.copyWith(color: own),
          ),
        ],
      );
    }
    return Semantics(
      label:
          'By quarter: ${r.away} ${[for (final p in s.periods) p.away].join(', ')}; '
          '${r.home} ${[for (final p in s.periods) p.home].join(', ')}',
      excludeSemantics: true,
      child: Table(
        columnWidths: const {0: FlexColumnWidth(2)},
        defaultColumnWidth: const FlexColumnWidth(),
        children: [
          TableRow(
            children: [
              const SizedBox.shrink(),
              for (final h in heads)
                Text(h, textAlign: TextAlign.end, style: type.caption),
            ],
          ),
          row(r.away, [for (final p in s.periods) p.away], s.away),
          row(r.home, [for (final p in s.periods) p.home], s.home),
        ],
      ),
    );
  }
}

/// The game is in play and no live rerun is published for it yet: the live
/// score and clock from the feed, heading the Live tab above tonight's
/// pregame overview, and the card says what the numbers below are.
class LiveNotice extends StatelessWidget {
  const LiveNotice({super.key, required this.reading, required this.result});
  final GameReading reading;
  final GameResult result;
  @override
  Widget build(BuildContext context) {
    final r = reading, type = context.qlType;
    final score = result.score;
    final ink = QuantlayReadingColors.of(context);
    return ReadingCard(
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.tight,
        children: [
          Row(
            spacing: context.qlSpacing.horizontal(QSpace.tight),
            children: [
              LivePip(color: ink.over),
              Expanded(
                child: Text(
                  score == null
                      ? 'Live'
                      : 'Live · ${score.status}',
                  style: type.kicker,
                ),
              ),
              if (score != null)
                Text(
                  '${r.away} ${score.awayScore ?? 0} · ${r.home} ${score.homeScore ?? 0}',
                  style: type.dataStrong,
                ),
            ],
          ),
          Text(
            r.isMarginal
                ? 'No live update is published for this forecast yet. The numbers below are the saved pregame reading.'
                : 'No live rerun is published for this game yet, so the numbers below are tonight’s sims from before kickoff. Once one is, this tab reruns the sims from the exact spot after every change of possession and every score.',
            style: type.body,
          ),
        ],
      ),
    );
  }
}

/// The game is over by the feed, and its box score has not settled yet.
class SettlingNotice extends StatelessWidget {
  const SettlingNotice({
    super.key,
    required this.reading,
    required this.result,
  });
  final GameReading reading;
  final GameResult result;
  @override
  Widget build(BuildContext context) {
    final r = reading, type = context.qlType;
    return ReadingCard(
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.tight,
        children: [
          Row(
            children: [
              Expanded(child: Text('Final', style: type.kicker)),
              Text(
                '${r.away} ${result.away} · ${r.home} ${result.home}',
                style: type.dataStrong,
              ),
            ],
          ),
          Text(
            'Settling: the box score follows the final within minutes, and each prop settles with it.',
            style: type.body,
          ),
        ],
      ),
    );
  }
}

/// A prop's result once settled: which side won, its value, and whether the
/// lean held. Void when its player did not play.
class SettledResult extends StatelessWidget {
  const SettledResult({
    super.key,
    required this.prop,
    required this.settlement,
  });
  final ReadingProp prop;
  final ReadingSettlement settlement;
  @override
  Widget build(BuildContext context) {
    final p = prop, type = context.qlType;
    final ink = QuantlayReadingColors.of(context);
    final outcome = settlement.outcome(p);
    if (outcome == null) return const SizedBox.shrink();
    final v = settlement.values[p.id];
    final held = settlement.leanHeld(p);
    final words = switch (outcome) {
      PropOutcome.voided => 'Void · did not play',
      PropOutcome.push => 'Push · ${_fmt(v!)} ${p.words}',
      PropOutcome.over when p.binary => 'Yes',
      PropOutcome.under when p.binary => 'No',
      PropOutcome.over => 'Over · ${_fmt(v!)} ${p.words}',
      PropOutcome.under => 'Under · ${_fmt(v!)} ${p.words}',
    };
    final color = switch (outcome) {
      PropOutcome.over => ink.over,
      PropOutcome.under => ink.under,
      _ => context.qlScheme.onSurfaceVariant,
    };
    return Semantics(
      label:
          '$words. ${held == null
              ? ''
              : held
              ? 'The lean held.'
              : 'The lean missed.'}',
      excludeSemantics: true,
      child: Row(
        spacing: context.qlSpacing.horizontal(QSpace.tight),
        children: [
          Expanded(
            child: Text(words, style: type.label.copyWith(color: color)),
          ),
          if (held != null)
            Text(
              held ? 'Lean held' : 'Lean missed',
              style: type.caption.copyWith(
                color: context.qlScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}
