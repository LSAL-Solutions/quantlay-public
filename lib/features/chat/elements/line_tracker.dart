import 'package:flutter/material.dart';

import '../../../model/game_clock.dart';
import '../../../theme.dart';
import '../../live/live_game.dart';
import '../../picks/live_picks.dart';
import 'element_parts.dart';

/// Where a tracked line stands: the Desk proposed it, the reader saved it,
/// the book moved it since, the game kicked off, and then it won, lost,
/// pushed or was voided (as books settle a line whose player did not play).
enum TrackedLineStatus {
  proposed,
  saved,
  moved,
  kickoff,
  won,
  lost,
  push,
  voided,
}

/// A line the reader follows: one side of one market in one game. [book]
/// and [price] only say where the line was found, as the book prints it
/// ("DraftKings", "-110"); nothing here weighs a price (win-only).
@immutable
class TrackedLine {
  const TrackedLine({
    required this.id,
    required this.gameId,
    required this.gameLabel,
    required this.market,
    required this.side,
    required this.status,
    this.line,
    this.book,
    this.price,
    this.kickoff,
    this.savedLine,
    this.currentLine,
    this.liveCount,
    this.liveClock,
    this.liveMarginal = false,
    this.atProposal,
  });
  final String id, gameId;

  /// "KC at LV".
  final String gameLabel;

  /// "Jaylen Warren rush yards", "Total points".
  final String market;

  /// "Over", "Under", "Yes", or a team.
  final String side;

  /// The line; none for a moneyline, or when [side] already says it
  /// ("KC −2.5").
  final double? line;
  final TrackedLineStatus status;
  final String? book, price;
  final DateTime? kickoff;

  /// The line when the reader saved it, and the line now.
  final double? savedLine, currentLine;

  /// While the game is in play: the line's count in 100 live sims now, the
  /// clock it stands at ("Q3 6:14"), and its count when the Desk proposed
  /// it (or when it was saved, live).
  final int? liveCount, atProposal;
  final String? liveClock;
  final bool liveMarginal;

  /// This line settled, or in play, as this device reads its game.
  TrackedLine copyWith({
    TrackedLineStatus? status,
    int? liveCount,
    String? liveClock,
    bool? liveMarginal,
    int? atProposal,
  }) => TrackedLine(
    id: id,
    gameId: gameId,
    gameLabel: gameLabel,
    market: market,
    side: side,
    status: status ?? this.status,
    line: line,
    book: book,
    price: price,
    kickoff: kickoff,
    savedLine: savedLine,
    currentLine: currentLine,
    liveCount: liveCount ?? this.liveCount,
    liveClock: liveClock ?? this.liveClock,
    liveMarginal: liveMarginal ?? this.liveMarginal,
    atProposal: atProposal ?? this.atProposal,
  );
}

String _num(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

/// The side with its line: "Over 65.5", "KC −2.5", "KC to win".
String _sideLine(TrackedLine l) => [
  if (l.side.isNotEmpty) l.side,
  if (l.line case final line?) _num(line),
].join(' ');

/// A line the Desk proposes to track (assistant-ui's generative status card,
/// owner 2026-09-30, in the site's own theme): the game and kickoff, the
/// market and side at its line (with the book that has it), a step track
/// (Proposed, Saved, Kickoff, Settled) with the current step marked, "Saved
/// at 65.5 · now 67.5" once the line has moved (an arrow, no colour and no
/// judgement), and Accept / Not now while it is proposed. Accepted, it reads
/// "In your saved picks". Win-only: no edge, value or price is ever weighed
/// here.
class LineTrackerCard extends StatelessWidget {
  const LineTrackerCard({
    super.key,
    required this.line,
    this.onAccept,
    this.onDismiss,
    this.accepted = false,
  });
  final TrackedLine line;
  final VoidCallback? onAccept, onDismiss;
  final bool accepted;

  static const _steps = ['Proposed', 'Saved', 'Kickoff', 'Settled'];

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme, type = context.qlType;
    final l = line;
    var step = switch (l.status) {
      TrackedLineStatus.proposed => 0,
      TrackedLineStatus.saved || TrackedLineStatus.moved => 1,
      TrackedLineStatus.kickoff => 2,
      TrackedLineStatus.won ||
      TrackedLineStatus.lost ||
      TrackedLineStatus.push ||
      TrackedLineStatus.voided => 3,
    };
    if (accepted && step == 0) step = 1;
    final settled = switch (l.status) {
      TrackedLineStatus.won => 'Won',
      TrackedLineStatus.lost => 'Lost',
      TrackedLineStatus.push => 'Push',
      TrackedLineStatus.voided => 'Void',
      _ => null,
    };
    final labels = [..._steps.take(3), settled ?? _steps[3]];
    final moved =
        l.savedLine != null &&
        l.currentLine != null &&
        l.savedLine != l.currentLine;
    final place = [?l.book, ?l.price].join(' ');
    final proposing = step == 0 && !accepted;
    return Semantics(
      container: true,
      label:
          '${l.gameLabel}. ${[l.market, _sideLine(l)].where((w) => w.isNotEmpty).join(', ')}. '
          'Step: ${labels[step]}.',
      child: DecoratedBox(
        decoration: elementSurface(context, radius: context.qlShapes.lgInc),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ExcludeSemantics(
                child: Text(
                  [
                    l.gameLabel,
                    if (l.kickoff != null)
                      GameClock.readerLabel(l.kickoff!, compact: true),
                  ].join(' · '),
                  style: type.kicker,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 4),
              ExcludeSemantics(
                child: Text(
                  [
                    l.market,
                    _sideLine(l),
                  ].where((w) => w.isNotEmpty).join(' · '),
                  style: weighted(type.bodyEmphasis, FontWeight.w600),
                ),
              ),
              if (place.isNotEmpty)
                ExcludeSemantics(
                  child: Text('Found at $place', style: type.caption),
                ),
              const SizedBox(height: 14),
              _Track(labels: labels, step: step),
              if (l.liveClock != null && settled == null) ...[
                const SizedBox(height: 10),
                _LiveNow(line: l),
              ],
              if (moved) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      l.currentLine! > l.savedLine!
                          ? Icons.arrow_upward
                          : Icons.arrow_downward,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                      semanticLabel: l.currentLine! > l.savedLine!
                          ? 'Moved up'
                          : 'Moved down',
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Saved at ${_num(l.savedLine!)} · now ${_num(l.currentLine!)}',
                        style: type.body.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (proposing) ...[
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    TextButton(
                      onPressed: onDismiss,
                      child: const Text('Not now'),
                    ),
                    FilledButton(
                      onPressed: onAccept,
                      child: const Text('Accept'),
                    ),
                  ],
                ),
              ] else if (accepted) ...[
                const SizedBox(height: 10),
                Semantics(
                  liveRegion: true,
                  child: Row(
                    children: [
                      Icon(
                        Icons.bookmark_added_outlined,
                        size: 18,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Text('In your saved picks', style: type.label),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The line in play: its count in 100 live sims now, beside its count
/// when the Desk proposed it. Win-only: counts, never a price.
class _LiveNow extends StatelessWidget {
  const _LiveNow({required this.line});
  final TrackedLine line;

  @override
  Widget build(BuildContext context) {
    final l = line, type = context.qlType;
    final now = l.liveCount;
    return Semantics(
      label:
          'Live, ${l.liveClock}: ${now == null ? 'not counted yet' : l.liveMarginal ? '$now/100' : '$now in 100 live sims'}'
          '${l.atProposal == null ? '' : ', ${l.atProposal} in 100 when proposed'}',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        spacing: 8,
        children: [
          Expanded(
            child: Text('Live · ${l.liveClock}', style: type.kicker),
          ),
          OutOfHundred(
            now,
            color: bandInk(context, now == null ? null : LiveBand.of(now)),
          ),
          if (l.atProposal case final at?)
            Text('at proposal $at/100', style: type.caption),
        ],
      ),
    );
  }
}

/// Four steps joined by a rule: done steps and the rule behind them in the
/// primary, the current step a filled primary dot with its label in bold,
/// the steps to come in the outline.
class _Track extends StatelessWidget {
  const _Track({required this.labels, required this.step});
  final List<String> labels;
  final int step;

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme, type = context.qlType;
    Widget dot(int i) {
      final done = i < step, now = i == step;
      return DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: done || now ? scheme.primary : Colors.transparent,
          border: Border.all(
            color: done || now ? scheme.primary : scheme.outline,
            width: 2,
          ),
        ),
        child: SizedBox.square(
          dimension: now ? 14 : 12,
          child: done
              ? Icon(Icons.check, size: 8, color: scheme.onPrimary)
              : null,
        ),
      );
    }

    return ExcludeSemantics(
      child: Column(
        children: [
          SizedBox(
            height: 14,
            child: Row(
              children: [
                for (var i = 0; i < labels.length; i++) ...[
                  if (i > 0)
                    Expanded(
                      child: Container(
                        height: 2,
                        color: i <= step
                            ? scheme.primary
                            : scheme.outlineVariant,
                      ),
                    ),
                  dot(i),
                ],
              ],
            ),
          ),
          const SizedBox(height: 6),
          // Each label sits under its dot: the dots stand at thirds, so the
          // labels take the same fractions of the width.
          Stack(
            children: [
              for (var i = 0; i < labels.length; i++)
                Align(
                  alignment: Alignment(-1 + 2 * i / (labels.length - 1), 0),
                  child: Text(
                    labels[i],
                    style: i == step
                        ? weighted(type.labelMedium, FontWeight.w700)
                        : type.labelMedium.copyWith(
                            color: i < step
                                ? scheme.onSurface
                                : scheme.onSurfaceVariant,
                          ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
