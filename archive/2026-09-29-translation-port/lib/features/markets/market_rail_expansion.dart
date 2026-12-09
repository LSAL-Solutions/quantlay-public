import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme.dart';
import 'market_contract.dart';
import 'market_rail_curve.dart';

/// A single plotting surface guarantees an identical x transform and zero gap
/// between the 110px evidence plot and its 56px derived probability curve.
class MarketRailCurveChart extends StatelessWidget {
  const MarketRailCurveChart({
    super.key,
    required this.curve,
    this.focused = false,
    this.onThreshold,
    this.onReset,
  });
  final MarketRailCurve curve;
  final bool focused;
  final ValueChanged<double>? onThreshold;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) {
    final style = context.qlType.metadata;
    final scaler = MediaQuery.textScalerOf(context);
    final spacing = context.qlSpacing;
    final inset = spacing.horizontal(QSpace.hair);
    final labelHeight = scaler.scale(style.fontSize!) * style.height!;
    final labelGap = spacing.vertical(QSpace.hair);
    return LayoutBuilder(
      builder: (context, box) {
        const histogramHeight = QuantlayChartTheme.marketHistogramHeight;
        const curveHeight = QuantlayChartTheme.marketCurveHeight;
        final plot = Rect.fromLTWH(
          inset,
          labelHeight + labelGap,
          math.max(1, box.maxWidth - inset * 2),
          histogramHeight + curveHeight,
        );
        final size = Size(
          box.maxWidth,
          plot.bottom + labelGap + labelHeight * 2 + labelGap,
        );
        void choose(Offset point) {
          final fraction = ((point.dx - plot.left) / plot.width).clamp(
            0.0,
            1.0,
          );
          onThreshold?.call(curve.low + fraction * (curve.high - curve.low));
        }

        return MouseRegion(
          cursor: onThreshold == null
              ? MouseCursor.defer
              : SystemMouseCursors.resizeLeftRight,
          child: GestureDetector(
            key: const ValueKey('market-curve-plot'),
            behavior: HitTestBehavior.opaque,
            onTapUp: onThreshold == null
                ? null
                : (d) => choose(d.localPosition),
            onHorizontalDragStart: onThreshold == null
                ? null
                : (d) => choose(d.localPosition),
            onHorizontalDragUpdate: onThreshold == null
                ? null
                : (d) => choose(d.localPosition),
            onDoubleTap: onReset,
            child: SizedBox.fromSize(
              size: size,
              child: CustomPaint(
                painter: _DistributionPainter(
                  curve: curve,
                  plot: plot,
                  style: style,
                  scaler: scaler,
                  labelGap: labelGap,
                  chart: QuantlayChartTheme.of(context),
                  ink: context.qlScheme.onSurface,
                  focused: focused,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DistributionPainter extends CustomPainter {
  const _DistributionPainter({
    required this.curve,
    required this.plot,
    required this.style,
    required this.scaler,
    required this.labelGap,
    required this.chart,
    required this.ink,
    required this.focused,
  });
  final MarketRailCurve curve;
  final Rect plot;
  final TextStyle style;
  final TextScaler scaler;
  final double labelGap;
  final QuantlayChartTheme chart;
  final Color ink;
  final bool focused;

  @override
  void paint(Canvas canvas, Size size) {
    const histogramHeight = QuantlayChartTheme.marketHistogramHeight;
    const curveHeight = QuantlayChartTheme.marketCurveHeight;
    final seam = plot.top + histogramHeight;
    double x(double v) =>
        plot.left +
        (v - curve.low) / math.max(1, curve.high - curve.low) * plot.width;
    double y(double probability) => plot.bottom - probability * curveHeight;
    final markerX = x(curve.line).clamp(plot.left, plot.right);
    final bins = curve.histogram(math.max(8, (plot.width / 10).floor()));
    final maxCount = bins.reduce(math.max);
    final barWidth = plot.width / bins.length;
    final bars = Path();
    for (var i = 0; i < bins.length; i++) {
      if (bins[i] == 0) continue;
      final height = bins[i] / maxCount * histogramHeight;
      bars.addRect(
        Rect.fromLTWH(
          plot.left + i * barWidth,
          seam - height,
          math.max(.5, barWidth - 2),
          height,
        ),
      );
    }
    canvas.drawPath(bars, Paint()..color = chart.context);
    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(
        curve.above ? markerX : plot.left,
        plot.top,
        curve.above ? plot.right : markerX,
        seam,
      ),
    );
    canvas.drawPath(bars, Paint()..color = chart.accent);
    canvas.restore();

    // Exact empirical CDF: a jump only where an outcome exists, never a fitted
    // density or a logarithmic scale. Include the exact threshold in the path.
    final positions = {
      curve.low,
      curve.high,
      curve.line.clamp(curve.low, curve.high),
      for (final v in curve.values) v.toDouble(),
    }.toList()..sort();
    final path = Path()..moveTo(x(curve.low), y(curve.chanceAt(curve.low)));
    if (curve.high > curve.low) {
      path.lineTo(x(curve.low), y(curve.chanceAt(curve.low + .000001)));
    }
    for (final v in positions.skip(1)) {
      final before = curve.chanceAt(v - .000001);
      path.lineTo(x(v), y(before));
      path.lineTo(x(v), y(curve.chanceAt(v)));
      if (v < curve.high) path.lineTo(x(v), y(curve.chanceAt(v + .000001)));
    }
    final fill = Path.from(path)
      ..lineTo(plot.right, plot.bottom)
      ..lineTo(plot.left, plot.bottom)
      ..close();
    canvas.drawPath(fill, Paint()..color = chart.accent.withValues(alpha: .12));
    canvas.drawPath(
      path,
      Paint()
        ..color = chart.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    canvas.drawLine(
      Offset(markerX, plot.top - labelGap),
      Offset(markerX, plot.bottom + labelGap),
      Paint()
        ..color = ink
        ..strokeWidth = focused ? 1.5 : 1,
    );
    final dot = Offset(markerX, y(curve.chance));
    canvas.drawCircle(dot, 3.5, Paint()..color = chart.accent);
    if (curve.bookChance case final double book) {
      if (curve.bookLine >= curve.low && curve.bookLine <= curve.high) {
        final bookX = x(curve.bookLine), bookY = y(book);
        canvas.drawLine(
          Offset(bookX - 5, bookY),
          Offset(bookX + 5, bookY),
          Paint()
            ..color = ink
            ..strokeWidth = 1.5,
        );
        label(
          canvas,
          'BOOK ${(book * 100).round()}',
          Offset(bookX + labelGap + 5, bookY),
          size,
          paper: true,
          above: bookY > plot.bottom - scaler.scale(style.fontSize!) * 2,
        );
      }
    }
    label(
      canvas,
      '${(curve.chance * 100).round()} OF 100 AT ${marketNumber(curve.line)}',
      Offset(markerX + labelGap, 0),
      size,
      paper: true,
    );
    final axisY = plot.bottom + labelGap;
    label(
      canvas,
      '${marketNumber(curve.low)} ${curve.unit}',
      Offset(plot.left, axisY),
      size,
    );
    label(
      canvas,
      '${marketNumber(curve.high)} ${curve.unit}',
      Offset(plot.right, axisY),
      size,
      right: true,
    );
    label(
      canvas,
      'LINE ${marketNumber(curve.line)}',
      Offset(
        markerX,
        axisY + scaler.scale(style.fontSize!) * style.height! + labelGap,
      ),
      size,
      center: true,
    );
  }

  void label(
    Canvas canvas,
    String value,
    Offset at,
    Size size, {
    bool paper = false,
    bool right = false,
    bool center = false,
    bool above = false,
  }) {
    final text = TextPainter(
      text: TextSpan(text: value, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout(maxWidth: size.width);
    var left =
        at.dx -
        (right
            ? text.width
            : center
            ? text.width / 2
            : 0);
    if (paper && left + text.width > size.width) {
      left = at.dx - text.width - labelGap * 2;
    }
    left = left.clamp(0.0, math.max(0.0, size.width - text.width));
    final top = above ? at.dy - text.height - labelGap : at.dy;
    final bounds = Rect.fromLTWH(left, top, text.width, text.height);
    if (paper) canvas.drawRect(bounds.inflate(1), Paint()..color = chart.paper);
    text.paint(canvas, bounds.topLeft);
    text.dispose();
  }

  @override
  bool shouldRepaint(_DistributionPainter old) =>
      old.curve != curve ||
      old.plot != plot ||
      old.style != style ||
      old.scaler != scaler ||
      old.chart != chart ||
      old.ink != ink ||
      old.focused != focused ||
      old.labelGap != labelGap;
}
