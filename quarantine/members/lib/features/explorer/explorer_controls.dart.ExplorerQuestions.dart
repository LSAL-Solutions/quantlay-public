// Cut from lib/features/explorer/explorer_controls.dart on 2026-09-24 (stale-code quarantine).
// Symbols: ExplorerQuestions.
// Why stale: Only ExplorerBodyState (quarantined with it) built this.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/features/explorer/explorer_controls.dart lines 8-35 (ExplorerQuestions) ----
class ExplorerQuestions extends StatelessWidget {
  const ExplorerQuestions({
    super.key,
    required this.controller,
    this.includeHomeWin = false,
  });
  final ExplorerController controller;
  final bool includeHomeWin;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final q in ExplorerQuestion.values.where(
        (q) => includeHomeWin || q != ExplorerQuestion.homeWin,
      ))
        FilterChip(
          label: QPopulationLabel(
            label: controller.bundle!.questionLabel(q),
            count: controller.bundle!.countFor(q),
            total: controller.bundle!.populationCount,
          ),
          selected: controller.isQuickQuestion(q),
          onSelected: (_) => controller.choose(q, userInitiated: true),
        ),
    ],
  );
}
