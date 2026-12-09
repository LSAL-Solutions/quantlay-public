// Cut from lib/features/explorer/explorer_companions.dart on 2026-09-24 (stale-code quarantine).
// Symbols: ExplorerCompactComparison.
// Why stale: No caller.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/features/explorer/explorer_companions.dart lines 442-474 (ExplorerCompactComparison) ----
class ExplorerCompactComparison extends StatelessWidget {
  const ExplorerCompactComparison({super.key, required this.controller});
  final ExplorerController controller;
  @override
  Widget build(BuildContext context) {
    if (controller.market.hasApplied) {
      return _AppliedMarketSummary(controller: controller);
    }
    final price = _shownPrice(controller);
    final chance = controller.comparisonChance;
    final equivalent = equivalentAmericanOdds(chance);
    if (controller.question == ExplorerQuestion.all) {
      return const SizedBox.shrink();
    }
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.tight,
      children: [
        Text('What the price means.', style: context.qlText.titleMedium),
        Text(
          'Quantlay ${(chance * 100).toStringAsFixed(1)}% · ${equivalent == null ? 'No finite equivalent' : '${americanLabel(equivalent)} equivalent odds'}',
          style: context.qlText.bodyMedium,
        ),
        if (price != null)
          Text(
            '${price.hypothetical ? 'Hypothetical example' : price.source} ${americanLabel(price.american)} · ${(price.impliedChance * 100).toStringAsFixed(1)}% implied',
            style: context.qlText.bodySmall,
          ),
        const Divider(height: 1),
      ],
    );
  }
}
