import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import '../../widgets/quantlay_footer.dart';
import '../explorer/explorer_bundle.dart';
import '../explorer/odds.dart';
import '../markets/market_contract.dart';
import 'calibrated_gap.dart';

/// One entry point for the reason; all arithmetic and shortlist rows live in
/// the shared detail sheet, leaving the weather band and path canvas intact.
class WhyThisGameButton extends StatelessWidget {
  const WhyThisGameButton({
    super.key,
    required this.bundle,
    this.slate,
    this.failed = false,
  });
  final GameIdentity bundle;
  final CalibratedGapSlate? slate;
  final bool failed;
  @override
  Widget build(BuildContext context) => TextButton(
    key: const ValueKey('why-this-game'),
    onPressed: () => quantlayInfo(context, 'Why this game', [
      WhyThisGameDetails(bundle: bundle, slate: slate, failed: failed),
    ]),
    child: const Text('Why this game →'),
  );
}

class CalibratedGapReason extends StatelessWidget {
  const CalibratedGapReason({
    super.key,
    required this.gap,
    this.compact = false,
  });
  final CalibratedGap gap;
  final bool compact;
  @override
  Widget build(BuildContext context) => QColumn(
    key: const ValueKey('featured-selection-reason'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    gap: QSpace.tight,
    children: [
      QWrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _GapChip('${gap.isMock ? 'Sample · ' : ''}${gap.gapLabel}'),
          Text(
            '${gap.percentileLabel} ${gap.percentileContext} · inside ${gap.calibration.bandLabel}',
            style: context.qlType.caption,
          ),
        ],
      ),
      Text(gap.sentence, style: context.qlType.bodyLarge),
    ],
  );
}

class _GapChip extends StatelessWidget {
  const _GapChip(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: context.qlSpacing.horizontal(QSpace.tight),
      vertical: context.qlSpacing.vertical(QSpace.hair),
    ),
    decoration: BoxDecoration(
      color: context.qlScheme.inverseSurface,
      borderRadius: BorderRadius.circular(context.qlShapes.xs),
    ),
    child: Text(
      label,
      style: context.qlType.data.copyWith(
        color: context.qlScheme.onInverseSurface,
      ),
    ),
  );
}

class WhyThisGameDetails extends StatefulWidget {
  const WhyThisGameDetails({
    super.key,
    required this.bundle,
    this.slate,
    this.failed = false,
  });
  final GameIdentity bundle;
  final CalibratedGapSlate? slate;
  final bool failed;
  @override
  State<WhyThisGameDetails> createState() => _WhyThisGameDetailsState();
}

class _WhyThisGameDetailsState extends State<WhyThisGameDetails> {
  CalibratedGap? selected;
  Timer? expiry;
  bool expired = false;

  @override
  void initState() {
    super.initState();
    bindExpiry();
  }

  void bindExpiry() {
    expiry?.cancel();
    expired = false;
    final until = widget.slate?.validUntil;
    if (until != null && widget.slate?.isMock != true) {
      expiry = Timer(until.difference(DateTime.now()), () {
        if (mounted) setState(() => expired = true);
      });
    }
  }

  @override
  void didUpdateWidget(covariant WhyThisGameDetails oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.slate != widget.slate) {
      selected = null;
      bindExpiry();
    }
  }

  @override
  void dispose() {
    expiry?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final slate = widget.slate;
    final current = !expired && slate?.currentAt(DateTime.now()) == true;
    final winner = current ? slate!.winner : null;
    final local = slate?.shortlist
        .where((c) => c.bundle.snapshotKey == widget.bundle.snapshotKey)
        .firstOrNull;
    final gap = selected ?? local ?? winner;
    return QColumn(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.roomy,
      children: [
        Text(
          '${widget.bundle.awayCode} at ${widget.bundle.homeCode} · W${widget.bundle.week} ${widget.bundle.season}',
          style: context.qlType.headline,
        ),
        if (slate?.isMock == true)
          Text(
            'SAMPLE DATA · STATE-CONDITIONED HISTORY + QUOTES',
            style: context.qlType.kicker,
          ),
        Text(
          'Where this market lands in this state’s history.',
          style: context.qlType.finding,
        ),
        Text(
          'Each saved state has its own historical market distribution. Calibration places the current line within that distribution; the gap compares the saved forecast with the quote for the same outcome.',
          style: context.qlType.bodyLarge,
        ),
        if (winner == null)
          Text(
            widget.failed
                ? 'This state’s comparison could not be loaded.'
                : slate == null
                ? 'No state-conditioned history has been supplied for this matchup.'
                : !current
                ? 'The weekly comparison has expired. The historical state remains available while its quote is refreshed.'
                : 'No market line falls inside its state’s historical band in this slate.',
            style: context.qlType.body,
          ),
        if (gap != null && current) ...[
          Text(
            '${gap.bundle.awayCode} at ${gap.bundle.homeCode} · ${gap.definition.label}',
            style: context.qlType.finding,
          ),
          Text(
            'HISTORICAL RANGE FOR THIS STATE${gap.isMock ? ' · SAMPLE' : ''}',
            style: context.qlType.kicker,
          ),
          _GapDistribution(gap: gap),
          _StatePercentiles(gap: gap),
          Text(
            'The line sits at ${gap.percentileLabel}: '
            '${grouped(gap.calibration.values.where((v) => v <= (gap.definition.line ?? 0)).length)} of '
            '${grouped(gap.calibration.sampleCount)} ${gap.isMock ? 'sample historical' : 'historical'} '
            'settlements for this state are at or below ${marketNumber(gap.definition.line ?? 0)}.',
            style: context.qlType.body,
          ),
          Text(
            '${grouped(gap.calibration.sampleCount)} ${gap.isMock ? 'sample historical outcomes' : 'historical outcomes'} · '
            '${periodLabel(gap.definition.period)} · conditioned on ${gap.bundle.awayCode} at ${gap.bundle.homeCode}’s saved state.',
            style: context.qlType.caption,
          ),
          Text('THE GAP', style: context.qlType.kicker),
          Text(gap.sentence, style: context.qlType.bodyLarge),
          Text(
            'Saved forecast: ${grouped(gap.count)} / ${grouped(gap.denominator)} = ${(gap.chance * 100).toStringAsFixed(1)}%\n'
            '${gap.isMock ? 'Sample quote' : 'Quote'}: ${americanLabel(gap.quote.american)} → ${(gap.quote.impliedChance * 100).toStringAsFixed(1)}%\n'
            '${gap.marginRemoved ? 'Paired price, margin removed: ${(gap.priceChance * 100).toStringAsFixed(1)}%\n' : ''}'
            'Difference: ${gap.gapLabel}',
            style: context.qlType.data,
          ),
          Text(
            gap.isMock
                ? 'The historical cohorts and quotes are illustrative. Saved simulation counts come from the retained forecast.'
                : gap.marginRemoved
                ? 'The same source’s complementary prices supply the margin adjustment.'
                : 'Quote conversion is before the bookmaker’s margin.',
            style: context.qlType.caption,
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('State & sources'),
            children: [
              SelectableText(
                'State: ${gap.calibration.stateKey}\n'
                'Market scope: ${gap.calibration.marketKey}\n'
                'History: ${gap.calibration.source}\n'
                '${gap.calibration.digest.isEmpty ? '' : 'History SHA-256: ${gap.calibration.digest}\n'}'
                'Quote: ${gap.quote.source}\n'
                'Forecast: ${gap.bundle.member.digest}\n'
                'Comparison: ${slate!.source}\n'
                '${slate.isMock ? 'Illustrative data; no live quote timestamp.' : 'Prices checked: ${slate.asOf.toUtc()} · Expires: ${slate.validUntil.toUtc()}'}\n'
                'Percentile: F≤(line) in state-conditioned history, including ties. '
                'Forecast counts use the complete saved population. Changing state or measurement selects a different historical reference.',
                style: context.qlType.caption,
              ),
            ],
          ),
        ],
        if (winner != null && slate != null) ...[
          const Divider(height: 1),
          Text(
            'HOW IT WAS PICKED · W${slate.week} ${slate.season}',
            style: context.qlType.kicker,
          ),
          Text(
            'One market per game, largest gap first, with each line inside its own state’s historical ${winner.calibration.bandLabel} range. Tap a row to inspect that state.',
            style: context.qlType.caption,
          ),
          QColumn(
            mainAxisSize: MainAxisSize.min,
            gap: QSpace.hair,
            children: [
              for (final candidate in slate.shortlist)
                _ShortlistRow(
                  gap: candidate,
                  selected: candidate == gap,
                  onTap: () => setState(() => selected = candidate),
                ),
            ],
          ),
        ],
        if (current && slate != null) ...[
          Text(
            '${slate.widerTails} wider gap${slate.widerTails == 1 ? '' : 's'} outside their state ranges. '
            '${slate.tails.length} tail market${slate.tails.length == 1 ? '' : 's'} excluded in total.',
            style: context.qlType.caption,
          ),
          Text(
            '${slate.gamesReviewed} games · ${slate.marketsReviewed} markets compared · '
            '${slate.unavailableMarkets} without matching history or quotes${slate.isMock ? ' · sample comparison' : ''}.',
            style: context.qlType.caption,
          ),
        ],
      ],
    );
  }
}

class _ShortlistRow extends StatelessWidget {
  const _ShortlistRow({
    required this.gap,
    required this.selected,
    required this.onTap,
  });
  final CalibratedGap gap;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: Material(
      color: selected
          ? context.qlScheme.surfaceContainerHighest
          : Colors.transparent,
      borderRadius: BorderRadius.circular(context.qlShapes.xs),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: context.qlSpacing.controlPadding,
          child: QRow(
            children: [
              Expanded(
                child: QColumn(
                  gap: QSpace.hair,
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${gap.bundle.awayCode} at ${gap.bundle.homeCode}',
                      style: context.qlType.label,
                    ),
                    Text(
                      '${gap.definition.label} · ${gap.percentileLabel} ${gap.percentileContext}',
                      style: context.qlType.caption,
                    ),
                  ],
                ),
              ),
              QColumn(
                gap: QSpace.hair,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(gap.gapLabel, style: context.qlType.data),
                  Text('IN STATE RANGE', style: context.qlType.kicker),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// All three reads share the selected market's conditioned settlement history.
class _StatePercentiles extends StatelessWidget {
  const _StatePercentiles({required this.gap});
  final CalibratedGap gap;

  @override
  Widget build(BuildContext context) => QColumn(
    gap: QSpace.tight,
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      QRow(
        children: [
          for (final (label, percentile) in const [
            ('P10', .1),
            ('P50 · MEDIAN', .5),
            ('P90', .9),
          ])
            Expanded(
              child: QColumn(
                gap: QSpace.hair,
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: context.qlType.kicker),
                  Text(
                    '${gap.calibration.valueAt(percentile)}',
                    style: context.qlType.data,
                  ),
                ],
              ),
            ),
        ],
      ),
      Text(
        '${measureLabel(gap.definition.species)} · P10–P90 contains the middle 80%; P50 is the median settlement.',
        style: context.qlType.caption,
      ),
    ],
  );
}

class _GapDistribution extends StatelessWidget {
  const _GapDistribution({required this.gap});
  final CalibratedGap gap;
  @override
  Widget build(BuildContext context) => QColumn(
    gap: QSpace.tight,
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'LINE ${marketNumber(gap.definition.line ?? 0)} · ${gap.percentileLabel} IN STATE HISTORY',
        style: context.qlType.kicker,
      ),
      Semantics(
        image: true,
        label:
            '${gap.isMock ? 'Sample historical' : 'Historical'} market distribution for this state. The line is at ${gap.percentileLabel}. Matching outcomes are highlighted.',
        child: SizedBox(
          height: 144,
          child: CustomPaint(
            painter: _GapPainter(
              gap,
              context.qlScheme.outlineVariant,
              context.qlColors.simulation,
              context.qlScheme.onSurface,
            ),
          ),
        ),
      ),
      QRow(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('${gap.calibration.values.first}', style: context.qlType.data),
          Text('${gap.calibration.values.last}', style: context.qlType.data),
        ],
      ),
    ],
  );
}

class _GapPainter extends CustomPainter {
  const _GapPainter(this.gap, this.muted, this.accent, this.ink);
  final CalibratedGap gap;
  final Color muted, accent, ink;
  @override
  void paint(Canvas canvas, Size size) {
    final lo = gap.calibration.values.first, hi = gap.calibration.values.last;
    final span = math.max(1, hi - lo + 1);
    final bins = List<int>.filled(math.min(span, 64), 0);
    final hits = List<int>.filled(bins.length, 0);
    for (final v in gap.calibration.values) {
      final i = ((v - lo) / span * bins.length).floor().clamp(
        0,
        bins.length - 1,
      );
      bins[i]++;
      if (gap.definition.matches(v)) hits[i]++;
    }
    final bandLeft = (gap.calibration.low - lo) / span * size.width;
    final bandRight = (gap.calibration.high - lo + 1) / span * size.width;
    canvas.drawRect(
      Rect.fromLTRB(bandLeft, 0, bandRight, size.height),
      Paint()..color = accent.withValues(alpha: .08),
    );
    final peak = bins.reduce(math.max), width = size.width / bins.length;
    for (var i = 0; i < bins.length; i++) {
      final height = bins[i] / peak * (size.height - 4);
      canvas.drawRect(
        Rect.fromLTWH(
          i * width,
          size.height - height,
          math.max(1, width - 1),
          height,
        ),
        Paint()..color = muted,
      );
      final hitHeight = hits[i] / peak * (size.height - 4);
      canvas.drawRect(
        Rect.fromLTWH(
          i * width,
          size.height - hitHeight,
          math.max(1, width - 1),
          hitHeight,
        ),
        Paint()..color = accent,
      );
    }
    final x = (((gap.definition.line ?? 0) - lo) / span * size.width).clamp(
      0.0,
      size.width,
    );
    for (double y = 0; y < size.height; y += 8) {
      canvas.drawLine(
        Offset(x, y),
        Offset(x, math.min(y + 4, size.height)),
        Paint()
          ..color = ink
          ..strokeWidth = 1,
      );
    }
  }

  @override
  bool shouldRepaint(_GapPainter old) =>
      old.gap != gap ||
      old.muted != muted ||
      old.accent != accent ||
      old.ink != ink;
}
