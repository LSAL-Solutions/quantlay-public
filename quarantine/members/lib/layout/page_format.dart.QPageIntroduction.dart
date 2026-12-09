// Cut from lib/layout/page_format.dart on 2026-09-24 (stale-code quarantine).
// Symbols: QPageIntroduction.
// Why stale: No caller.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/layout/page_format.dart lines 94-106 (QPageIntroduction) ----
/// A reader's opening block shares the landing page's compact vertical rhythm.
class QPageIntroduction extends StatelessWidget {
  const QPageIntroduction({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => QColumn(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    gap: QSpace.snug,
    children: children,
  );
}
