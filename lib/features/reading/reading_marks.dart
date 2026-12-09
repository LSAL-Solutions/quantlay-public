import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import 'game_reading.dart';

/// The reading's direction marks: shape and word always travel with the
/// colour, so the call reads without it.
String leanArrow(LeanSide side, {bool close = false}) =>
    close ? '●' : (side == LeanSide.over ? '▲' : '▼');

String reasonArrow(ReasonDirection direction) => switch (direction) {
  ReasonDirection.over => '▲',
  ReasonDirection.under => '▼',
  ReasonDirection.none => '●',
};

Color leanInk(BuildContext context, LeanSide side, {bool close = false}) {
  final ink = QuantlayReadingColors.of(context);
  return close ? ink.close : (side == LeanSide.over ? ink.over : ink.under);
}

Color reasonInk(BuildContext context, ReasonDirection direction) {
  final ink = QuantlayReadingColors.of(context);
  return switch (direction) {
    ReasonDirection.over => ink.over,
    ReasonDirection.under => ink.under,
    ReasonDirection.none => ink.close,
  };
}

/// A number the reader compares across rows, in a box that does not move
/// when the number changes (tabular figures, fixed width).
class ReadingFigure extends StatelessWidget {
  const ReadingFigure(this.value, {super.key, this.style, this.width});
  final String value;
  final TextStyle? style;
  final double? width;
  @override
  Widget build(BuildContext context) {
    final text = Text(
      value,
      textAlign: TextAlign.end,
      maxLines: 1,
      // The data roles are the mono face: its digits already line up.
      style: style ?? context.qlType.dataStrong,
    );
    return width == null ? text : SizedBox(width: width, child: text);
  }
}

/// The lean: words plus one number, counted in simulated games, never
/// odds. A status mark, not a control, so it takes the badge's rectangle,
/// never a pill (a pill is a selector everywhere in the product).
class LeanMark extends StatelessWidget {
  const LeanMark(this.lean, {super.key, this.dense = false});
  final ReadingLean lean;

  /// The row form: the arrow, the side and the number only.
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final close = lean.close;
    final ink = leanInk(context, lean.side, close: close);
    final reading = QuantlayReadingColors.of(context);
    // Told by its wash, never an outline; a close call on the well's tone.
    final wash = close
        ? QuantlaySurfaces.of(context).well
        : (lean.side == LeanSide.over ? reading.overWash : reading.underWash);
    final side = lean.side == LeanSide.over ? 'over' : 'under';
    final words = close ? lean.words : '${lean.words} $side';
    final label = dense ? (close ? 'Close' : side) : words;
    return Semantics(
      label: '$words, ${lean.per100} in 100 simulated games',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: wash,
          borderRadius: BorderRadius.circular(QuantlayActionTokens.chipCorner),
        ),
        child: Padding(
          padding: context.qlSpacing.badgePadding.add(
            const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          ),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '${leanArrow(lean.side, close: close)} '),
                TextSpan(text: label),
                const TextSpan(text: ' · '),
                TextSpan(
                  text: '${lean.per100}',
                  style: context.qlType.dataStrong.copyWith(color: ink),
                ),
              ],
            ),
            maxLines: 1,
            style: context.qlType.label.copyWith(color: ink),
          ),
        ),
      ),
    );
  }
}

/// "70 in 100": the chance, set large, with its unit.
class InHundred extends StatelessWidget {
  const InHundred(
    this.value, {
    super.key,
    this.ink,
    this.style,
    this.unit = 'in 100',
  });
  final int value;
  final Color? ink;
  final TextStyle? style;
  final String unit;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$value',
            style: (style ?? type.dataMedium).copyWith(color: ink),
          ),
          TextSpan(text: ' $unit', style: type.caption),
        ],
      ),
      maxLines: 1,
    );
  }
}

/// Up to three reasons, each naming one layer, pointing one way and
/// carrying one real number; a swing shows the chance at its two ends.
class ReasonList extends StatelessWidget {
  const ReasonList(this.reasons, {super.key, this.limit = 3});
  final List<ReadingReason> reasons;
  final int limit;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final shown = reasons.take(limit).toList();
    if (shown.isEmpty) return const SizedBox.shrink();
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.tight,
      children: [
        for (final r in shown)
          Semantics(
            container: true,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: context.qlScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(context.qlShapes.md),
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: context.qlSpacing.horizontal(QSpace.snug),
                  vertical: context.qlSpacing.vertical(QSpace.tight) + 2,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: context.qlSpacing.horizontal(QSpace.tight),
                  children: [
                    Text(
                      reasonArrow(r.direction),
                      style: type.label.copyWith(
                        color: reasonInk(context, r.direction),
                      ),
                    ),
                    Expanded(child: Text(r.text, style: type.body)),
                    if (r.swing case [final a, final b])
                      Tooltip(
                        message:
                            'The chance moves between $a and $b in 100 across this reason',
                        child: ReadingFigure('$a → $b', style: type.data),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// What would flip the call: a scene from tonight's sims and the over's
/// chance in it.
class FlipList extends StatelessWidget {
  const FlipList(this.flips, {super.key});
  final List<ReadingFlip> flips;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final ink = QuantlayReadingColors.of(context);
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.tight,
      children: [
        for (final f in flips)
          Row(
            spacing: context.qlSpacing.horizontal(QSpace.tight),
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: f.scene, style: type.label),
                      TextSpan(
                        text: '  ${f.share} in 100 sims',
                        style: type.caption,
                      ),
                    ],
                  ),
                ),
              ),
              Text('over', style: type.caption),
              ReadingFigure(
                '${f.over}',
                width: 32,
                style: type.dataStrong.copyWith(
                  color: f.over >= 50 ? ink.over : ink.under,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// Legs that move with this one in the same simulated games.
class TogetherList extends StatelessWidget {
  const TogetherList(this.together, {super.key});
  final List<ReadingTogether> together;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.tight,
      children: [
        for (final t in together)
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            spacing: context.qlSpacing.horizontal(QSpace.tight),
            children: [
              Expanded(
                flex: 3,
                child: Text('With ${t.withLabel}', style: type.body),
              ),
              ReadingFigure('${t.both}', width: 32),
              // Gives way to the next line on a narrow screen or at a large
              // text size rather than run past the card.
              Flexible(
                flex: 2,
                child: Text(
                  'both hit · ${t.unrelated} if unrelated',
                  style: type.caption,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// His splits: history, never mixed with tonight's sims.
class SplitsTable extends StatelessWidget {
  const SplitsTable(this.splits, {super.key});
  final ReadingSplits splits;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.hair,
      children: [
        Text(
          '${splits.games} games since ${splits.since} · yards per carry',
          style: type.caption,
        ),
        for (final r in splits.rows)
          Row(
            children: [
              Expanded(child: Text(r.label, style: type.body)),
              ReadingFigure('${r.carries}', width: 48, style: type.data),
              ReadingFigure(
                r.perCarry == null ? '—' : r.perCarry!.toStringAsFixed(1),
                width: 48,
              ),
            ],
          ),
      ],
    );
  }
}

/// The live pip: it breathes while a game is in play (1.6 s, the canvas
/// motion board), stands still under reduced motion and stops offscreen.
class LivePip extends StatefulWidget {
  const LivePip({super.key, required this.color});
  final Color color;
  @override
  State<LivePip> createState() => _LivePipState();
}

class _LivePipState extends State<LivePip> with SingleTickerProviderStateMixin {
  late final breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      breath.value = 1;
    } else if (!breath.isAnimating) {
      breath.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: const Size.square(8),
      painter: _PipPainter(breath, widget.color),
    ),
  );
}

class _PipPainter extends CustomPainter {
  _PipPainter(this.breath, this.color) : super(repaint: breath);
  final Animation<double> breath;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final t = Curves.easeInOut.transform(breath.value);
    canvas.drawCircle(
      c,
      size.width / 2 + 4 * t,
      Paint()..color = color.withValues(alpha: .22 * (1 - t)),
    );
    canvas.drawCircle(c, size.width / 2, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PipPainter old) => old.color != color;
}
