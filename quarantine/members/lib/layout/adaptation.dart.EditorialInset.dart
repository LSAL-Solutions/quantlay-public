// Cut from lib/layout/adaptation.dart on 2026-09-24 (stale-code quarantine).
// Symbols: EditorialInset.
// Why stale: No caller.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/layout/adaptation.dart lines 153-179 (EditorialInset) ----
/// A small editorial step; narrow or short reading surfaces retain all their
/// width. Padding, rather than transforms, keeps hit areas and semantics honest.
class EditorialInset extends StatelessWidget {
  const EditorialInset({
    super.key,
    required this.child,
    this.start = 0,
    this.end = 0,
  });
  final Widget child;
  final double start, end;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final layout = QuantlayPresentation.of(context, bounds);
      final enabled =
          !layout.shortWindow && layout.width / layout.textScale >= 940;
      return Padding(
        padding: EdgeInsetsDirectional.only(
          start: enabled ? start : 0,
          end: enabled ? end : 0,
        ),
        child: child,
      );
    },
  );
}
