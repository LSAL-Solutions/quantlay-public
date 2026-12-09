import '../walkthrough/reading_guide.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../layout/spacing.dart';
import '../../widgets/quantlay_footer.dart';
import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_controller.dart';
import '../workspace/workspace_panels.dart';
import '../state/market_words.dart';
import 'game_market_rows.dart';
import 'game_market_carousel.dart';
import 'market_question_families.dart';
import 'market_question_label.dart';
import 'market_rows_state.dart';

class GameMarketRail extends StatefulWidget {
  const GameMarketRail({super.key, required this.controller});
  final ExplorerController controller;
  @override
  State<GameMarketRail> createState() => _GameMarketRailState();
}

class _GameMarketRailState extends State<GameMarketRail> {
  String? snapshot;
  Object? population, slate, catalog;
  bool? catalogAvailable, gapsCurrent;
  List<GameMarketRow> rows = const [];
  void refresh() {
    final c = widget.controller;
    if (snapshot != c.cardIdentity?.snapshotKey) {
      snapshot = c.cardIdentity?.snapshotKey;
      population = null;
      catalog = null;
      rows = const [];
    }
    if (population == c.market.population && slate == c.gapSlate &&
        catalog == c.market.catalog && catalogAvailable == c.market.catalogAvailable &&
        gapsCurrent == c.gapSlate?.currentAt(DateTime.now()) && rows.isNotEmpty) { return; }
    population = c.market.population;
    slate = c.gapSlate;
    catalog = c.market.catalog;
    catalogAvailable = c.market.catalogAvailable;
    gapsCurrent = c.gapSlate?.currentAt(DateTime.now());
    rows = gameMarketQuestions(c);
  }

  @override
  Widget build(BuildContext context) => MarketPricesInView(
    market: widget.controller.market,
    child: AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final c = widget.controller, b = c.cardIdentity;
        if (b == null) return const SizedBox.shrink();
        refresh();
        final priced = rows.where((r) => r.priceChance != null).toList();
        final compared = priced.where((r) => r.difference != null).toList()
          ..sort((a,b) => b.difference!.abs().compareTo(a.difference!.abs()));
        final samples = priced.any((r) => r.sample);
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: WorkspacePanel(
              reading: ReadingTopics.market,
              key: const ValueKey('game-market-rail'),
              padding: context.qlSpacing.horizontal(QSpace.base),
              // The questions themselves: Market & model is the card under
              // the hero, and one name never stands for two sections.
              title: Text(MarketWords.title, style: context.qlType.headline),
              titleGap: QSpace.snug,
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final columns = _RailColumns(context, bounds.maxWidth, rows);
                  final gapExtent = compared.fold<double>(
                    1,
                    (max, r) => math.max(max, r.difference!.abs()),
                  );
                  return QColumn(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    gap: QSpace.snug,
                    children: [
                      Text(
                        '${b.awayCode} AT ${b.homeCode}',
                        style: context.qlType.kicker,
                      ),
                      if (compared.isNotEmpty)
                        Container(
                          padding: context.qlSpacing.selectorPadding,
                          decoration: BoxDecoration(
                            color: context.qlScheme.surfaceContainer,
                            borderRadius: BorderRadius.circular(
                              context.qlShapes.sm,
                            ),
                          ),
                          child: QColumn(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            gap: QSpace.hair,
                            children: [
                              Text(
                                'Above the ${samples ? 'sample ' : ''}price on ${compared.where((r) => r.difference! > 0).length} of ${compared.length} priced questions.',
                                style: context.qlType.label,
                              ),
                              Text(
                                'WIDEST GAP · ${compared.first.compactLabel} · ${signed(compared.first.difference!)}',
                                style: context.qlType.kicker,
                              ),
                            ],
                          ),
                        ),
                      Text(
                        'Saved forecast · ${snapshotDate(b.issueAt)} · fixed personnel',
                        style: context.qlType.caption,
                      ),
                      if (samples)
                        Text(
                          'SAMPLE PRICES · REAL RETAINED COUNTS',
                          style: context.qlType.kicker,
                        ),
                      if (rows.isEmpty)
                        MarketRowsState(
                          market: c.market,
                          empty: 'No question comparisons are available.',
                          // The heading and the first six question rows.
                          height: 50 + 6 * 44,
                          style: context.qlType.caption,
                        ),
                      if (rows.isNotEmpty) _heading(context, columns),
                      for (final section in QuestionSection.values)
                        if (rows.any((r) => questionSection(r.definition) == section)) ...[
                          Text(section.label.toUpperCase(), style: context.qlType.kicker),
                          Column(children: [
                            for (final r in rows.where((r) => questionSection(r.definition) == section).take(3))
                              row(context, r, columns, gapExtent),
                          ]),
                        ],
                      if (priced.isNotEmpty)
                        Text(
                          'Book: ${priced.every((r) => r.marginRemoved)
                              ? 'margin removed from paired prices'
                              : priced.any((r) => r.marginRemoved)
                              ? 'margin removed where both sides are quoted; otherwise implied probability'
                              : 'implied probability before margin removal'}. Gap: percentage points for the same exact question.',
                          style: context.qlType.caption,
                        ),
                      QWrap(
                        gap: QSpace.tight,
                        lineGap: QSpace.tight,
                        children: [
                          OutlinedButton(
                            onPressed: () => showGameMarketSheet(context, controller: c),
                            child: Text(MarketWords.allQuestions(rows.length)),
                          ),
                          OutlinedButton(
                            onPressed: () => quantlayInfo(
                              context,
                              'Sources & rules',
                              [
                                Text(
                                  c.bundle == null
                                      ? 'Model intervals retain original-world mass from the sealed saved summary. Player and period reads stay unavailable when no matching forecast is published. Book prices keep their own source and timestamp.'
                                      : 'Counts use all ${grouped(c.bundle!.populationCount)} retained games from run ${b.member.digest.substring(0, 8)}. Each row preserves its measurement, threshold, period and settlement.',
                                ),
                                const Text(
                                  'One row per question family, grouped by what is asked. Parameters open inside that family; their source, period and settlement remain separate. A gap requires both model and book probabilities for the same exact question.',
                                ),
                                if (samples)
                                  const Text(
                                    'Sample prices and state histories are illustrative, not live sportsbook quotes or verified calibration. Archived thresholds and retained counts come from the saved population.',
                                  ),
                                for (final source
                                    in priced
                                        .map(
                                          (r) => (r.quote ?? r.gap!.quote).source,
                                        )
                                        .toSet())
                                  Text(source),
                                const Text(
                                  'Missing or non-binary settlement data is not replaced with a sampled probability. A price can be compared only with its exact question.',
                                ),
                              ],
                            ),
                            child: const Text('Sources & rules'),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    ),
  );
  String signed(double n) =>
      '${n >= 0 ? '+' : '−'}${n.abs().toStringAsFixed(1)}';
  Widget _heading(BuildContext context, _RailColumns columns) => columns.stacked
      ? Text('QUESTION', style: context.qlType.metadata)
      : Padding(
          padding: EdgeInsets.symmetric(
            horizontal: context.qlSpacing.horizontal(QSpace.hair),
          ),
          child: Row(
            children: [
              Expanded(child: Text('QUESTION', style: context.qlType.metadata)),
              const QGap(QSpace.tight, axis: Axis.horizontal),
              for (final (label, width) in [
                ('MODEL', columns.model),
                ('BOOK', columns.book),
                ('GAP', columns.gap),
              ])
                SizedBox(
                  width: width,
                  child: Text(
                    label,
                    textAlign: TextAlign.right,
                    style: context.qlType.metadata,
                  ),
                ),
            ],
          ),
        );
  Widget row(
    BuildContext context,
    GameMarketRow r,
    _RailColumns columns,
    double gapExtent,
  ) {
    final family = r is GameMarketQuestion ? r : null;
    final key = family?.key ?? r.definition.identity;
    final reading = r;
    final active = reading.definition;
    final difference = reading.difference;
    final selected = widget.controller.selectedDefinition?.identity == active.identity;
    final scheme = context.qlScheme;
    // The selected row is filled; the label's weight is only the saved
    // share it holds, beside its MODEL count, selected or not.
    Widget label() => Text(
      reading == r ? r.compactLabel : compactMarketQuestionLabel(active),
      semanticsLabel: marketQuestionLabel(active),
      style: context.qlType
          .populationLabel(reading.chance)
          .copyWith(height: context.qlType.labelMultiline.height),
    );
    Widget model() => Text(
      family?.exactScore == true && reading.total > 0
          ? '${reading.count} / ${reading.total}'
          : reading.modelPercent(digits: 0),
      key: ValueKey('market-model-number:${r.definition.identity}'),
      textAlign: TextAlign.right,
      style: context.qlType.data,
    );
    Widget book() => Text(
      reading.priceChance == null ? '—' : '${(reading.priceChance! * 100).round()}%',
      textAlign: TextAlign.right,
      style: context.qlType.caption,
    );
    Widget gap() => difference == null
        ? Text('—', textAlign: TextAlign.right, style: context.qlType.data)
        : QRow(
      gap: QSpace.tight,
      children: [
        Expanded(
          child: SizedBox(
            height: 14,
            child: CustomPaint(
              key: ValueKey('market-gap-bar:${r.definition.identity}'),
              painter: _GapMark(
                difference,
                gapExtent,
                scheme.outline,
                scheme.outlineVariant,
              ),
            ),
          ),
        ),
        SizedBox(
          width: columns.gapNumber,
          child: Text(
            signed(difference),
            key: ValueKey('market-gap-number:${r.definition.identity}'),
            textAlign: TextAlign.right,
            style: context.qlType.data,
          ),
        ),
      ],
    );
    Widget named(String name, Widget value, double width) => SizedBox(
      width: width,
      child: QColumn(
        gap: QSpace.hair,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: context.qlType.metadata),
          value,
        ],
      ),
    );

    return Column(
      key: ValueKey('market-reveal:$key'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            selected: selected,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                key: ValueKey('market-row:${r.definition.identity}'),
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(selected ? 20 : 8),
                  topRight: const Radius.circular(8),
                  bottomLeft: const Radius.circular(8),
                  bottomRight: const Radius.circular(8),
                ),
                onTap: () => showGameMarketSheet(
                  context, controller: widget.controller, initial: r,
                ),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  decoration: BoxDecoration(
                    color: selected ? scheme.surfaceContainerHighest : null,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(selected ? 20 : 8),
                      topRight: const Radius.circular(8),
                      bottomLeft: const Radius.circular(8),
                      bottomRight: const Radius.circular(8),
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(
                    vertical: 9,
                    horizontal: 5,
                  ),
                  child: columns.stacked
                      ? QColumn(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          gap: QSpace.tight,
                          children: [
                            label(),
                            QWrap(
                              gap: QSpace.base,
                              children: [
                                named('MODEL', model(), columns.model),
                                if (r.priceChance != null) ...[
                                  named('BOOK', book(), columns.book),
                                  named('GAP', gap(), columns.gap),
                                ],
                              ],
                            ),
                          ],
                        )
                      : Row(
                          children: [
                            Expanded(child: label()),
                            const QGap(QSpace.tight, axis: Axis.horizontal),
                            SizedBox(width: columns.model, child: model()),
                            if (r.priceChance != null) ...[
                              SizedBox(width: columns.book, child: book()),
                              SizedBox(
                                width: columns.gap,
                                child: Padding(
                                  padding: EdgeInsetsDirectional.only(
                                    start: context.qlSpacing.horizontal(
                                      QSpace.tight,
                                    ),
                                  ),
                                  child: gap(),
                                ),
                              ),
                            ],
                          ],
                        ),
                ),
              ),
            ),
          ),
        ],
    );
  }
}

/// One column budget for the heading and every row. Values reserve their
/// measured width; labels can wrap without stealing space from the gap.
class _RailColumns {
  _RailColumns(BuildContext context, double width, List<GameMarketRow> rows) {
    double measure(String text, TextStyle style) => TextPainter.computeWidth(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    ).ceilToDouble();
    final heading = context.qlType.metadata;
    model =
        math.max(
          measure('MODEL', heading),
          rows.fold(measure('100%', context.qlType.data),
              (max, r) => math.max(max, measure(r.modelPercent(digits: 0), context.qlType.data))),
        ) +
        8;
    book =
        math.max(
          measure('BOOK', heading),
          measure('100%', context.qlType.caption),
        ) +
        8;
    final widestGap = rows.fold<double>(
      0,
      (max, r) => math.max(
        max,
        measure(
          r.difference == null ? '—' : '${r.difference! >= 0 ? '+' : '−'}${r.difference!.abs().toStringAsFixed(1)}',
          context.qlType.data,
        ),
      ),
    );
    gapNumber = math.max(32, widestGap);
    final bar = width >= 360 ? 52.0 : 36.0;
    gap = context.qlSpacing.horizontal(QSpace.tight) * 2 + bar + gapNumber;
    final labelRoom =
        width -
        model -
        book -
        gap -
        context.qlSpacing.horizontal(QSpace.tight) * 2;
    stacked = labelRoom < measure('A market question', context.qlType.body);
  }
  late final double model, book, gap, gapNumber;
  late final bool stacked;
}

class _GapMark extends CustomPainter {
  const _GapMark(this.gap, this.extent, this.ink, this.rule);
  final double gap, extent;
  final Color ink, rule;
  @override
  void paint(Canvas c, Size s) {
    c.drawLine(
      Offset(s.width / 2, 0),
      Offset(s.width / 2, s.height),
      Paint()..color = rule,
    );
    final amount = (gap / extent).clamp(-1.0, 1.0) * s.width / 2;
    c.drawRect(
      Rect.fromLTRB(
        math.min(s.width / 2, s.width / 2 + amount),
        s.height / 2 - 2,
        math.max(s.width / 2, s.width / 2 + amount),
        s.height / 2 + 2,
      ),
      Paint()..color = ink,
    );
  }

  @override
  bool shouldRepaint(_GapMark old) =>
      old.gap != gap ||
      old.extent != extent ||
      old.ink != ink ||
      old.rule != rule;
}
