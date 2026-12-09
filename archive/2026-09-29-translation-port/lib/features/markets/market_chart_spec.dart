import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme.dart';

class MarketChartSpec {
  const MarketChartSpec({
    required this.kind,
    required this.x,
    required this.all,
    required this.matching,
    required this.palette,
    this.threshold,
    this.step = 1,
    this.stepBefore = false,
    this.markers = const [],
  });
  final String kind;
  final List<double> x, all, matching;
  final QuantlayRenderPalette palette;
  final double? threshold;
  final double step;
  final bool stepBefore;
  final List<(double, double)> markers;
  double get low => x.first;
  double get high => x.last + (kind == 'chance' ? 0 : step);
  double get peak => kind == 'histogram' ? all.fold<double>(1, math.max) : 1;
  String json() {
    String color(Color c) =>
        '#${c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}';
    return jsonEncode({
      'kind': kind,
      'x': x,
      'all': all,
      'matching': matching,
      'low': low,
      'high': high,
      'peak': peak,
      'step': step,
      'threshold': threshold,
      'stepBefore': stepBefore,
      'markers': markers.map((m) => [m.$1, m.$2]).toList(),
      'hollowMarketMarker': palette.hollowMarketMarker,
      'palette': {
        'all': color(palette.geometry),
        'matching': color(palette.pathSelected),
        'threshold': color(palette.market),
        'edge': color(palette.edge),
      },
    });
  }
}

class MarketChartFallback extends StatelessWidget {
  const MarketChartFallback({super.key, required this.spec});
  final MarketChartSpec spec;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _MarketPainter(spec), size: Size.infinite);
}

class _MarketPainter extends CustomPainter {
  const _MarketPainter(this.spec);
  final MarketChartSpec spec;
  @override
  void paint(Canvas canvas, Size size) {
    final s = spec;
    double x(double value) =>
        (value - s.low) / math.max(1, s.high - s.low) * size.width;
    double y(double value) => size.height - value / s.peak * (size.height - 4);
    for (final f in [0.0, .5, 1.0]) {
      canvas.drawLine(
        Offset(0, y(s.peak * f)),
        Offset(size.width, y(s.peak * f)),
        Paint()..color = s.palette.edge.withValues(alpha: .5),
      );
    }
    if (s.kind == 'histogram' || s.kind == 'mass') {
      for (var i = 0; i < s.x.length; i++) {
        final left = x(s.x[i]), right = x(s.x[i] + s.step);
        canvas.drawRect(
          Rect.fromLTRB(left + .5, y(s.all[i]), right - .5, size.height),
          Paint()..color = s.palette.geometry.withValues(alpha: .5),
        );
        final inset = math.min(2.0, (right - left) / 6);
        canvas.drawRect(
          Rect.fromLTRB(
            left + inset,
            y(s.matching[i]),
            right - inset,
            size.height,
          ),
          Paint()..color = s.palette.pathSelected.withValues(alpha: .85),
        );
      }
    } else {
      void profile(List<double> values, Color color, bool fill) {
        final path = Path()..moveTo(x(s.x.first), y(values.first));
        for (var i = 1; i < s.x.length; i++) {
          path.lineTo(
            x(s.stepBefore ? s.x[i - 1] : s.x[i]),
            y(s.stepBefore ? values[i] : values[i - 1]),
          );
          path.lineTo(x(s.x[i]), y(values[i]));
        }
        if (s.kind != 'chance') path.lineTo(x(s.high), y(values.last));
        canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
        if (fill) {
          path.lineTo(x(s.high), size.height);
          path.lineTo(0, size.height);
          path.close();
          canvas.drawPath(path, Paint()..color = color.withValues(alpha: .12));
        }
      }

      if (s.kind != 'chance') profile(s.all, s.palette.geometry, false);
      profile(s.matching, s.palette.pathSelected, true);
    }
    for (final marker in s.markers) {
      canvas.drawCircle(
        Offset(x(marker.$1), y(marker.$2)),
        3.5,
        Paint()
          ..color = s.palette.market
          ..strokeWidth = 1.5
          ..style = s.palette.hollowMarketMarker
              ? PaintingStyle.stroke
              : PaintingStyle.fill,
      );
    }
    if (s.threshold != null &&
        s.threshold! >= s.low &&
        s.threshold! <= s.high) {
      for (var top = 0.0; top < size.height; top += 8) {
        canvas.drawLine(
          Offset(x(s.threshold!), top),
          Offset(x(s.threshold!), math.min(top + 4, size.height)),
          Paint()
            ..color = s.palette.market
            ..strokeWidth = 1.4,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_MarketPainter old) => old.spec != spec;
}
