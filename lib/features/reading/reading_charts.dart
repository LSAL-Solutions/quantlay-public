import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../theme.dart';
import 'game_reading.dart';

/// Twenty dots, each five simulated games in a hundred, split at the book's
/// line: count the dots past the line; there is no curve to read. The
/// under's dots sit before the line, the over's after it.
///
/// Motion (the canvas's motion board): on first view the dots reveal in
/// turn (300 ms in all, 12 ms apart); when the line or a scene moves the
/// split, the line slides and the dots it passes change side (250 ms).
/// Under reduced motion the strip stands at its end.
class DotStrip extends StatefulWidget {
  const DotStrip({
    super.key,
    required this.under,
    this.size = 11,
    this.gap = 4,
  });

  /// The under's chance per hundred; the strip rounds it to whole dots.
  final int under;
  final double size, gap;

  int get underDots => (under / 5).round().clamp(0, 20);

  @override
  State<DotStrip> createState() => _DotStripState();
}

class _DotStripState extends State<DotStrip>
    with SingleTickerProviderStateMixin {
  late final reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      reveal.value = 1;
    } else if (reveal.value == 0 && !reveal.isAnimating) {
      reveal.forward();
    }
  }

  @override
  void dispose() {
    reveal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    // A strip never runs past its card: in a narrow column the dots and
    // their gaps shrink together to the width there is.
    builder: (context, box) {
      final natural = 20 * widget.size + 21 * widget.gap + 2;
      final k = box.maxWidth.isFinite && box.maxWidth < natural
          ? box.maxWidth / natural
          : 1.0;
      return _strip(context, widget.size * k, widget.gap * k);
    },
  );

  Widget _strip(BuildContext context, double size, double gap) {
    final ink = QuantlayReadingColors.of(context);
    final left = widget.underDots, right = 20 - left;
    final width = 20 * size + 19 * gap + 2 + 2 * gap;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label:
          '$left of 20 dots under the line, $right over it; '
          'each dot is 5 of 100 simulated games',
      excludeSemantics: true,
      child: RepaintBoundary(
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: left.toDouble()),
          duration: reduced ? Duration.zero : const Duration(milliseconds: 250),
          curve: Easing.standard,
          builder: (context, split, _) => CustomPaint(
            size: Size(width, size + 12),
            painter: _DotStripPainter(
              under: split,
              reveal: reveal,
              size: size,
              gap: gap,
              underInk: ink.under,
              overInk: ink.over,
              line: ink.line,
            ),
          ),
        ),
      ),
    );
  }
}

class _DotStripPainter extends CustomPainter {
  _DotStripPainter({
    required this.under,
    required this.reveal,
    required this.size,
    required this.gap,
    required this.underInk,
    required this.overInk,
    required this.line,
  }) : super(repaint: reveal);

  /// Dots before the line; fractional while the line slides.
  final double under;
  final Animation<double> reveal;
  final double size, gap;
  final Color underInk, overInk, line;

  @override
  void paint(Canvas canvas, Size box) {
    final r = size / 2;
    final cy = box.height / 2;
    final step = size + gap, slot = 2 + gap;
    // The line keeps a slot of its own between the two sides; a dot the
    // line passes glides across it rather than jumping.
    double at(int i) => r + i * step + slot * (i + 1 - under).clamp(0.0, 1.0);
    final t = reveal.value;
    for (var i = 0; i < 20; i++) {
      // Each dot reveals over its own stretch of the 300 ms, 12 ms apart.
      final start = i * 12 / 300, span = 72 / 300;
      final k = Easing.emphasizedDecelerate.transform(
        ((t - start) / span).clamp(0.0, 1.0),
      );
      if (k <= 0) continue;
      final ink = i + .5 < under ? underInk : overInk;
      canvas.drawCircle(
        Offset(at(i), cy),
        r * (.6 + .4 * k),
        Paint()..color = ink.withValues(alpha: ink.a * k),
      );
    }
    canvas.drawRect(
      Rect.fromLTWH(under * step, 0, 2, box.height),
      Paint()..color = line,
    );
  }

  @override
  bool shouldRepaint(_DotStripPainter old) =>
      old.under != under ||
      old.reveal != reveal ||
      old.size != size ||
      old.gap != gap ||
      old.underInk != underInk ||
      old.overInk != overInk ||
      old.line != line;
}

/// The 20 quantile dots on the stat's own axis with the line through them:
/// where tonight's games land, and how many land past the line. Dots that
/// share a spot stack. With [onLine], the line drags (the threshold drag the
/// old market curve had, carried into the detail): the dots recolour as it
/// moves, it settles on the nearest half point, and a screen reader moves
/// it half a point at a time.
class QuantileDotPlot extends StatelessWidget {
  const QuantileDotPlot({
    super.key,
    required this.dots,
    required this.line,
    required this.unit,
    this.height = 96,
    this.domain,
    this.onLine,
    this.quantileLevels,
  });
  final List<double> dots;
  final double line;
  final String unit;
  final double height;

  /// The axis, fixed while the line is dragged; by default the dots' span
  /// and the line.
  final (double, double)? domain;

  /// The reader moved the line to a value (settled on half points).
  final ValueChanged<double>? onLine;
  // Explicit knots from a marginal forecast are not twenty simulated paths.
  final List<double>? quantileLevels;

  static const _pad = 10.0;

  (double, double) get _axis =>
      domain ?? (math.min(dots.first, line), math.max(dots.last, line));

  double _valueAt(double dx, double width) {
    final (lo, hi) = _axis;
    final t = ((dx - _pad) / math.max(width - 2 * _pad, 1)).clamp(0.0, 1.0);
    return lo + t * (hi - lo);
  }

  static double _half(double v) => (v * 2).round() / 2;

  @override
  Widget build(BuildContext context) {
    final ink = QuantlayReadingColors.of(context);
    final past = dots.where((d) => d > line).length;
    final label = quantileLevels != null
        ? [for (var i = 0; i < dots.length; i++)
            '${(quantileLevels![i] * 100).round()}: ${_fmt(dots[i])} $unit'].join(', ')
        :
        '20 dots, each 5 of 100 simulated games: $past past the line of '
        '${_fmt(line)} $unit, ${20 - past} short of it; the middle game '
        'lands near ${_fmt(dots[9] / 2 + dots[10] / 2)}';
    final plot = RepaintBoundary(
      child: SizedBox(
        height: height,
        child: CustomPaint(
          painter: _QuantilePainter(
            dots: dots,
            line: line,
            domain: _axis,
            underInk: ink.under,
            overInk: ink.over,
            lineInk: ink.line,
            axis: context.qlScheme.outlineVariant,
            label: context.qlType.metadata.copyWith(
              color: context.qlScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
    final move = onLine;
    if (move == null) {
      return Semantics(label: label, excludeSemantics: true, child: plot);
    }
    return Semantics(
      label: label,
      slider: true,
      value: _fmt(line),
      increasedValue: _fmt(line + .5),
      decreasedValue: _fmt(line - .5),
      onIncrease: () => move(line + .5),
      onDecrease: () => move(line - .5),
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, box) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragUpdate: (d) =>
              move(_valueAt(d.localPosition.dx, box.maxWidth)),
          onHorizontalDragEnd: (_) => move(_half(line)),
          onTapUp: (d) =>
              move(_half(_valueAt(d.localPosition.dx, box.maxWidth))),
          child: MouseRegion(
            cursor: SystemMouseCursors.resizeColumn,
            child: plot,
          ),
        ),
      ),
    );
  }
}

/// The same stat-axis chart using only the published quantile knots. The
/// threshold is the median; no draggable book line or simulated paths exist.
class MarginalRangePlot extends StatelessWidget {
  const MarginalRangePlot({super.key, required this.range, required this.unit});
  final ReadingRange range;
  final String unit;
  @override
  Widget build(BuildContext context) => QuantileDotPlot(
    dots: [
      if (range.range != null) range.range![0],
      range.likely[0], range.middle, range.likely[1],
      if (range.range != null) range.range![1],
    ],
    quantileLevels: [
      if (range.range != null) .1,
      .25, .5, .75,
      if (range.range != null) .9,
    ],
    line: range.middle,
    unit: unit,
  );
}

String _fmt(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

class _QuantilePainter extends CustomPainter {
  _QuantilePainter({
    required this.dots,
    required this.line,
    required this.domain,
    required this.underInk,
    required this.overInk,
    required this.lineInk,
    required this.axis,
    required this.label,
  });
  final List<double> dots;
  final double line;
  final (double, double) domain;
  final Color underInk, overInk, lineInk, axis;
  final TextStyle label;

  @override
  void paint(Canvas canvas, Size size) {
    final (lo, hi) = domain;
    final span = math.max(hi - lo, 1e-6);
    const pad = 10.0;
    final base = size.height - 18;
    double x(double v) => pad + (v - lo) / span * (size.width - 2 * pad);
    // One column per dot's diameter. The radius shrinks until the tallest
    // stack stands inside the plot: a prop that lands on a few values
    // (interceptions, touchdowns) stacks high, and a stack never climbs out
    // of its plot into the words above it.
    int tallest(double r) {
      final counts = <int, int>{};
      for (final d in dots) {
        final key = (x(d) / (2 * r)).floor();
        counts[key] = (counts[key] ?? 0) + 1;
      }
      return counts.values.fold(0, math.max);
    }

    var r = math.min(7.0, (size.width - 2 * pad) / 20 / 2 + 1);
    for (var i = 0; i < 4; i++) {
      final fit = ((base - 4) / math.max(tallest(r), 1) - 1) / 2;
      if (r <= fit) break;
      r = math.max(2.0, fit);
    }
    canvas.drawLine(
      Offset(pad, base),
      Offset(size.width - pad, base),
      Paint()
        ..color = axis
        ..strokeWidth = 1,
    );
    // Stack dots that would overlap: one column per dot's diameter.
    final columns = <int, int>{};
    for (final d in dots) {
      final cx = x(d);
      final key = (cx / (2 * r)).floor();
      final level = columns[key] = (columns[key] ?? -1) + 1;
      final c = Offset(key * 2 * r + r, base - r - 1 - level * (2 * r + 1));
      canvas.drawCircle(c, r, Paint()..color = d > line ? overInk : underInk);
    }
    final lx = x(line);
    canvas.drawLine(
      Offset(lx, 4),
      Offset(lx, base + 4),
      Paint()
        ..color = lineInk
        ..strokeWidth = 2,
    );
    for (final (v, align) in [(lo, 0.0), (line, .5), (hi, 1.0)]) {
      final tp = TextPainter(
        text: TextSpan(text: _fmt(v), style: label),
        textDirection: TextDirection.ltr,
      )..layout();
      final left = (x(v) - tp.width * align).clamp(0.0, size.width - tp.width);
      tp.paint(canvas, Offset(left, base + 5));
      tp.dispose();
    }
  }

  @override
  bool shouldRepaint(_QuantilePainter old) =>
      !listEquals(old.dots, dots) ||
      old.line != line ||
      old.domain != domain ||
      old.underInk != underInk ||
      old.overInk != overInk ||
      old.lineInk != lineInk ||
      old.axis != axis ||
      old.label != label;
}

/// His last games against tonight's line, oldest first. History is not
/// the sims, so it keeps neutral ink: games over the line in the answer
/// ink, under it in the rest ink.
class PastBars extends StatelessWidget {
  const PastBars({
    super.key,
    required this.past,
    required this.line,
    required this.unit,
    this.height = 104,
    this.labels = true,
  });
  final ReadingPast past;
  final double line;
  final String unit;
  final double height;
  final bool labels;

  @override
  Widget build(BuildContext context) {
    final ink = QuantlayReadingColors.of(context);
    return Semantics(
      label:
          'Last ${past.window} games: ${past.over} over ${_fmt(line)} '
          '$unit, ${past.window - past.over} not over',
      excludeSemantics: true,
      child: RepaintBoundary(
        child: SizedBox(
          height: height + (labels ? 14 : 0),
          child: CustomPaint(
            painter: _PastPainter(
              values: past.values,
              opponents: labels ? past.opponents : const [],
              line: line,
              overInk: context.qlScheme.onSurfaceVariant,
              underInk: ink.dotRest.withValues(alpha: .55),
              lineInk: ink.line,
              label: context.qlType.metadata.copyWith(
                color: context.qlScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PastPainter extends CustomPainter {
  _PastPainter({
    required this.values,
    required this.opponents,
    required this.line,
    required this.overInk,
    required this.underInk,
    required this.lineInk,
    required this.label,
  });
  final List<int> values;
  final List<String> opponents;
  final double line;
  final Color overInk, underInk, lineInk;
  final TextStyle label;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final chartHeight = size.height - (opponents.isEmpty ? 0 : 14);
    final top = math.max(values.reduce(math.max).toDouble(), line) * 1.08;
    final slot = size.width / values.length;
    final bar = math.max(4.0, slot * .64);
    for (var i = 0; i < values.length; i++) {
      final v = values[i].toDouble();
      final h = top <= 0 ? 0.0 : v / top * chartHeight;
      final left = i * slot + (slot - bar) / 2;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(left, chartHeight - h, bar, h),
          topLeft: const Radius.circular(3),
          topRight: const Radius.circular(3),
        ),
        Paint()..color = v > line ? overInk : underInk,
      );
      if (i < opponents.length) {
        final tp = TextPainter(
          text: TextSpan(text: opponents[i], style: label),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: slot);
        tp.paint(
          canvas,
          Offset(i * slot + (slot - tp.width) / 2, chartHeight + 3),
        );
        tp.dispose();
      }
    }
    final ly = chartHeight - line / top * chartHeight;
    canvas.drawLine(
      Offset(0, ly),
      Offset(size.width, ly),
      Paint()
        ..color = lineInk
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_PastPainter old) =>
      !listEquals(old.values, values) ||
      !listEquals(old.opponents, opponents) ||
      old.line != line ||
      old.overInk != overInk ||
      old.underInk != underInk ||
      old.lineInk != lineInk ||
      old.label != label;
}

/// A rate tonight against the league's: the league's tick is fixed, the
/// team's mark sits to its side, better or worse for the offence. A
/// [neutral] rate (a tendency, better for neither side: how often a coach
/// blitzes) wears the neutral ink; [when] says whose rate it is ("tonight",
/// "this season") and [note] adds a line beneath.
class RateTrack extends StatelessWidget {
  const RateTrack({
    super.key,
    required this.label,
    required this.tonight,
    required this.league,
    required this.unit,
    this.higherIsBetter = true,
    this.neutral = false,
    this.when = 'tonight',
    this.note,
  });
  final String label, unit, when;
  final double tonight, league;
  final bool higherIsBetter, neutral;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final ink = QuantlayReadingColors.of(context);
    final type = context.qlType;
    final better = higherIsBetter ? tonight >= league : tonight <= league;
    // The soft bars' tokens: their track, a list row's thickness and the
    // mark's size, as every other bar on the reading draws them.
    final bars = QuantlayBarTokens.of(context);
    // A team's rate in its own column wears the team's colour in place of
    // better or worse ([QuantlayTeamBars]).
    final own = bars.side;
    final color =
        own ??
        (neutral
            ? ink.dotRest
            : (tonight - league).abs() / math.max(league, 1e-6) < .05
            ? ink.close
            : (better ? ink.over : ink.under));
    // The track spans half to one and a half times the league's rate.
    final t = ((tonight / math.max(league, 1e-6)) - .5).clamp(0.0, 1.0);
    return Semantics(
      label:
          '$label: ${_fmt(tonight)} $unit $when, league ${_fmt(league)}'
          '${note == null ? '' : '. $note'}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: context.qlSpacing.vertical(QSpace.hair),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(child: Text(label, style: type.label)),
              Text(
                _fmt(tonight),
                // A team's colour marks the track; its figure keeps the
                // page's ink.
                style: neutral || own != null
                    ? type.dataStrong
                    : type.dataStrong.copyWith(color: color),
              ),
              Text(' · league ${_fmt(league)}', style: type.caption),
            ],
          ),
          SizedBox(
            height: bars.bar,
            child: CustomPaint(
              painter: _RatePainter(
                t: t,
                color: color,
                track: bars.track,
                tick: ink.line,
                thickness: bars.thin,
              ),
            ),
          ),
          if (note case final n?) Text(n, style: type.caption),
        ],
      ),
    );
  }
}

/// The seven run lanes, left end to right end, as columns: a bar for the
/// lane's share of the carries, the carries' yards above it and the other
/// side's yards below (the defense tonight, or the league). The yards above
/// wear the over's ink where they are better for the reader's team than
/// the yards below by half a yard, the under's where they are worse: more
/// yards is better for an offense ([higherIsBetter]), fewer for a defense.
class LaneChart extends StatelessWidget {
  const LaneChart({
    super.key,
    required this.lanes,
    required this.semanticLabel,
    this.higherIsBetter = true,
  });
  final List<({String lane, int per100, double? above, double? below})> lanes;
  final String semanticLabel;
  final bool higherIsBetter;

  static const short = {
    'Left end': 'LE',
    'Left tackle': 'LT',
    'Left guard': 'LG',
    'Middle': 'M',
    'Right guard': 'RG',
    'Right tackle': 'RT',
    'Right end': 'RE',
  };

  @override
  Widget build(BuildContext context) {
    final type = context.qlType, ink = QuantlayReadingColors.of(context);
    final most = lanes.fold<int>(1, (a, l) => l.per100 > a ? l.per100 : a);
    // The lanes' bars in the team's colour where they speak for one.
    final bars = QuantlayBarTokens.of(context);
    final mark = bars.sideBar(ink.over);
    final wash = bars.sideWash(context.qlScheme.surface) ?? ink.overWash;
    Color lead(double? above, double? below) {
      if (above == null || below == null) return context.qlScheme.onSurface;
      final gain = higherIsBetter ? above - below : below - above;
      if (gain >= .5) return ink.over;
      if (gain <= -.5) return ink.under;
      return context.qlScheme.onSurface;
    }

    String one(double? v) => v == null ? '—' : v.toStringAsFixed(1);
    return Semantics(
      label: semanticLabel,
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final l in lanes)
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    one(l.above),
                    style: type.data.copyWith(color: lead(l.above, l.below)),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    width: 18,
                    height: 8 + 56 * l.per100 / most,
                    decoration: BoxDecoration(
                      color: wash,
                      border: Border(top: BorderSide(color: mark, width: 2)),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(short[l.lane] ?? l.lane, style: type.kicker),
                  Text(one(l.below), style: type.caption),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _RatePainter extends CustomPainter {
  _RatePainter({
    required this.t,
    required this.color,
    required this.track,
    required this.tick,
    required this.thickness,
  });
  final double t, thickness;
  final Color color, track, tick;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2, half = thickness / 2;
    final pill = Radius.circular(half);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, cy - half, size.width, thickness),
        pill,
      ),
      Paint()..color = track,
    );
    final mid = size.width / 2;
    final x = t * size.width;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(math.min(mid, x), cy - half, math.max(mid, x), cy + half),
        pill,
      ),
      Paint()..color = color,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(mid - 1, 0, 2, size.height),
        const Radius.circular(1),
      ),
      Paint()..color = tick,
    );
    canvas.drawCircle(Offset(x, cy), size.height / 2, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_RatePainter old) =>
      old.t != t ||
      old.color != color ||
      old.track != track ||
      old.tick != tick ||
      old.thickness != thickness;
}

/// Every line the books offer in one stat, as one curve: the line along the
/// bottom, the over's count in 100 up the side, one dot per line with the
/// main line ringed. Below the curve lies the over's share of tonight's
/// sims, above it the under's, so the curve falls as the line rises and the
/// coin-flip line at 50 says where the call turns. The dots wear the one
/// colour language: the over's ink at 55 or more, the under's at 45 or
/// fewer, grey between. A settled prop draws its final number as a rule:
/// every line left of it went over, every line right of it under. A tap or a
/// drag picks the line to read ([onSelect]); a screen reader steps along.
class OverCurve extends StatelessWidget {
  const OverCurve({
    super.key,
    required this.lines,
    required this.overs,
    required this.main,
    required this.selected,
    required this.onSelect,
    required this.unit,
    this.value,
    this.height = 168,
  }) : assert(lines.length == overs.length && lines.length > 0);

  /// The lines, lowest first, and each one's over in 100.
  final List<double> lines;
  final List<int> overs;

  /// The main line's index, and the index being read.
  final int main, selected;
  final ValueChanged<int> onSelect;
  final String unit;

  /// The final number, once settled.
  final double? value;
  final double height;

  (double, double) get _domain {
    var lo = lines.first, hi = lines.last;
    if (value case final v?) {
      lo = math.min(lo, v);
      hi = math.max(hi, v);
    }
    return lo == hi ? (lo - 1, hi + 1) : (lo, hi);
  }

  int _nearest(double dx, double width) {
    final (lo, hi) = _domain;
    final plot = _OverCurvePainter.plot(Size(width, height));
    var best = 0;
    var gap = double.infinity;
    for (final (i, l) in lines.indexed) {
      final d = (plot.left + (l - lo) / (hi - lo) * plot.width - dx).abs();
      if (d < gap) {
        gap = d;
        best = i;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final ink = QuantlayReadingColors.of(context);
    final scheme = context.qlScheme;
    return Semantics(
      label:
          'Over in 100 at each of the ${lines.length} lines: ${overs.first} at '
          '${_fmt(lines.first)} $unit, ${overs.last} at ${_fmt(lines.last)}'
          '${value == null ? '' : '; the final was ${_fmt(value!)}'}',
      slider: true,
      value: '${_fmt(lines[selected])}: over ${overs[selected]} in 100',
      increasedValue: selected + 1 < lines.length
          ? '${_fmt(lines[selected + 1])}: over ${overs[selected + 1]} in 100'
          : null,
      decreasedValue: selected > 0
          ? '${_fmt(lines[selected - 1])}: over ${overs[selected - 1]} in 100'
          : null,
      onIncrease: selected + 1 < lines.length
          ? () => onSelect(selected + 1)
          : null,
      onDecrease: selected > 0 ? () => onSelect(selected - 1) : null,
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, box) {
          void pick(Offset at) {
            final i = _nearest(at.dx, box.maxWidth);
            if (i != selected) onSelect(i);
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => pick(d.localPosition),
            onHorizontalDragUpdate: (d) => pick(d.localPosition),
            child: RepaintBoundary(
              child: SizedBox(
                height: height,
                child: CustomPaint(
                  painter: _OverCurvePainter(
                    lines: lines,
                    overs: overs,
                    main: main,
                    selected: selected,
                    value: value,
                    domain: _domain,
                    overInk: ink.over,
                    underInk: ink.under,
                    closeInk: ink.close,
                    overWash: ink.overWash,
                    underWash: ink.underWash,
                    lineInk: ink.line,
                    axis: scheme.outlineVariant,
                    label: context.qlType.metadata.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _OverCurvePainter extends CustomPainter {
  _OverCurvePainter({
    required this.lines,
    required this.overs,
    required this.main,
    required this.selected,
    required this.value,
    required this.domain,
    required this.overInk,
    required this.underInk,
    required this.closeInk,
    required this.overWash,
    required this.underWash,
    required this.lineInk,
    required this.axis,
    required this.label,
  });
  final List<double> lines;
  final List<int> overs;
  final int main, selected;
  final double? value;
  final (double, double) domain;
  final Color overInk, underInk, closeInk, overWash, underWash, lineInk, axis;
  final TextStyle label;

  /// The plot inside the chart: room for the counts on the left, the final's
  /// word on top and the lines' numbers below.
  static Rect plot(Size size) =>
      Rect.fromLTRB(28, 18, size.width - 8, size.height - 20);

  void _text(Canvas canvas, String text, Offset at, double align, Size size) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: label),
      textDirection: TextDirection.ltr,
    )..layout();
    final left = (at.dx - tp.width * align).clamp(0.0, size.width - tp.width);
    tp.paint(canvas, Offset(left, at.dy - tp.height / 2));
    tp.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final box = plot(size);
    final (lo, hi) = domain;
    double x(double v) => box.left + (v - lo) / (hi - lo) * box.width;
    double y(int n) => box.bottom - n / 100 * box.height;
    // The under's share fills the plot; the over's is laid below the curve,
    // which runs flat from its first and last lines to the plot's edges.
    final curve = Path()..moveTo(box.left, y(overs.first));
    for (final (i, l) in lines.indexed) {
      curve.lineTo(x(l), y(overs[i]));
    }
    curve.lineTo(box.right, y(overs.last));
    final below = Path.from(curve)
      ..lineTo(box.right, box.bottom)
      ..lineTo(box.left, box.bottom)
      ..close();
    canvas.drawRect(box, Paint()..color = underWash);
    canvas.drawPath(below, Paint()..color = overWash);
    final quiet = Paint()
      ..color = axis
      ..strokeWidth = 1;
    canvas.drawLine(box.bottomLeft, box.bottomRight, quiet);
    canvas.drawLine(
      Offset(box.left, y(50)),
      Offset(box.right, y(50)),
      quiet,
    );
    canvas.drawPath(
      curve,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = lineInk.withValues(alpha: .55),
    );
    for (final n in [0, 50, 100]) {
      _text(canvas, '$n', Offset(box.left - 6, y(n)), 1, size);
    }
    // The line being read: a guide from the base to its dot.
    final sx = x(lines[selected]);
    canvas.drawLine(
      Offset(sx, box.bottom),
      Offset(sx, y(overs[selected])),
      Paint()
        ..color = lineInk
        ..strokeWidth = 1,
    );
    if (value case final v?) {
      final vx = x(v);
      canvas.drawLine(
        Offset(vx, box.top - 4),
        Offset(vx, box.bottom),
        Paint()
          ..color = lineInk
          ..strokeWidth = 2,
      );
      _text(canvas, 'Final ${_fmt(v)}', Offset(vx, 7), .5, size);
    }
    for (final (i, l) in lines.indexed) {
      final n = overs[i];
      final c = Offset(x(l), y(n));
      final ink = n >= 55
          ? overInk
          : n <= 45
          ? underInk
          : closeInk;
      canvas.drawCircle(c, i == selected ? 5 : 3, Paint()..color = ink);
      if (i == main) {
        canvas.drawCircle(
          c,
          7.5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = lineInk,
        );
      }
    }
    // The lowest and highest lines at the ends; the main line where it
    // stands, when it clears them.
    final base = box.bottom + 11;
    _text(canvas, _fmt(lines.first), Offset(x(lines.first), base), 0, size);
    _text(canvas, _fmt(lines.last), Offset(x(lines.last), base), 1, size);
    final mx = x(lines[main]);
    if ((mx - x(lines.first)).abs() > 44 && (x(lines.last) - mx).abs() > 44) {
      _text(canvas, _fmt(lines[main]), Offset(mx, base), .5, size);
    }
  }

  @override
  bool shouldRepaint(_OverCurvePainter old) =>
      !listEquals(old.lines, lines) ||
      !listEquals(old.overs, overs) ||
      old.main != main ||
      old.selected != selected ||
      old.value != value ||
      old.domain != domain ||
      old.overInk != overInk ||
      old.underInk != underInk ||
      old.closeInk != closeInk ||
      old.overWash != overWash ||
      old.underWash != underWash ||
      old.lineInk != lineInk ||
      old.axis != axis ||
      old.label != label;
}
