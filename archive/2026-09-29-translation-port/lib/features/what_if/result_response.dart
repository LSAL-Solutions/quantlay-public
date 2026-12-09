import '../../layout/adaptation.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme.dart';
import '../loading/loading_surface.dart';
import '../conversation/response_grid.dart';
import '../conversation/tool_surface.dart';
import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_controls.dart';
import '../explorer/trajectory_view.dart';
import '../explorer/path_detail.dart';
import '../explorer/outcome_distribution.dart';
import '../markets/market_contract.dart';
import '../markets/market_result.dart';
import '../markets/market_readout.dart';
import '../markets/market_chart_spec.dart';
import '../markets/market_chart_surface.dart';
import 'conditioned_view.dart';
import 'what_if_controller.dart';

class ResultResponse extends StatelessWidget {
  const ResultResponse({super.key, required this.owner, required this.result});
  final WhatIfController owner;
  final ViewResultRef result;
  @override
  Widget build(BuildContext context) {
    final c = owner.resultControllers[result.id];
    if (c == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Text(result.name, style: context.qlText.titleLarge),
          if (owner.resultErrors[result.id] case final String error)
            Text(error)
          else
            LoadingSurface(
              label: 'The original saved publication',
              height: 200,
              layout: SkeletonLayout.lines,
              onRetry: () => owner.restoreResult(result.id),
            ),
          if (!owner.pendingResults.contains(result.id))
            TextButton(
              onPressed: () => owner.restoreResult(result.id),
              child: const Text('Retry saved result'),
            ),
        ],
      );
    }
    final compact = QuantlayPresentation.of(context).compact;
    if (compact &&
        result.id != (owner.focusedResultId ?? owner.results.lastOrNull?.id)) {
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        title: Text(result.name),
        subtitle: Text(result.matchup.conditionsLabel(result.team)),
        trailing: const Icon(Icons.open_in_full),
        onTap: () => owner.focusResult(result.id),
      );
    }
    final market = c.market.result!;
    final measure =
        result.matchup.conditions.firstOrNull?.definition(
          result.matchup,
          result.team,
        ) ??
        MarketDefinition(
          gameId: c.bundle!.member.gameId,
          family: MarketFamily.total,
          period: MarketPeriod.fullGame,
          entity: 'G',
          subject: 'Game',
          species: 'TOTAL',
          comparator: MarketComparator.over,
          line: 0,
        );
    final distribution = MarketDistribution.fromResult(market, measure);
    void details() {
      if (c.selectedOrdinal == null) c.nextPath();
      if (c.selectedOrdinal != null) {
        owner.expandedDetails.add(result.id);
        owner.emit();
      }
    }

    return Container(
      key: ValueKey('result-${result.id}'),
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 16 : 28),
      decoration: BoxDecoration(
        color: QuantlayColors.paperOf(context.qlScheme),
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(result.pinned ? 40 : 24),
          topRight: const Radius.circular(8),
          bottomLeft: const Radius.circular(8),
          bottomRight: const Radius.circular(24),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 20,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(result.name, style: context.qlText.headlineSmall),
                    Text(
                      result.matchup.label(result.team),
                      style: context.qlText.labelMedium,
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => owner.pinResult(result.id),
                tooltip: result.pinned ? 'Unpin result' : 'Pin result',
                icon: Icon(
                  result.pinned ? Icons.bookmark : Icons.bookmark_border,
                ),
              ),
              // The result as plain text, and a way to ask about it: the
              // reference goes into the draft, nothing is sent or run.
              IconButton(
                key: ValueKey('copy-result-${result.id}'),
                tooltip: 'Copy result summary',
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(
                      text:
                          '${result.name} · ${result.matchup.label(result.team)} · '
                          '${result.matchup.conditionsLabel(result.team)} · '
                          '${market.count} of ${market.denominator} retained paths '
                          '(${market.denominator == 0 ? '—' : (100 * market.count / market.denominator).toStringAsFixed(1)}%) · '
                          'Published ${snapshotDate(result.matchup.snapshot!.issuedAt)} · exact retained frequency, fixed personnel',
                    ),
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                      const SnackBar(content: Text('Result summary copied')),
                    );
                  }
                },
                icon: const Icon(Icons.copy_outlined),
              ),
              IconButton(
                key: ValueKey('ask-result-${result.id}'),
                tooltip: 'Ask about this result',
                onPressed: () => owner.askAboutResult(result.id),
                icon: const Icon(Icons.chat_bubble_outline),
              ),
            ],
          ),
          // The conditions weigh the share of the saved games they keep,
          // counted just beneath.
          Text(
            result.matchup.conditionsLabel(result.team),
            style: context.qlType.populationLabel(
              QuantlayPopulationType.share(market.count, market.denominator),
              role: QPopulationRole.statement,
            ),
          ),
          ExplorerCounts(controller: c),
          if (!compact || result.chart == ViewChart.none) ...[
            TrajectoryView(
              controller: c,
              onOpenPath: details,
              compact: compact,
            ),
            PathControls(controller: c, onOpen: details),
          ],
          if (!compact) OutcomeDistribution(controller: c),
          if (owner.expandedDetails.contains(result.id) &&
              c.selectedOrdinal != null) ...[
            const Divider(),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () {
                  owner.expandedDetails.remove(result.id);
                  owner.emit();
                },
                child: const Text('Close path details'),
              ),
            ),
            PathDetail(
              bundle: c.bundle!,
              ordinal: c.selectedOrdinal!,
              path: c.selected,
              embedded: true,
            ),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final chart in ViewChart.values)
                ChoiceChip(
                  label: Text(switch (chart) {
                    ViewChart.none => 'Paths',
                    ViewChart.histogram => 'Distribution',
                    ViewChart.profile => 'Profiles',
                    ViewChart.table => 'Table',
                  }),
                  selected: result.chart == chart,
                  onSelected: (_) => owner.present(result.id, chart),
                ),
            ],
          ),
          if (result.chart == ViewChart.histogram ||
              result.chart == ViewChart.profile)
            MarketDistributionChart(
              data: distribution,
              normalized: result.chart == ViewChart.profile,
            ),
          if (result.chart == ViewChart.table)
            ToolSurface(
              kind: 'table',
              payload: {
                'id': 'result-table-${result.id}',
                'columns': const [
                  {'key': 'range', 'label': 'Outcome', 'priority': 'primary'},
                  {
                    'key': 'all',
                    'label': 'All eligible',
                    'format': {'kind': 'number'},
                    'priority': 'primary',
                  },
                  {
                    'key': 'matching',
                    'label': 'Matching',
                    'format': {'kind': 'number'},
                    'priority': 'primary',
                  },
                ],
                'data': [
                  for (final b in distribution.bins)
                    {
                      'range': distribution.width == 1
                          ? '${b.lower}'
                          : '${b.lower}–${b.upper - 1}',
                      'all': b.all,
                      'matching': b.matching,
                    },
                ],
              },
            ),
          Text(
            'Published ${snapshotDate(result.matchup.snapshot!.issuedAt)} · ${c.bundle!.populationCount} retained games · ${c.bundle!.paths.length} paths in the stable display sample. Exact retained frequency, with fixed personnel.',
            style: context.qlText.labelSmall,
          ),
          if (owner.results.length > 1)
            Align(
              alignment: Alignment.centerLeft,
              child: PopupMenuButton<String>(
                tooltip: 'Compare with another result',
                onSelected: (id) => owner.compare(id, result.id),
                itemBuilder: (_) => [
                  for (final r in owner.results.where((r) => r.id != result.id))
                    PopupMenuItem(value: r.id, child: Text(r.name)),
                ],
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('Compare with another view →'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Comparisons use one bin domain and a shared 0–100% axis, with separate
/// denominators. No new forecast or pooled probability is constructed.
class ViewComparison extends StatelessWidget {
  const ViewComparison({super.key, required this.owner, required this.ids});
  final WhatIfController owner;
  final List<String> ids;
  @override
  Widget build(BuildContext context) {
    final refs = [
      for (final id in ids) owner.results.firstWhere((r) => r.id == id),
    ];
    final controllers = [for (final id in ids) owner.resultControllers[id]];
    if (controllers.any((c) => c == null)) {
      return const Text(
        'Reopen both identified results to compare their distributions.',
      );
    }
    final populations = [for (final c in controllers) c!.market.result!];
    final values = populations
        .expand((p) => p.population.paths.map((p) => p.total.last))
        .toList();
    final low = (values.reduce(math.min) / 5).floor() * 5,
        high = (values.reduce(math.max) / 5).floor() * 5 + 5;
    final x = [for (var n = low; n < high; n += 5) n.toDouble()];
    final data = <List<double>>[];
    for (final population in populations) {
      final bins = List.filled(x.length, 0.0);
      for (final index in population.matching) {
        bins[(population.population.paths[index].total.last - low) ~/ 5]++;
      }
      data.add([
        for (final count in bins)
          population.count == 0 ? 0 : count / population.count,
      ]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Text(
          'Same outcome. Separate worlds.',
          style: context.qlText.headlineSmall,
        ),
        ResponseGrid(
          children: [
            for (var i = 0; i < refs.length; i++)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  Text(refs[i].name, style: context.qlText.titleLarge),
                  Text(refs[i].matchup.label(refs[i].team)),
                  Text(refs[i].matchup.conditionsLabel(refs[i].team)),
                  Text(
                    '${grouped(populations[i].count)} matching / ${grouped(populations[i].denominator)} eligible',
                    style: context.qlText.labelMedium,
                  ),
                  Text(
                    populations[i].count == 0
                        ? 'No matching population'
                        : 'Within this matching population · 0–100%',
                    style: context.qlText.labelSmall,
                  ),
                  SizedBox(
                    height: 180,
                    child: MarketChartSurface(
                      spec: MarketChartSpec(
                        kind: 'density',
                        x: x,
                        all: data[i],
                        matching: data[i],
                        step: 5,
                        palette: QuantlayRenderPalette.of(context),
                      ),
                    ),
                  ),
                  Text(
                    '$low–$high combined final points · 5-point bins',
                    style: context.qlText.labelSmall,
                  ),
                ],
              ),
          ],
        ),
        ExpansionTile(
          title: const Text('Comparison values'),
          children: [
            ToolSurface(
              kind: 'table',
              payload: {
                'id': 'comparison-${ids.join('-')}',
                'columns': [
                  {'key': 'bin', 'label': 'Points', 'priority': 'primary'},
                  for (var i = 0; i < refs.length; i++)
                    {
                      'key': 'view$i',
                      'label': refs[i].name,
                      'format': {'kind': 'percent'},
                      'priority': 'primary',
                    },
                ],
                'data': [
                  for (var j = 0; j < x.length; j++)
                    {
                      'bin': '${x[j].toInt()}–${x[j].toInt() + 4}',
                      for (var i = 0; i < refs.length; i++)
                        'view$i': populations[i].count == 0 ? null : data[i][j],
                    },
                ],
              },
            ),
          ],
        ),
      ],
    );
  }
}
