import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/equivalent_odds.dart';
import '../markets/market_question_label.dart';
import '../markets/market_contract.dart';
import '../workspace/workspace_panels.dart';
import 'explorer_bundle.dart';
import 'explorer_controller.dart';
import 'finding_threshold_ladder.dart';
import 'score_distribution.dart';

/// The claim has one owner: the applied question. Prices belong in the rail.
class GameFinding extends StatelessWidget {
  const GameFinding({super.key, required this.controller, this.actions});
  final ExplorerController controller;
  final Widget? actions;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final c = controller, b = c.bundle;
      if (b == null) return const SizedBox.shrink();
      final d = c.selectedDefinition;
      final historyDefinition =
          d ?? (!c.hasFilter ? c.defaultGap?.definition : null);
      final history = historyDefinition == null
          ? null
          : c.historyFor(historyDefinition);
      final rank = history?.percentileOf(historyDefinition?.line ?? 0);
      final inBand =
          rank != null && rank >= history!.lower && rank <= history.upper;
      final all = ScoreDistribution(b.distributions[ExplorerMetric.margin]!);
      final questionClaim = d != null
          ? marketQuestionClaim(d)
          : c.market.hasApplied
          ? _queryClaim(c.market.applied!)
          : c.questionLabel;
      final sentence = !c.hasFilter
          ? 'Among all games we ran, the median finish is ${scoreLabel(b, ExplorerMetric.margin, all.percentile(.5)!)}; the middle 80 in 100 run from ${scoreLabel(b, ExplorerMetric.margin, all.low!)} to ${scoreLabel(b, ExplorerMetric.margin, all.high!)}.'
          : '$questionClaim in about ${(100 * c.fullCount / b.populationCount).round()} of every 100 games we ran.';
      final thresholds = c.market.hasApplied
          ? c.market.applied!.clauses
          : d == null
          ? const <MarketClause>[]
          : [MarketClause(id: 'quick', definition: d)];
      return WorkspacePanel(
        key: const ValueKey('game-finding'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            _FindingHead(controller: c),
            if (c.hasFilter &&
                (c.market.result == null ||
                    (c.market.result!.pushes == 0 &&
                        c.market.result!.voided == 0 &&
                        c.market.result!.unknown == 0)))
              EquivalentOdds(chance: c.fullCount / b.populationCount),
            Text(
              sentence,
              key: const ValueKey('game-finding-sentence'),
              style: QuantlayTypography.editorial(
                context.qlText.headlineSmall!,
              ),
            ),
            Wrap(
              spacing: 24,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TweenAnimationBuilder<int>(
                      key: ValueKey('finding-count:${b.snapshotKey}'),
                      tween: IntTween(begin: c.fullCount, end: c.fullCount),
                      duration: context.qlStoryMotion,
                      curve: Curves.easeOutCubic,
                      builder: (context, count, _) => Text(
                        grouped(count),
                        key: const ValueKey('game-finding-count'),
                        semanticsLabel: grouped(c.fullCount),
                        style: context.qlType.dataLarge,
                      ),
                    ),
                    Text(
                      'OF ${grouped(b.populationCount)} GAMES',
                      style: context.qlType.kicker,
                    ),
                  ],
                ),
                if (rank != null)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'P${(rank * 100).round()}',
                        key: const ValueKey('game-finding-percentile'),
                        style: context.qlType.dataMedium,
                      ),
                      Text(
                        'OF THIS LINE’S HISTORY',
                        style: context.qlType.kicker,
                      ),
                    ],
                  ),
              ],
            ),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: context.qlScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  Text(
                    history == null
                        ? 'STATE HISTORY'
                        : '${history.isMock ? 'SAMPLE HISTORY · ' : ''}${inBand ? 'INSIDE' : 'OUTSIDE'} ${history.bandLabel}',
                    style: context.qlType.kicker,
                  ),
                  if (rank != null)
                    SizedBox(
                      height: 18,
                      child: CustomPaint(
                        painter: _BandPainter(
                          rank,
                          history!.lower,
                          history.upper,
                          context.qlScheme.outlineVariant,
                          context.qlScheme.outline,
                          context.qlScheme.onSurface,
                        ),
                      ),
                    ),
                  Text(
                    history == null
                        ? (d == null && c.hasFilter
                              ? 'This count is for the combined question. Its clauses have separate thresholds; a combined historical percentile is not recorded.'
                              : 'No state-specific history is connected for this threshold. The count comes from the saved games; band status is unavailable.')
                        : '${!c.hasFilter ? '${marketQuestionLabel(historyDefinition!)}: ' : ''}The threshold ${inBand ? 'sits inside' : 'falls outside'} ${history.bandLabel} of ${grouped(history.sampleCount)} ${history.isMock ? 'sample' : 'saved'} historical outcomes in this state.${inBand ? '' : ' It is outside the calibrated reading range.'}',
                    style: context.qlType.caption,
                  ),
                ],
              ),
            ),
            if (history?.isMock == true)
              Text(
                'Historical reference is illustrative. The ${grouped(c.fullCount)} matching games are counted from the saved population.',
                style: context.qlType.caption,
              ),
            if (actions != null) ...[const Divider(height: 12), actions!],
            for (final clause in thresholds)
              FindingAlternateLines(
                key: ValueKey('finding-alternates:${clause.id}'),
                controller: c,
                clause: clause,
              ),
          ],
        ),
      );
    },
  );
}

String _queryClaim(MarketQuery query) {
  final join = query.join == MarketJoin.without
      ? ' without games where '
      : ' ${query.connector.toLowerCase()} ';
  final claim = query.clauses.isEmpty
      ? 'all games'
      : query.clauses.indexed
            .map((entry) {
              final text = marketQuestionClaim(entry.$2.definition);
              return entry.$1 > 0 && text.startsWith('The ')
                  ? 'the ${text.substring(4)}'
                  : text;
            })
            .join(join);
  return query.population == null
      ? claim
      : 'Among ${query.population!.label}, $claim';
}

/// The selected question is read before the claim. Only this head owns the
/// removable chips; the actions beneath the answer operate on their result.
class _FindingHead extends StatelessWidget {
  const _FindingHead({required this.controller});
  final ExplorerController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final clauses = c.market.hasApplied
        ? c.market.applied!.clauses
        : const <MarketClause>[];
    final questions = <(String, String, VoidCallback)>[
      if (c.hasFilter && clauses.isEmpty)
        ('quick', c.questionLabel, c.clearFilters),
      for (final clause in clauses)
        (
          clause.id,
          clause.definition.period == MarketPeriod.fullGame
              ? marketQuestionLabel(clause.definition)
              : clause.definition.label,
          () => c.market.removeApplied(clause.id),
        ),
    ];
    final kicker = Text('THE FINDING', style: context.qlType.kicker);
    if (questions.isEmpty) return kicker;
    final palette = QuantlayChartTheme.of(context);
    final labelStyle = context.qlType.labelMultiline.copyWith(
      color: palette.onAccent,
    );
    final quietStyle = context.qlType.caption.copyWith(
      color: context.qlScheme.onSurfaceVariant,
      decoration: TextDecoration.underline,
    );
    final clearLabel = questions.length > 1 ? 'Clear all' : 'Clear';
    final connector = c.market.applied?.connector.toLowerCase() ?? 'and';
    final head = LayoutBuilder(
      builder: (context, bounds) {
        double width(String text, TextStyle style) => TextPainter.computeWidth(
          text: TextSpan(text: text, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        );
        final chipsWidth = questions.fold<double>(
          0,
          (sum, q) => sum + width(q.$2, labelStyle) + 46,
        );
        final clearWidth = width(clearLabel, quietStyle) + 16;
        final joinWidth = questions.length < 2
            ? 0
            : (questions.length - 1) *
                  (width(connector, context.qlType.caption) + 16);
        final fits =
            width('THE FINDING', context.qlType.kicker) +
                16 +
                chipsWidth +
                joinWidth +
                clearWidth +
                8 <=
            bounds.maxWidth;
        final selected = <Widget>[
          for (final (i, q) in questions.indexed) ...[
            if (i > 0) Text(connector, style: context.qlType.caption),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: bounds.maxWidth),
              child: InputChip(
                key: ValueKey('finding-question:${q.$1}'),
                label: Text(q.$2, softWrap: true),
                labelStyle: labelStyle,
                selected: true,
                showCheckmark: false,
                selectedColor: palette.accent,
                backgroundColor: palette.accent,
                side: BorderSide.none,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadiusDirectional.only(
                    topStart: Radius.circular(26),
                    bottomStart: Radius.circular(4),
                    topEnd: Radius.circular(6),
                    bottomEnd: Radius.circular(6),
                  ),
                ),
                padding: EdgeInsets.zero,
                labelPadding: const EdgeInsetsDirectional.only(
                  start: 14,
                  end: 4,
                ),
                // 30px visible chip, 44px hit area at the standard text size.
                visualDensity: const VisualDensity(horizontal: 0, vertical: -1),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                deleteIcon: const Icon(Icons.close, size: 16),
                deleteIconColor: palette.onAccent,
                deleteIconBoxConstraints: const BoxConstraints.tightFor(
                  width: 22,
                ),
                deleteButtonTooltipMessage: 'Remove ${q.$2}',
                onDeleted: q.$3,
                elevation: 0,
                pressElevation: 0,
              ),
            ),
          ],
          TextButton(
            key: const ValueKey('finding-clear'),
            onPressed: c.clearFilters,
            style: TextButton.styleFrom(
              foregroundColor: context.qlScheme.onSurfaceVariant,
              textStyle: quietStyle,
              minimumSize: const Size(44, 44),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: Text(clearLabel),
          ),
        ];
        return KeyedSubtree(
          key: const ValueKey('finding-header'),
          child: fits
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    kicker,
                    const Spacer(),
                    for (final child in selected) ...[
                      const SizedBox(width: 8),
                      child,
                    ],
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 4,
                  children: [
                    kicker,
                    Wrap(
                      alignment: WrapAlignment.end,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 0,
                      children: selected,
                    ),
                  ],
                ),
        );
      },
    );
    return head;
  }
}

class _BandPainter extends CustomPainter {
  const _BandPainter(
    this.rank,
    this.low,
    this.high,
    this.track,
    this.band,
    this.ink,
  );
  final double rank, low, high;
  final Color track, band, ink;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..strokeWidth = 3
      ..color = track;
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      paint,
    );
    canvas.drawLine(
      Offset(low * size.width, size.height / 2),
      Offset(high * size.width, size.height / 2),
      paint..color = band,
    );
    canvas.drawLine(
      Offset(rank * size.width, 1),
      Offset(rank * size.width, size.height - 1),
      paint
        ..color = ink
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_BandPainter old) =>
      rank != old.rank ||
      low != old.low ||
      high != old.high ||
      ink != old.ink ||
      band != old.band;
}
