import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/scene_text.dart';
import 'finder_props.dart' show lineWords;
import 'game_reading.dart';

/// One line on a heat map of a prop's lines: where it stands, its over in
/// 100 of tonight's sims, how many books quote it, and whether it is the
/// main line.
typedef HeatLine = ({double line, int over, int books, bool main});

/// A prop's lines, the main one among them, lowest first.
List<HeatLine> heatLinesOf(ReadingProp p) => [
  for (final a in p.alternates)
    (line: a.line, over: a.over, books: a.books, main: false),
  if (p.line != null && p.lean != null)
    (line: p.line!, over: p.lean!.over, books: p.books, main: true),
]..sort((a, b) => a.line.compareTo(b.line));

/// The lines a prop's books offer as a heat map (owner 2026-10-18, "colour
/// is the rate; the cell still has to say how much is behind it"): each
/// cell's colour is its over in 100 of tonight's sims, toward the over's
/// ink above 50 and the under's below, the deeper the further from even;
/// the cell says its line, the count and how many books quote it. The rate
/// is the sims', every one of them behind every cell, so no cell withdraws;
/// what varies is the market's support, and a line one book alone offers
/// keeps an open, dashed edge: shade for the value, structure for the
/// support. Laid in rows of four, lowest first; a cell is a way to read its
/// line ([onSelect]).
class AlternatesHeat extends StatelessWidget {
  const AlternatesHeat({
    super.key,
    required this.lines,
    this.selected,
    this.onSelect,
    this.result,
  });
  final List<HeatLine> lines;
  final int? selected;
  final ValueChanged<int>? onSelect;

  /// Once the game is settled, how each line went: "Over", "Under", "Push".
  final String Function(double line)? result;

  static const columns = 4, gap = 6.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = (box.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        key: const ValueKey('alternates-heat'),
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final (i, l) in lines.indexed)
            SizedBox(
              width: width,
              child: HeatCell(
                key: ValueKey('alternates-heat-$i'),
                line: l,
                selected: i == selected,
                result: result?.call(l.line),
                onTap: onSelect == null ? null : () => onSelect!(i),
              ),
            ),
        ],
      );
    },
  );
}

/// A game's props on one map (owner 2026-10-18: the week's quick look, "this
/// heat map for the alternate lines"): a row for each prop with lines
/// beside its main one, the strongest lean first; across, its lines from
/// two below the main to two above, each cell a [HeatCell]. The columns are
/// steps from the main line, the same on every row, so the map has levels
/// on both of its axes.
class AlternatesHeatMap extends StatelessWidget {
  const AlternatesHeatMap({super.key, required this.reading, this.rows = 6});
  final GameReading reading;
  final int rows;

  /// The steps either side of the main line a row shows.
  static const reach = 2;

  /// A name as a row has room for it: "P. Mahomes", "K. Walker III".
  static String short(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length < 2 || parts.first.isEmpty) return name;
    return '${parts.first[0]}. ${parts.skip(1).join(' ')}';
  }

  /// The props the map holds: those with lines beside the main one,
  /// strongest lean first.
  static List<ReadingProp> propsOf(GameReading r, {int rows = 6}) =>
      ([
              for (final p in r.props)
                if (p.alternates.isNotEmpty && p.line != null && p.lean != null)
                  p,
            ]
            ..sort((a, b) => b.lean!.per100.compareTo(a.lean!.per100)))
          .take(rows)
          .toList();

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final quiet = context.qlScheme.onSurfaceVariant;
    final props = propsOf(reading, rows: rows);
    if (props.isEmpty) {
      return Text(
        'No lines beside the main ones for this game yet.',
        style: type.body,
      );
    }
    final head = type[QTypeRole.sceneDate].copyWith(color: quiet);
    return Column(
      key: const ValueKey('alternates-heat-map'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AlternatesHeat.gap,
      children: [
        Row(
          spacing: AlternatesHeat.gap,
          children: [
            const Spacer(flex: 4),
            for (var k = -reach; k <= reach; k++)
              Expanded(
                flex: 2,
                child: Text(
                  k == 0 ? 'Main' : k == -reach ? 'Lower' : k == reach ? 'Higher' : '',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: head,
                ),
              ),
          ],
        ),
        for (final p in props)
          Builder(
            builder: (context) {
              final lines = heatLinesOf(p);
              final main = lines.indexWhere((l) => l.main);
              return Row(
                key: ValueKey('alternates-heat-row-${p.id}'),
                spacing: AlternatesHeat.gap,
                children: [
                  Expanded(
                    flex: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          short(p.player.name),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type.label,
                        ),
                        Text(
                          p.words,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: type.caption.copyWith(color: quiet),
                        ),
                      ],
                    ),
                  ),
                  for (var k = -reach; k <= reach; k++)
                    Expanded(
                      flex: 2,
                      child: switch (main + k) {
                        final i when i >= 0 && i < lines.length => HeatCell(
                          line: lines[i],
                          compact: true,
                        ),
                        _ => const SizedBox.shrink(),
                      },
                    ),
                ],
              );
            },
          ),
        Text(
          'Shade is the over in 100 of tonight’s sims; a dashed edge, a line one book alone offers.',
          style: type.caption.copyWith(color: quiet),
        ),
      ],
    );
  }
}

/// One line's cell: its colour the over in 100 (toward the over's ink above
/// 50, the under's below, deeper the further from even), its words the
/// line, the count and the books that quote it (once settled, how it went).
/// The main line is ringed; a line one book alone offers has a dashed edge.
class HeatCell extends StatelessWidget {
  const HeatCell({
    super.key,
    required this.line,
    this.selected = false,
    this.compact = false,
    this.result,
    this.onTap,
  });
  final HeatLine line;
  final bool selected, compact;
  final String? result;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final ink = QuantlayReadingColors.of(context);
    final well = QuantlaySurfaces.of(context).well;
    final strength = ((line.over - 50).abs() / 50).clamp(0.0, 1.0);
    final fill = Color.lerp(
      well,
      line.over >= 50 ? ink.over : ink.under,
      .1 + .8 * strength,
    )!;
    final words = SceneText.carrierInk(fill);
    final edge = context.qlScheme.onSurface;
    final thin = line.books <= 1;
    final radius = BorderRadius.circular(context.qlShapes.sm);
    final cell = Container(
      height: compact ? 46 : 64,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: radius,
        border: selected || line.main
            ? Border.all(color: edge, width: selected ? 2 : 1.2)
            : null,
      ),
      child: CustomPaint(
        foregroundPainter: thin && !selected && !line.main
            ? _DashedEdge(words.withValues(alpha: .55), radius)
            : null,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                lineWords(line.line),
                maxLines: 1,
                style: type.caption.copyWith(
                  color: words.withValues(alpha: .8),
                  fontWeight: line.main ? FontWeight.w700 : null,
                ),
              ),
              Text(
                '${line.over}',
                maxLines: 1,
                style: (compact ? type.label : type.dataStrong).copyWith(
                  color: words,
                ),
              ),
              if (!compact)
                Text(
                  result ?? '${line.books} ${line.books == 1 ? 'book' : 'books'}',
                  maxLines: 1,
                  style: type[QTypeRole.sceneDate].copyWith(
                    color: words.withValues(alpha: .72),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return Semantics(
      button: onTap != null,
      selected: selected,
      label:
          '${lineWords(line.line)}${line.main ? ', the main line' : ''}: '
          'over ${line.over} in 100'
          '${result != null ? ', went ${result!.toLowerCase()}' : ', quoted by ${line.books} ${line.books == 1 ? 'book' : 'books'}'}',
      excludeSemantics: true,
      child: onTap == null
          ? cell
          : InkWell(onTap: onTap, borderRadius: radius, child: cell),
    );
  }
}

/// A cell's open edge: a dashed outline inside its corners.
class _DashedEdge extends CustomPainter {
  const _DashedEdge(this.color, this.radius);
  final Color color;
  final BorderRadius radius;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(radius.toRRect(Offset.zero & size).deflate(1));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = color;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 7) {
        canvas.drawPath(metric.extractPath(d, d + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedEdge old) =>
      old.color != color || old.radius != radius;
}
