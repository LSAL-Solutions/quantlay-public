// Cut from lib/features/explorer/finding_threshold_ladder.dart on 2026-09-24 (stale-code quarantine).
// Symbols: FindingAlternateLines, _FindingAlternateLinesState.
// Why stale: Only GameFinding (lib/features/explorer/game_finding.dart, quarantined) built this.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/features/explorer/finding_threshold_ladder.dart lines 29-181 (FindingAlternateLines, _FindingAlternateLinesState) ----
/// Alternate thresholds are a list: question, sportsbook, matching count.
/// The selected subject remains in the finding head, above the answer.
class FindingAlternateLines extends StatefulWidget {
  const FindingAlternateLines({
    super.key,
    required this.controller,
    required this.clause,
  });
  final ExplorerController controller;
  final MarketClause clause;
  @override
  State<FindingAlternateLines> createState() => _FindingAlternateLinesState();
}

class _FindingAlternateLinesState extends State<FindingAlternateLines> {
  Object? identity;
  List<MarketThresholdStep> steps = const [];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller.market,
    builder: (context, _) => content(context),
  );

  Widget content(BuildContext context) {
    final c = widget.controller, clause = widget.clause;
    final p = c.market.population;
    if (p == null || !MarketThresholdLadder.supports(clause.definition)) {
      return const SizedBox.shrink();
    }
    final query = c.market.hasApplied
        ? c.market.applied!
        : MarketQuery(
            snapshotKey: p.bundle.snapshotKey,
            revision: 0,
            clauses: [clause],
          );
    final catalog = c.market.pendingCatalog ?? c.market.catalog;
    final next = (p, query.contentKey, clause.id, catalog);
    if (next != identity) {
      identity = next;
      final result = c.market.hasApplied
          ? c.market.result!
          : MarketResult.evaluate(p, query);
      steps = MarketThresholdLadder(result, clause, catalog: catalog).steps;
    }
    if (steps.length < 2) return const SizedBox.shrink();
    final scheme = context.qlScheme;
    final now = DateTime.now();
    String sourceLabel(MarketThresholdPrice price) {
      final q = price.quote, source = price.offer.source;
      if (!c.market.catalogAvailable || q == null) {
        return '$source · price unavailable';
      }
      if (q.status != MarketQuoteStatus.active) {
        return '$source · ${q.status.name}';
      }
      if (q.quotedAt.isAfter(now.add(const Duration(minutes: 2)))) {
        return '$source · price unavailable';
      }
      final saved = now.difference(q.quotedAt) > const Duration(minutes: 2);
      return '$source · ${saved ? 'saved ' : ''}${americanLabel(q.american)}';
    }

    return Column(
      key: ValueKey('finding-ladder:${clause.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 24),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Text('ALTERNATE LINES', style: context.qlType.kicker),
              ),
              Text('GAMES', style: context.qlType.kicker),
            ],
          ),
        ),
        // A ladder ends, so its lines show whole and the page scrolls.
        QCompactScrollWindow(
          count: steps.length,
          rowExtent: 80,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final step in steps)
                Material(
                  color: Colors.transparent,
                  child: ListTile(
                    key: ValueKey(
                      'finding-threshold:${clause.id}:${step.threshold}',
                    ),
                    selected: step.selected,
                    selectedColor: scheme.onSurface,
                    selectedTileColor: scheme.surfaceContainerHighest,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadiusDirectional.only(
                        topStart: Radius.circular(step.selected ? 26 : 6),
                        bottomStart: const Radius.circular(6),
                        topEnd: const Radius.circular(6),
                        bottomEnd: const Radius.circular(6),
                      ),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    minLeadingWidth: 20,
                    horizontalTitleGap: 12,
                    minTileHeight: 72,
                    leading: Icon(
                      step.selected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      size: 20,
                      color: step.selected ? scheme.onSurface : scheme.outline,
                    ),
                    title: Text(
                      compactMarketQuestionLabel(step.definition),
                      semanticsLabel: marketQuestionLabel(step.definition),
                      style: context.qlType.label,
                    ),
                    subtitle: Text(
                      step.prices.isEmpty
                          ? 'No sportsbook quote'
                          : step.prices.map(sourceLabel).join(' · '),
                      style: context.qlType.caption,
                    ),
                    trailing: Text(
                      grouped(step.count),
                      semanticsLabel: '${grouped(step.count)} matching games',
                      style: context.qlType.score,
                    ),
                    onTap: () {
                      if (!step.selected) {
                        c.moveThreshold(
                          clauseId: clause.id,
                          from: clause.definition,
                          to: step.definition,
                        );
                      }
                    },
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
