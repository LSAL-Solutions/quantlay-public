import '../../widgets/reveal_expansion.dart';
import '../loading/loading_surface.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/lateral_view.dart';
import '../../widgets/section_tabs.dart';
import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_controller.dart';
import '../explorer/odds.dart';
import '../workspace/game_brief.dart';
import 'market_chart_spec.dart';
import 'market_chart_surface.dart';
import 'market_contract.dart';
import 'market_result.dart';

class MarketReadout extends StatefulWidget {
  const MarketReadout({
    super.key,
    required this.explorer,
    required this.brief,
    required this.onEdit,
    required this.onPath,
    this.onPlayer,
    this.onBuild,
  });
  final ExplorerController explorer;
  final GameBriefController brief;
  final VoidCallback onEdit;
  final VoidCallback? onBuild;
  final ValueChanged<int> onPath;
  final ValueChanged<MarketClause>? onPlayer;
  @override
  State<MarketReadout> createState() => _MarketReadoutState();
}

class _MarketReadoutState extends State<MarketReadout> {
  final scroll = ScrollController();
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.explorer.market, b = widget.explorer.bundle!;
    // Quick chips can change while this nonmodal sheet is open. Read the same
    // question immediately; never relabel the previous query's aggregates.
    final quick = m.hasApplied
        ? null
        : MarketDefinition.forQuestion(b, widget.explorer.question);
    final r = quick != null && m.population != null
        ? MarketResult.evaluate(
            m.population!,
            MarketQuery(
              snapshotKey: b.snapshotKey,
              revision: 0,
              clauses: [MarketClause(id: 'quick-question', definition: quick)],
            ),
          )
        : m.result;
    if (m.loading) {
      return LoadingSurface(
        label: 'Matching saved games',
        height: 360,
        layout: SkeletonLayout.chart,
        onRetry: m.load,
      );
    }
    if (r == null) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Text(m.error ?? 'Choose a question to read its matching games.'),
            TextButton(
              onPressed: m.load,
              child: const Text('Load retained games'),
            ),
          ],
        ),
      );
    }
    // With no question the chart bins the total, at the game's own total
    // line when it has one and at none otherwise.
    final target =
        r.query.clauses.lastOrNull?.definition ??
        MarketDefinition.forQuestion(b, ExplorerQuestion.over) ??
        MarketDefinition.totalMeasure(b);
    final histogram = MarketDistribution.fromResult(r, target);
    final currentTab = widget.brief.marketTab;
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: context.qlSpacing.horizontal(QSpace.roomy),
          ),
          child: SectionTabs(
            labels: const ['Readout', 'Charts', 'Paths'],
            index: currentTab,
            onChanged: widget.brief.tab,
            caption: switch (currentTab) {
              1 => 'The same saved games, counted by their final result.',
              2 => 'Each path is one matching saved game, from start to final.',
              _ =>
                'Full game, overtime included · ${grouped(r.denominator)} eligible saved games.',
            },
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
              key: const ValueKey('market-readout-scroll'),
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
              child: QuantlayLateralView(
                index: currentTab,
                children: [
                  for (var tab = 0; tab < 3; tab++)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 16,
                      children: [
                        if (widget.onPlayer != null)
                          for (final clause in r.query.clauses.where(
                            (v) =>
                                v.definition.family == MarketFamily.player ||
                                v.definition.family == MarketFamily.touchdown,
                          ))
                            TextButton(
                              onPressed: () => widget.onPlayer!(clause),
                              child: Text(
                                'Analyze ${clause.definition.subject}',
                              ),
                            ),
                        if (tab == 0) ...[
                          Text(
                            'How often do all these conditions occur?',
                            style: context.qlText.bodyMedium,
                          ),
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              r.chance == null
                                  ? 'Unavailable'
                                  : '${(r.chance! * 100).toStringAsFixed(1)}%',
                              style: QuantlayTypography.editorial(
                                context.qlText.displaySmall!,
                              ).copyWith(color: context.qlColors.simulation),
                            ),
                          ),
                          Text(
                            '${grouped(r.count)} of ${grouped(r.denominator)} eligible simulated games match.',
                            style: context.qlText.bodyLarge,
                          ),
                          Text(r.basis, style: context.qlText.labelSmall),
                          if (r.limitation != null)
                            Text(
                              r.limitation!,
                              style: context.qlText.bodySmall,
                            ),
                          Text(
                            'Selecting these outcomes highlights games already in this forecast. It does not run a new forecast.',
                            style: context.qlText.bodySmall,
                          ),
                          MarketDistributionChart(data: histogram),
                          OutlinedButton(
                            onPressed: r.matching.isEmpty
                                ? null
                                : () => widget.onPath(r.matching.first),
                            child: const Text('Inspect a matching game'),
                          ),
                          if (widget.onBuild != null)
                            OutlinedButton.icon(
                              onPressed: widget.onBuild,
                              icon: const Icon(Icons.playlist_add),
                              label: const Text('Add to build'),
                            ),
                          ...prices(context, r),
                        ],
                        if (tab == 1) ...[
                          MarketDistributionChart(data: histogram),
                          MarketDistributionChart(
                            data: histogram,
                            normalized: true,
                          ),
                          ...alternatives(context, r),
                          ...prices(context, r),
                        ],
                        if (tab == 2) ...[
                          Text(
                            'One matching simulated game',
                            style: context.qlText.titleMedium,
                          ),
                          Text(
                            'Examples are the first 12 matching global row IDs, in stored order. They do not represent the full distribution.',
                            style: context.qlText.bodySmall,
                          ),
                          if (r.matching.isEmpty)
                            Text(r.limitation ?? 'No matching games.'),
                          for (final i in r.matching.take(12))
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              selected: widget.explorer.selectedOrdinal == i,
                              title: Text(
                                'Path ${i.toString().padLeft(4, '0')} · ${b.awayCode} ${r.population.paths[i].awayAt(4)}–${r.population.paths[i].homeAt(4)} ${b.homeCode}',
                              ),
                              subtitle: Text(
                                '${measureLabel(target.species)}: ${r.population.value(target, i) ?? 'unknown'}${i >= b.paths.length ? ' · outside the original display sample' : ''}',
                              ),
                              trailing: const Icon(
                                Icons.arrow_outward,
                                size: 18,
                              ),
                              onTap: () => widget.onPath(i),
                            ),
                        ],
                        const Divider(),
                        Text(
                          'Forecast ${b.dateLabel} · ${b.timeLabel}\n${grouped(b.populationCount)} retained games · ${b.paths.length} in the stable display sample',
                          style: context.qlText.labelSmall,
                        ),
                        QExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          title: const Text('Counts and sources'),
                          children: [
                            for (final entry in r.settlements.entries)
                              ListTile(
                                dense: true,
                                title: Text(
                                  entry.key == MarketOutcome.voided
                                      ? 'Void / ineligible'
                                      : entry.key.name,
                                ),
                                trailing: Text(grouped(entry.value)),
                              ),
                            SelectableText(
                              'Probability basis: ${r.basis}. No calibrated product probability is supplied.\nForecast: ${b.member.worldRef}\nPopulation: ${b.member.populationRef}\nSource SHA-256: ${r.population.sourceSha256}',
                              style: context.qlText.bodySmall,
                            ),
                          ],
                        ),
                      ],
                    ),
                ],
              ),
            ),
        ),
      ],
    );
  }

  List<Widget> prices(BuildContext context, MarketResult r) {
    final m = widget.explorer.market;
    return [
      Text('Price context', style: context.qlText.titleMedium),
      if (r.query.clauses.length > 1)
        Text(
          'This is a combined exploratory question. No sportsbook price for this exact combination is connected.',
          style: context.qlText.bodySmall,
        ),
      for (final c in r.query.clauses) ...[
        Text(c.definition.label, style: context.qlText.labelLarge),
        Text(m.quoteStatus(c, DateTime.now()), style: context.qlText.bodySmall),
        if (m.currentQuote(c) case final MarketQuote q
            when q.status == MarketQuoteStatus.active)
          Text(
            '${q.source} · ${americanLabel(q.american)} · ${(q.impliedChance * 100).toStringAsFixed(1)}% implied before margin adjustment',
            style: context.qlText.bodyMedium,
          ),
      ],
      if (r.pushes > 0 || r.voided > 0 || r.unknown > 0)
        Text(
          'Win frequency is unconditional within the eligible population. Push, void and unknown results stay separate; no price equivalence is calculated here.',
          style: context.qlText.bodySmall,
        ),
    ];
  }

  List<Widget> alternatives(BuildContext context, MarketResult r) {
    final m = widget.explorer.market;
    if (r.query.clauses.isEmpty) return const [];
    final clause = r.query.clauses.last, d = clause.definition;
    if (d.comparator == MarketComparator.wins || d.line == null) {
      return const [];
    }
    final offers =
        m.catalog?.offers
            .where((o) => o.definition.ladderIdentity == d.ladderIdentity)
            .toList() ??
        [];
    return [
      if (d.species != 'ANYTIME_TD' && d.comparator != MarketComparator.equals)
        MarketChanceCurve(result: r, clause: clause, offers: offers),
      if (offers.isEmpty)
        Text(
          'No verified alternate-line offers are connected. These retained outcomes are not sportsbook quotes.',
          style: context.qlText.bodySmall,
        ),
      if (offers.isNotEmpty)
        Text(
          'Offered alternatives · changes the draft',
          style: context.qlText.labelMedium,
        ),
      for (final offer in offers)
        Builder(
          builder: (context) {
            final quotes =
                m.catalog!.quotes.where((q) => q.offerId == offer.id).toList()
                  ..sort((a, b) => b.quotedAt.compareTo(a.quotedAt));
            final q = quotes.firstOrNull;
            return OutlinedButton(
              onPressed:
                  q == null ||
                      q.status != MarketQuoteStatus.active ||
                      r.population.unavailable(offer.definition) != null
                  ? null
                  : () {
                      m.openDraft();
                      m.putDraft(
                        MarketClause(
                          id: clause.id,
                          definition: offer.definition,
                          offer: offer,
                          quote: q,
                        ),
                      );
                      widget.onEdit();
                    },
              child: Text(
                '${offer.definition.label} · ${offer.source}'
                '${q == null ? ' · price unavailable' : ' · ${americanLabel(q.american)} · ${q.status.name}'}'
                '${offer.mainLine ? ' · main' : ''}',
              ),
            );
          },
        ),
    ];
  }
}

class MarketDistributionChart extends StatelessWidget {
  const MarketDistributionChart({
    super.key,
    required this.data,
    this.normalized = false,
  });
  final MarketDistribution data;
  final bool normalized;
  @override
  Widget build(BuildContext context) {
    if (data.bins.isEmpty) return const Text('Distribution unavailable.');
    final all = data.bins
        .map(
          (b) => normalized
              ? b.all / math.max(1, data.allCount)
              : b.all.toDouble(),
        )
        .toList();
    final match = data.bins
        .map(
          (b) => normalized
              ? b.matching / math.max(1, data.matchingCount)
              : b.matching.toDouble(),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(
          normalized ? 'Within each population' : 'Where these games finish',
          style: context.qlText.titleMedium,
        ),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          children: [
            _Legend(
              'All ${grouped(data.allCount)}',
              context.qlColors.neutralGeometry,
            ),
            _Legend(
              'Matching ${grouped(data.matchingCount)}',
              context.qlColors.simulation,
            ),
          ],
        ),
        _Plot(
          kind: normalized
              ? ({'ANYTIME_TD', 'RECEPTIONS'}.contains(data.definition.species)
                    ? 'mass'
                    : 'density')
              : 'histogram',
          x: data.bins.map((b) => b.lower.toDouble()).toList(),
          all: all,
          matching: match,
          step: data.width.toDouble(),
          threshold: data.definition.line,
          caption:
              '${measureLabel(data.definition.species)} · ${periodLabel(data.definition.period)}',
          semantics:
              '${normalized ? 'Each profile is normalized to its own population' : 'One count scale and identical bins for both populations'}. All ${data.allCount}; matching ${data.matchingCount}.',
        ),
        if (normalized)
          Text(
            data.matchingCount == 0
                ? 'No matching population to normalize. The baseline shows all eligible games.'
                : 'Each profile sums to 100% of its named population. The matching profile is conditional on the applied question.',
            style: context.qlText.bodySmall,
          ),
        QExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Chart values'),
          children: [
            for (final b in data.bins)
              ListTile(
                dense: true,
                title: Text(
                  data.width == 1 ? '${b.lower}' : '${b.lower}–${b.upper - 1}',
                ),
                trailing: Text('All ${b.all} · matching ${b.matching}'),
              ),
          ],
        ),
      ],
    );
  }
}

class MarketChanceCurve extends StatelessWidget {
  const MarketChanceCurve({
    super.key,
    required this.result,
    required this.clause,
    this.offers = const [],
  });
  final MarketResult result;
  final MarketClause clause;
  final List<MarketOffer> offers;
  @override
  Widget build(BuildContext context) {
    final d = clause.definition;
    final series = MarketThresholdSeries(result, clause);
    final x = series.thresholds;
    if (x.isEmpty || result.denominator == 0) {
      return const Text('Threshold chances unavailable.');
    }
    final probabilities = [for (final v in x) series.chanceAt(v)!];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text('Across thresholds', style: context.qlText.titleMedium),
        _Plot(
          kind: 'chance',
          x: x,
          all: List.filled(x.length, 0),
          matching: probabilities,
          stepBefore: series.stepBefore,
          markers: [
            for (final o in offers)
              if (o.definition.line != null)
                (o.definition.line!, series.chanceAt(o.definition.line!)!),
          ],
          threshold: d.line,
          caption:
              '${comparatorLabel(d.comparator)} · ${measureLabel(d.species)}',
          semantics:
              'Probability of this sentence with the alternative, out of ${result.denominator} eligible games.',
        ),
        if (offers.isNotEmpty)
          Text(
            'Clay dots mark offered thresholds; the dashed line marks this selection.',
            style: context.qlText.labelSmall,
          ),
        QExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Threshold values'),
          children: [
            for (final v in x)
              ListTile(
                dense: true,
                title: Text(
                  '${comparatorLabel(d.comparator)} ${marketNumber(v)}',
                ),
                trailing: Text(
                  '${(series.chanceAt(v)! * 100).toStringAsFixed(1)}%',
                ),
              ),
          ],
        ),
        Text(
          '${comparatorLabel(d.comparator)} uses its exact boundary. Other conditions stay fixed. The vertical scale is the chance of the selected sentence, out of ${grouped(result.denominator)} eligible games.',
          style: context.qlText.bodySmall,
        ),
      ],
    );
  }
}

class _SeriesTween extends Tween<List<double>> {
  _SeriesTween({required super.end});
  @override
  List<double> lerp(double t) => [
    for (var i = 0; i < end!.length; i++)
      (begin != null && begin!.length == end!.length ? begin![i] : 0) *
              (1 - t) +
          end![i] * t,
  ];
}

class _Plot extends StatelessWidget {
  const _Plot({
    required this.kind,
    required this.x,
    required this.all,
    required this.matching,
    required this.caption,
    required this.semantics,
    this.threshold,
    this.step = 1,
    this.stepBefore = false,
    this.markers = const [],
  });
  final String kind, caption, semantics;
  final List<double> x, all, matching;
  final double? threshold;
  final double step;
  final bool stepBefore;
  final List<(double, double)> markers;
  @override
  Widget build(BuildContext context) {
    final peak = kind == 'histogram' ? all.fold<double>(1, math.max) : 1.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Text(
          kind == 'histogram' ? 'Games · 0–${peak.round()}' : 'Share · 0–100%',
          style: context.qlText.labelSmall,
        ),
        Semantics(
          image: true,
          label: semantics,
          child: SizedBox(
            height: 172,
            child: TweenAnimationBuilder<List<double>>(
              tween: _SeriesTween(end: matching),
              duration: QuantlayMotion.durationOf(context),
              builder: (context, animated, _) => MarketChartSurface(
                spec: MarketChartSpec(
                  kind: kind,
                  x: x,
                  all: all,
                  matching: animated,
                  palette: QuantlayRenderPalette.of(context),
                  threshold: threshold,
                  step: step,
                  stepBefore: stepBefore,
                  markers: markers,
                ),
              ),
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(marketNumber(x.first), style: context.qlText.labelSmall),
            Text(
              marketNumber((x.first + x.last) / 2),
              style: context.qlText.labelSmall,
            ),
            Text(
              marketNumber(x.last + (kind == 'chance' ? 0 : step - 1)),
              style: context.qlText.labelSmall,
            ),
          ],
        ),
        Text(caption, style: context.qlText.labelSmall),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.label, this.color);
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 6,
    children: [
      SizedBox(width: 10, height: 10, child: ColoredBox(color: color)),
      Text(label, style: context.qlText.labelSmall),
    ],
  );
}
