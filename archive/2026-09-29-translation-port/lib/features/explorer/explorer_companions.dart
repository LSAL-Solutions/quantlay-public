import '../../widgets/reveal_expansion.dart';
import '../../layout/spacing.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme.dart';
import '../../widgets/editorial_value.dart';
import '../homepage/featured_game_type.dart';
import '../homepage/featured_score_range.dart';
import '../state/state_words.dart';
import 'explorer_bundle.dart';
import 'explorer_controller.dart';
import 'finding_threshold_ladder.dart' show bookPrice;
import 'odds.dart';
import 'explorer_motion.dart';

/// The price a comparison shows: the reader's example first, then the
/// book's price as the threshold curve reads it. Without either the
/// comparison says nothing about a price; the curve's overlay words why.
ExplorerPrice? _shownPrice(ExplorerController c) =>
    c.comparisonPrice ?? bookPrice(c, c.comparisonQuestion);

/// Where the compared outcome's line comes from, beside its scope: the
/// forecast's own saved line, or a book's named with its time.
String? _lineSource(ExplorerController c) {
  final lines = c.bundle?.lines;
  return switch (c.comparisonQuestion) {
    ExplorerQuestion.over => LineWords.source(lines?.total),
    ExplorerQuestion.homeBySeven => LineWords.source(lines?.margin),
    _ => null,
  };
}

/// An outcome in full, at the game's own lines: "Total over 42.5 points",
/// "Kansas City ahead by 3 or more". A question the game has no line for
/// is not offered; its name carries no number.
String outcomeName(GameIdentity b, ExplorerQuestion q) => switch (q) {
  ExplorerQuestion.over => switch (b.lines.total) {
    final t? => 'Total over ${t.number} points',
    null => 'Total points',
  },
  ExplorerQuestion.awayWin => '${b.away} to win',
  ExplorerQuestion.homeWin => '${b.home} to win',
  _ => switch (b.lines.margin) {
    final m? => '${m.home ? b.home : b.away} ahead by ${m.by} or more',
    null => 'The final margin',
  },
};

class ExplorerPriceComparison extends StatelessWidget {
  const ExplorerPriceComparison({
    super.key,
    required this.controller,
    this.onOpen,
    this.returning = false,
    this.distribution,
  });
  final ExplorerController controller;
  final VoidCallback? onOpen;
  final bool returning;
  final Widget? distribution;
  Future<void> edit(BuildContext context) async {
    final input = TextEditingController(
      text: controller.comparisonPrice?.american.toString() ?? '',
    );
    String? error;
    final route = DialogRoute<int>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Hypothetical sportsbook price'),
          content: TextField(
            controller: input,
            autofocus: true,
            maxLength: 7,
            keyboardType: const TextInputType.numberWithOptions(signed: true),
            inputFormatters: [
              TextInputFormatter.withFunction(
                (oldValue, newValue) =>
                    newValue.copyWith(text: newValue.text.replaceAll('−', '-')),
              ),
              FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-]')),
            ],
            decoration: InputDecoration(
              labelText: 'American odds',
              helperText: 'For example: +200 or -150',
              errorText: error,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final odds = int.tryParse(input.text.trim());
                if (odds == null || !validAmericanOdds(odds)) {
                  update(
                    () => error = 'Use +100 or greater, or -100 or lower.',
                  );
                } else {
                  Navigator.pop(context, odds);
                }
              },
              child: const Text('Use example'),
            ),
          ],
        ),
      ),
    );
    final value = await Navigator.of(context).push(route);
    await route.completed;
    input.dispose();
    if (value != null) controller.setExamplePrice(value);
  }

  Widget featuredSummary(BuildContext context) {
    final b = controller.cardIdentity!;
    final range = FeaturedScoreRange.fromController(controller);
    final comparePrice =
        controller.bundle != null &&
        controller.hasFilter &&
        !controller.market.hasApplied;
    final quote = comparePrice ? _shownPrice(controller) : null;
    final chance = controller.comparisonChance;
    final odds = equivalentAmericanOdds(chance);
    return QColumn(
      key: const ValueKey('price-comparison'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.base,
      children: [
        const FeaturedSectionLabel(
          'Quantlay’s view',
          key: ValueKey('featured-view-header'),
        ),
        if (distribution == null)
          FeaturedScoreRangeReadout(range: range, bundle: b)
        else
          distribution!,
        if (distribution == null)
          Text('Full game · including overtime', style: context.qlType.caption),
        QExpansionTile(
          inlineControl: true,
          minTileHeight: 48,
          tilePadding: EdgeInsets.zero,
          childrenPadding: EdgeInsets.zero,
          title: Text(
            comparePrice ? 'Price & source details' : 'Source details',
            style: context.qlType.label,
          ),
          children: [
            Text(
              '${controller.partialSummary == null
                  ? grouped(range.count)
                  : range.filtered
                  ? '—'
                  : grouped(controller.partialSummary!.populationCount)} ${range.filtered ? 'matching' : 'saved'} games · ${controller.questionLabel}',
              style: context.qlType.caption,
            ),
            Text(
              'P10 and P90 mark the 10th and 90th percentiles of these final scores. Score ties can put more than 80% of games inside the range.',
              style: context.qlType.caption,
            ),
            if (range.metric == ExplorerMetric.margin)
              Text(
                'Positive margins favor ${b.home}; negative margins favor ${b.away}.',
                style: context.qlType.caption,
              ),
            if (comparePrice) ...[
              _PriceRow(
                label: quote?.source ?? 'Sportsbook price',
                odds: quote == null ? '—' : americanLabel(quote.american),
                chance: quote?.impliedChance,
                color: context.qlColors.marketQuote,
                qualifier: 'Implied chance',
              ),
              _PriceRow(
                label: 'Quantlay estimate',
                odds: odds == null ? '—' : americanLabel(odds),
                chance: chance,
                color: context.qlColors.simulation,
                qualifier: 'Equivalent odds',
              ),
              Text(
                controller.marketDefinition.scopeLabel,
                style: context.qlType.caption,
              ),
              if (_lineSource(controller) case final source?)
                Text(source, style: context.qlType.caption),
              if (quote != null)
                Text(
                  quote.hypothetical
                      ? 'Hypothetical sportsbook price · before margin adjustment'
                      : '${quote.source} · ${readerStamp(quote.quotedAt!)} · before margin adjustment',
                  style: context.qlType.caption,
                ),
              if (quote == null || quote.hypothetical)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => edit(context),
                    child: Text(
                      quote == null
                          ? 'Add example price'
                          : 'Edit example price',
                    ),
                  ),
                ),
            ],
            Text(
              'Forecast: ${b.dateLabel} · ${b.timeLabel}.',
              style: context.qlType.caption,
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (returning) return featuredSummary(context);
    if (controller.market.hasApplied) {
      return _AppliedMarketSummary(controller: controller);
    }
    final b = controller.bundle!, quote = _shownPrice(controller);
    final show = returning || controller.question != ExplorerQuestion.all;
    final chance = controller.comparisonChance;
    final odds = equivalentAmericanOdds(chance);
    final priceChance = quote?.impliedChance;
    final comparison = !show
        ? 'Choose an outcome to compare its chance with a price.'
        : priceChance == null
        ? 'Quantlay estimates ${(chance * 100).toStringAsFixed(1)}% for this outcome.'
        : 'This price implies ${(priceChance * 100).toStringAsFixed(1)}%; Quantlay estimates ${(chance * 100).toStringAsFixed(1)}% for the same outcome.';
    return Container(
      key: const ValueKey('price-comparison'),
      padding: returning ? EdgeInsets.zero : const EdgeInsets.all(20),
      decoration: returning
          ? null
          : BoxDecoration(
              color: QuantlayColors.paperOf(context.qlScheme),
              borderRadius: BorderRadius.circular(QuantlaySurfaces.cardRadius),
            ),
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: [
          Semantics(
            header: true,
            child: Text(
              returning
                  ? 'How the market sees this game.'
                  : 'What the price means.',
              style: returning
                  ? context.qlText.titleLarge
                  : context.qlText.headlineSmall,
            ),
          ),
          Text(
            '${outcomeName(b, controller.comparisonQuestion)} · full game',
            style: context.qlText.titleSmall,
          ),
          Text(
            controller.marketDefinition.scopeLabel,
            style: context.qlText.labelSmall,
          ),
          if (_lineSource(controller) case final source?)
            Text(source, style: context.qlText.labelSmall),
          _PriceRow(
            label: quote?.source ?? 'Sportsbook price',
            odds: show && quote != null ? americanLabel(quote.american) : '—',
            chance: show ? priceChance : null,
            color: context.qlColors.marketQuote,
            qualifier: 'Implied chance',
          ),
          _PriceRow(
            label: 'Quantlay estimate',
            editorial: true,
            odds: show && odds != null ? americanLabel(odds) : '—',
            chance: show ? chance : null,
            color: context.qlColors.simulation,
            qualifier: 'Equivalent odds',
          ),
          Text('Common scale · 0–100%', style: context.qlText.labelSmall),
          const Divider(height: 1),
          Semantics(
            liveRegion: true,
            child: Text(comparison, style: context.qlText.bodyMedium),
          ),
          if (returning)
            QWrap(
              gap: QSpace.tight,
              lineGap: QSpace.tight,
              children: [
                for (final q in ExplorerQuestion.values.where(
                  (q) =>
                      q != ExplorerQuestion.all &&
                      q != ExplorerQuestion.homeWin &&
                      b.asks(q),
                ))
                  ChoiceChip(
                    label: Text(b.questionLabel(q)),
                    selected: controller.comparisonQuestion == q,
                    onSelected: (_) =>
                        controller.choose(q, userInitiated: true),
                  ),
              ],
            )
          else if (onOpen != null)
            FilledButton(
              onPressed: onOpen,
              child: const Text('Open one of these games'),
            ),
          if (returning)
            QExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: EdgeInsets.zero,
              title: Text('Sources & rules', style: context.qlText.titleSmall),
              children: [
                if (quote != null)
                  Text(
                    quote.hypothetical
                        ? 'Hypothetical sportsbook price · before margin adjustment'
                        : '${quote.source} · ${readerStamp(quote.quotedAt!)} · before margin adjustment',
                    style: context.qlText.labelSmall?.copyWith(
                      color: context.qlScheme.onSurfaceVariant,
                    ),
                  ),
                Text(
                  'Forecast: ${b.dateLabel} · ${b.timeLabel}. Equivalent odds translate the model chance; they are not an offered wager.',
                  style: context.qlText.labelSmall?.copyWith(
                    color: context.qlScheme.onSurfaceVariant,
                  ),
                ),
                if (quote == null || quote.hypothetical)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => edit(context),
                      child: Text(
                        quote == null
                            ? 'Add example price'
                            : 'Edit example price',
                      ),
                    ),
                  ),
              ],
            )
          else ...[
            if (quote != null)
              Text(
                quote.hypothetical
                    ? 'Hypothetical sportsbook price · before margin adjustment'
                    : '${quote.source} · ${readerStamp(quote.quotedAt!)} · before margin adjustment',
                style: context.qlText.labelSmall?.copyWith(
                  color: context.qlScheme.onSurfaceVariant,
                ),
              ),
            Text(
              'Forecast: ${b.dateLabel} · ${b.timeLabel}. Equivalent odds translate the model chance; they are not an offered wager.',
              style: context.qlText.labelSmall?.copyWith(
                color: context.qlScheme.onSurfaceVariant,
              ),
            ),
            if (quote == null || quote.hypothetical)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => edit(context),
                  child: Text(
                    quote == null ? 'Add example price' : 'Edit example price',
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _PriceRow extends StatelessWidget {
  const _PriceRow({
    required this.label,
    required this.odds,
    required this.chance,
    required this.color,
    required this.qualifier,
    this.editorial = false,
  });
  final String label, odds, qualifier;
  final bool editorial;
  final double? chance;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final progress = ExplorerMotion.maybeOf(context)?.progress ?? 1;
    return ClipRect(
      child: Opacity(
        opacity: .45 + .55 * progress,
        child: QColumn(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          gap: QSpace.tight,
          children: [
            Row(
              children: [
                Expanded(child: Text(label, style: context.qlText.titleSmall)),
                Text(
                  odds,
                  style: QuantlayTypography.number(context.qlText.titleLarge!),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: Text(qualifier, style: context.qlText.labelSmall),
                ),
                if (editorial)
                  EditorialValue(
                    value: chance == null
                        ? '—'
                        : '${(chance! * 100).toStringAsFixed(1)}%',
                    style: context.qlText.titleLarge!,
                  )
                else
                  Text(
                    chance == null
                        ? '—'
                        : '${(chance! * 100).toStringAsFixed(1)}%',
                    style: QuantlayTypography.number(
                      context.qlText.labelLarge!,
                    ),
                  ),
              ],
            ),
            SizedBox(
              height: 4,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ColoredBox(
                      color: QuantlayColors.quietOf(context.qlScheme),
                    ),
                  ),
                  FractionallySizedBox(
                    widthFactor: (chance ?? 0) * progress,
                    heightFactor: 1,
                    child: ColoredBox(color: color),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AppliedMarketSummary extends StatelessWidget {
  const _AppliedMarketSummary({required this.controller});
  final ExplorerController controller;
  @override
  Widget build(BuildContext context) {
    final r = controller.market.result!;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: [
          Text(controller.questionLabel, style: context.qlText.titleMedium),
          Text(
            r.chance == null
                ? 'Unavailable'
                : '${(r.chance! * 100).toStringAsFixed(1)}% of eligible simulated games',
            style: context.qlText.headlineSmall,
          ),
          Text(
            '${grouped(r.count)} of ${grouped(r.denominator)} · ${r.basis}',
            style: context.qlText.bodySmall,
          ),
          Text(
            'Open Games to edit these conditions or read their price context.',
            style: context.qlText.bodySmall,
          ),
        ],
      ),
    );
  }
}
