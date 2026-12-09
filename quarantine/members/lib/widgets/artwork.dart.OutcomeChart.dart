// Cut from lib/widgets/artwork.dart on 2026-09-24 (stale-code quarantine).
// Symbols: figmaAsset, _desktop, _mobile, OutcomeChart.
// Why stale: No caller of OutcomeChart; figmaAsset/_desktop/_mobile served only it and RangeGraphic.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/widgets/artwork.dart lines 8-123 (figmaAsset, _desktop, _mobile, OutcomeChart) ----
Widget figmaAsset(
  String name, {
  double? width,
  double? height,
  Color? color,
  BoxFit fit = BoxFit.contain,
}) => SvgPicture.asset(
  'assets/figma/$name.svg',
  width: width,
  height: height,
  fit: fit,
  excludeFromSemantics: true,
  colorFilter: color == null ? null : ColorFilter.mode(color, BlendMode.srcIn),
);

const _desktop = [
  (120.0, 0.0),
  (114.0, 26.0),
  (126.0, 14.0),
  (138.0, 2.0),
  (140.0, 10.0),
  (140.0, 22.0),
  (140.0, 34.0),
  (140.0, 48.0),
  (140.0, 62.0),
  (140.0, 76.0),
  (140.0, 90.0),
  (140.0, 104.0),
  (140.0, 116.0),
  (140.0, 126.0),
  (96.0, 44.0),
  (140.0, 56.0),
  (132.0, 8.0),
  (18.0, 122.0),
  (30.0, 110.0),
  (44.0, 96.0),
  (58.0, 82.0),
  (72.0, 68.0),
  (86.0, 54.0),
  (100.0, 40.0),
];
const _mobile = [
  (88.0, 0.0),
  (76.0, 28.0),
  (88.0, 16.0),
  (100.0, 4.13),
  (104.0, 8.0),
  (104.0, 20.0),
  (104.0, 32.0),
  (104.0, 44.0),
  (104.0, 56.0),
  (104.0, 68.0),
  (104.0, 80.0),
  (16.0, 88.0),
  (28.0, 76.0),
  (40.0, 64.0),
  (52.0, 52.0),
  (64.0, 40.0),
];

class OutcomeChart extends StatelessWidget {
  const OutcomeChart({super.key, this.compact = false, this.selected = 0});
  final bool compact;
  final int selected;
  @override
  Widget build(BuildContext context) {
    final palette = QuantlayRenderPalette.of(context);
    final lines = compact ? _mobile : _desktop;
    final height = compact ? 210.0 : 300.0;
    final prefix = compact ? 'mobile' : 'desktop';
    return Semantics(
      label: 'Illustrative paths branching into possible game outcomes',
      image: true,
      child: SizedBox(
        height: height,
        child: LayoutBuilder(
          builder: (context, constraints) => Stack(
            children: [
              for (var i = 0; i < lines.length; i++)
                Positioned(
                  left: constraints.maxWidth * (compact ? .027933 : .129309),
                  width: constraints.maxWidth * (compact ? .944134 : .741382),
                  top: lines[i].$1 - .5,
                  height: math.max(1, lines[i].$2 + 1),
                  child: AnimatedOpacity(
                    opacity: selected == 0 || (i + selected) % 3 != 0 ? 1 : .22,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    child: figmaAsset(
                      '$prefix-imgVector${i == 0 ? '' : i.toString()}',
                      color: i >= (compact ? 11 : 17)
                          ? palette.pathSelected
                          : palette.pathDefault,
                      fit: BoxFit.fill,
                    ),
                  ),
                ),
              Positioned(
                left: constraints.maxWidth * (compact ? .01955 : .126293),
                top: compact ? 101 : 136.5,
                width: compact ? 6 : 4.67,
                height: compact ? 6 : 7,
                child: figmaAsset(
                  '$prefix-imgVector${compact ? '16' : '24'}',
                  color: palette.source,
                  fit: BoxFit.fill,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
