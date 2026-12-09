// Cut from lib/features/players/player_brief.dart on 2026-09-24 (stale-code quarantine).
// Symbols: PlayerChanceCurve.
// Why stale: No caller.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/features/players/player_brief.dart lines 1208-1281 (PlayerChanceCurve) ----
class PlayerChanceCurve extends StatelessWidget {
  const PlayerChanceCurve({super.key, required this.result});
  final PlayerResult result;
  @override
  Widget build(BuildContext context) {
    final r = result;
    if (r.referenceValues.isEmpty || r.denominator == 0) {
      return const Text('No eligible games for this threshold curve.');
    }
    final xs = [
      for (
        var v = r.referenceValues.first - 1;
        v <= r.referenceValues.last + 1;
        v++
      )
        v.toDouble(),
    ];
    final ys = xs.map((v) => r.chanceAt(v) ?? 0).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Text('Custom threshold curve', style: context.qlText.titleMedium),
        const Text('100%'),
        SizedBox(
          height: 160,
          child: Semantics(
            image: true,
            label:
                'Exact ${comparatorLabel(r.event.definition.comparator)} chance by threshold, 0 to 100 percent. Edit the exact threshold to inspect a result.',
            child: ExcludeSemantics(
              child: MarketChartSurface(
                spec: MarketChartSpec(
                  kind: 'chance',
                  x: xs,
                  all: ys,
                  matching: ys,
                  threshold: r.event.definition.line,
                  stepBefore: {
                    MarketComparator.atLeast,
                    MarketComparator.under,
                  }.contains(r.event.definition.comparator),
                  palette: QuantlayRenderPalette.of(context),
                ),
              ),
            ),
          ),
        ),
        const Text('0%'),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [Text('${xs.first.toInt()}'), Text('${xs.last.toInt()}')],
        ),
        Text(
          '${measureLabel(r.event.definition.species)} · chance within ${grouped(r.denominator)} eligible saved games',
          style: context.qlText.bodySmall,
        ),
        QExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Exact threshold values'),
          children: [
            for (final (i, x) in xs.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Text(
                  '${comparatorLabel(r.event.definition.comparator)} ${x.toInt()}: ${(ys[i] * 100).toStringAsFixed(1)}%',
                ),
              ),
          ],
        ),
      ],
    );
  }
}
