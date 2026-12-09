import 'package:flutter/material.dart';

import '../../theme.dart';
import '../explorer/explorer_bundle.dart';
import '../explorer/path_detail.dart';
import '../markets/market_contract.dart';
import '../markets/market_readout.dart';
import '../markets/market_result.dart';
import 'build_controller.dart';
import 'build_evaluation.dart';
import 'research_build.dart';

class BuildProgressionChart extends StatelessWidget {
  const BuildProgressionChart({super.key, required this.evaluation});
  final BuildEvaluation evaluation;
  @override
  Widget build(BuildContext context) {
    final steps = evaluation.steps;
    if (steps.isEmpty) return const SizedBox.shrink();
    final n = steps.first.count;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Text('Matching worlds', style: context.qlText.titleMedium),
        for (final (i, step) in steps.indexed)
          Semantics(
            label: '${step.label}: ${step.count} of $n',
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          step.label,
                          style: context.qlText.bodySmall,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        grouped(step.count),
                        style: context.qlText.labelLarge,
                      ),
                    ],
                  ),
                  LinearProgressIndicator(
                    value: n == 0 ? 0 : step.count / n,
                    minHeight: 12,
                    color: i == 0
                        ? context.qlScheme.outline
                        : context.qlColors.simulation,
                    backgroundColor: context.qlScheme.surfaceContainerHighest,
                    stopIndicatorRadius: 0,
                    borderRadius: BorderRadius.zero,
                  ),
                ],
              ),
            ),
          ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('0', style: context.qlText.labelSmall),
            Flexible(
              child: Text('Same denominator', style: context.qlText.labelSmall),
            ),
            Text(grouped(n), style: context.qlText.labelSmall),
          ],
        ),
        Text(
          'Each step includes every outcome above it. Order does not imply cause.',
          style: context.qlText.bodySmall,
        ),
      ],
    );
  }
}

class BuildReadoutPage extends StatefulWidget {
  const BuildReadoutPage({
    super.key,
    required this.controller,
    required this.buildId,
    this.compareId,
  });
  final ResearchBuildController controller;
  final String buildId;
  final String? compareId;
  @override
  State<BuildReadoutPage> createState() => _BuildReadoutPageState();
}

class _BuildReadoutPageState extends State<BuildReadoutPage> {
  int tab = 0;
  int? path;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final c = widget.controller,
          b = c.find(widget.buildId),
          e = c.results[widget.buildId];
      final other = c.find(widget.compareId ?? ''),
          otherResult = c.results[widget.compareId];
      return Scaffold(
        appBar: AppBar(
          title: Text(other == null ? 'Build readout' : 'Compare builds'),
        ),
        body: SafeArea(
          top: false,
          child: b == null
              ? const Center(
                  child: Text('This build is not in the current workspace.'),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1120),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 24,
                        children: [
                          Text(b.name, style: context.qlText.headlineLarge),
                          Text(
                            'Revision ${b.revision} · On this device',
                            style: context.qlText.labelMedium,
                          ),
                          if (e == null)
                            const Text(
                              'Evaluate this build to open its results.',
                            )
                          else if (other != null && otherResult != null) ...[
                            Text(
                              'Compared with ${other.name}',
                              style: context.qlText.titleLarge,
                            ),
                            if (c.compare(b.id, other.id)
                                case final BuildComparison comparison
                                when comparison.compatible)
                              Text(
                                '${(comparison.delta! * 100).toStringAsFixed(1)} percentage points · ${grouped(comparison.overlap!)} worlds match both.',
                                style: context.qlText.bodyLarge,
                              )
                            else
                              const Text(
                                'Different or changed bases. Results are shown separately; no combined chance or difference is calculated.',
                              ),
                            LayoutBuilder(
                              builder: (context, bounds) {
                                final cards = [
                                  readout(context, e.definition, e),
                                  readout(
                                    context,
                                    otherResult.definition,
                                    otherResult,
                                  ),
                                ];
                                return bounds.maxWidth >= 800
                                    ? Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(child: cards[0]),
                                          const SizedBox(width: 40),
                                          Expanded(child: cards[1]),
                                        ],
                                      )
                                    : Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        spacing: 32,
                                        children: cards,
                                      );
                              },
                            ),
                            const Divider(),
                            Text(
                              'What changed',
                              style: context.qlText.titleLarge,
                            ),
                            for (final row in b.clauses.where(
                              (x) => !other.clauses.any(
                                (y) =>
                                    y.identity == x.identity &&
                                    y.role == x.role,
                              ),
                            ))
                              Text(
                                '${b.name} only · ${row.role.name}: ${row.definition.label}',
                              ),
                            for (final row in other.clauses.where(
                              (x) => !b.clauses.any(
                                (y) =>
                                    y.identity == x.identity &&
                                    y.role == x.role,
                              ),
                            ))
                              Text(
                                '${other.name} only · ${row.role.name}: ${row.definition.label}',
                              ),
                          ] else ...[
                            if (e.revision != b.revision)
                              const Text(
                                'Changed since evaluation. These are the previous revision’s results.',
                              ),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final (i, name) in [
                                  'Readout',
                                  'Charts',
                                  'Paths',
                                ].indexed)
                                  ChoiceChip(
                                    label: Text(name),
                                    selected: tab == i,
                                    onSelected: (_) => setState(() {
                                      tab = i;
                                      path = null;
                                    }),
                                  ),
                              ],
                            ),
                            if (tab == 0) readout(context, e.definition, e),
                            if (tab == 1 && e.result != null) ...[
                              BuildProgressionChart(evaluation: e),
                              MarketDistributionChart(
                                data: distribution(e.result!),
                              ),
                              MarketDistributionChart(
                                data: distribution(e.result!),
                                normalized: true,
                              ),
                            ],
                            if (tab == 2 && e.result != null) ...[
                              const Text(
                                'First matching paths in saved order. These examples are not the full distribution.',
                              ),
                              if (e.result!.matching.isEmpty)
                                const Text(
                                  'No matching paths in this evaluation.',
                                ),
                              for (final i in e.result!.matching.take(12))
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  selected: path == i,
                                  title: Text(
                                    'Path ${i.toString().padLeft(4, '0')} · ${e.result!.population.paths[i].awayAt(4)}–${e.result!.population.paths[i].homeAt(4)}',
                                  ),
                                  trailing: const Icon(Icons.arrow_forward),
                                  onTap: () => setState(() => path = i),
                                ),
                              if (path != null)
                                PathDetail(
                                  bundle: e.result!.population.bundle,
                                  ordinal: path!,
                                  path: e.result!.population.paths[path!],
                                  embedded: true,
                                  onClose: () => setState(() => path = null),
                                ),
                            ],
                            if (tab != 0 && e.result == null)
                              Text(e.reason ?? 'Results unavailable.'),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      );
    },
  );
  MarketDistribution distribution(MarketResult r) =>
      MarketDistribution.fromResult(
        r,
        r.query.clauses.lastOrNull?.definition ??
            MarketDefinition.forQuestion(
              r.population.bundle,
              ExplorerQuestion.over,
            ) ??
            MarketDefinition.totalMeasure(r.population.bundle),
      );
  Widget readout(
    BuildContext context,
    ResearchBuild b,
    BuildEvaluation e,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 18,
    children: [
      Text(b.name, style: context.qlText.titleLarge),
      Text(
        e.result?.chance == null
            ? e.reason ?? 'Conditional chance unavailable'
            : '${(e.result!.chance! * 100).toStringAsFixed(1)}%',
        style: context.qlText.headlineLarge?.copyWith(
          color: context.qlColors.simulation,
        ),
      ),
      if (e.result != null) ...[
        Text(
          '${grouped(e.result!.count)} of ${grouped(e.result!.denominator)} eligible worlds match.',
        ),
        Text(
          e.result!.population.bundle.title,
          style: context.qlText.titleMedium,
        ),
        if (b.given.isNotEmpty)
          Text(
            'Given: ${b.given.map((c) => c.definition.label).join(' AND ')}',
          ),
        Text(e.result!.basis, style: context.qlText.labelSmall),
        BuildProgressionChart(evaluation: e),
      ],
      for (final note in e.notes) Text(note, style: context.qlText.bodySmall),
      for (final game in e.perGame.values) ...[
        const Divider(),
        Text(
          game.result?.population.bundle.title ?? 'Saved forecast',
          style: context.qlText.titleMedium,
        ),
        Text(
          game.reason ??
              '${game.result?.count ?? 0} of ${game.result?.denominator ?? 0} eligible worlds match',
        ),
        BuildProgressionChart(evaluation: game),
      ],
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('Counts, sources & rules'),
        children: [
          for (final row in b.clauses)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${row.role.name}: ${row.definition.label}'),
              subtitle: Text(
                '${periodLabel(row.definition.period)} · ${row.definition.settlement.name}\nForecast saved ${snapshotDate(row.snapshot.savedAt)}\n'
                '${row.sources.isEmpty ? 'Custom question · no sportsbook price' : row.sources.map((s) => '${s['source']} · saved quote ${s['quotedAt'] ?? 'unavailable'} · current availability unverified').join('\n')}',
              ),
            ),
          if (e.result != null) ...[
            for (final value in e.result!.settlements.entries)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(value.key.name),
                trailing: Text(grouped(value.value)),
              ),
            SelectableText(
              'Evaluation revision ${e.revision} · ${e.evaluatedAt.toUtc()}\nPopulation ${e.result!.population.bundle.member.populationRef}\nSource ${e.result!.population.sourceSha256}\nNo calibrated product probability or price for this combination is supplied.',
              style: context.qlText.bodySmall,
            ),
          ],
        ],
      ),
    ],
  );
}
