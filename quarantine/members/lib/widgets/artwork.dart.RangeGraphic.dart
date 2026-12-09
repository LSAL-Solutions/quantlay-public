// Cut from lib/widgets/artwork.dart on 2026-09-24 (stale-code quarantine).
// Symbols: RangeGraphic.
// Why stale: No caller (Calibration in the same file stays).
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/widgets/artwork.dart lines 152-201 (RangeGraphic) ----
class RangeGraphic extends StatelessWidget {
  const RangeGraphic({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'Illustrative pregame range and actual result marker',
    child: SizedBox(
      height: 80,
      child: LayoutBuilder(
        builder: (context, constraints) => Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 33,
              height: 14,
              child: figmaAsset(
                'desktop-imgVector25',
                color: context.qlScheme.outlineVariant,
                fit: BoxFit.fill,
              ),
            ),
            Positioned(
              left: constraints.maxWidth * .2056,
              width: constraints.maxWidth * .4889,
              top: 33,
              height: 14,
              child: figmaAsset(
                'desktop-imgVector26',
                color: context.qlColors.neutralGeometry,
                fit: BoxFit.fill,
              ),
            ),
            Positioned(
              left: constraints.maxWidth * .7944,
              width: 2,
              top: 21,
              height: 38,
              child: figmaAsset(
                'desktop-imgVector27',
                color: context.qlScheme.onSurface,
                fit: BoxFit.fill,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
