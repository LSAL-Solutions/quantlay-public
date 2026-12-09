import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme.dart';
import '../explorer/explorer_bundle.dart';
import 'model_repository.dart';

/// Charts share the product palette. Only the coordinate mapping is computed;
/// reliability dots and uncertainty bounds come directly from the sealed read.
class CalibrationChart extends StatelessWidget {
  const CalibrationChart({
    super.key,
    required this.read,
    this.reliability = false,
  });
  final CalibrationRead read;
  final bool reliability;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        reliability
            ? 'WHAT HAPPENED · 0–100 IN 100'
            : 'CALIBRATED · 0–100 IN 100',
        style: context.qlType.kicker,
      ),
      Semantics(
        image: true,
        label: reliability
            ? '${read.count} sealed games. Observed frequency with 95 percent Wilson intervals against the stated probability.'
            : 'Raw to calibrated probability. ${read.interpretation}',
        child: SizedBox(
          height: 180,
          child: CustomPaint(
            painter: _CalibrationPainter(
              read,
              reliability,
              context.qlColors.simulation,
              QuantlayRegisterTheme.of(context).accent,
              QuantlayRegisterTheme.of(context).rule,
            ),
          ),
        ),
      ),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            reliability ? 'STATED · 0' : 'RAW · 0',
            style: context.qlType.kicker,
          ),
          Text('100', style: context.qlType.kicker),
        ],
      ),
    ],
  );
}

class _CalibrationPainter extends CustomPainter {
  const _CalibrationPainter(
    this.read,
    this.reliability,
    this.population,
    this.accent,
    this.rule,
  );
  final CalibrationRead read;
  final bool reliability;
  final Color population, accent, rule;
  @override
  void paint(Canvas canvas, Size size) {
    final area = Rect.fromLTRB(12, 12, size.width - 12, size.height - 12);
    Offset p(double x, double y) =>
        Offset(area.left + x * area.width, area.bottom - y * area.height);
    final base = Paint()
      ..color = rule
      ..strokeWidth = 1;
    canvas.drawLine(p(0, 0), p(1, 0), base);
    canvas.drawLine(p(0, 0), p(0, 1), base);
    for (var i = 0; i < 24; i++) {
      canvas.drawLine(p(i / 24, i / 24), p((i + .5) / 24, (i + .5) / 24), base);
    }
    canvas.save();
    canvas.clipRect(area.inflate(3));
    if (reliability) {
      final ink = Paint()
        ..color = population
        ..strokeWidth = 1.2;
      for (final bin in read.bins) {
        final x = (bin['pHat'] as num).toDouble();
        canvas.drawLine(
          p(x, (bin['wilsonLo'] as num).toDouble()),
          p(x, (bin['wilsonHi'] as num).toDouble()),
          ink..color = population.withValues(alpha: .5),
        );
        canvas.drawCircle(
          p(x, (bin['freq'] as num).toDouble()),
          3.5,
          ink..color = population,
        );
      }
    } else {
      final path = Path();
      for (var i = 1; i < 200; i++) {
        final x = i / 200, z = read.a + read.b * math.log(x / (1 - x));
        final point = p(x, 1 / (1 + math.exp(-z)));
        if (i == 1) {
          path.moveTo(point.dx, point.dy);
        } else {
          path.lineTo(point.dx, point.dy);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = accent
          ..strokeWidth = 2.2
          ..style = PaintingStyle.stroke,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CalibrationPainter old) =>
      old.read.data != read.data ||
      old.reliability != reliability ||
      old.population != population ||
      old.rule != rule ||
      old.accent != accent;
}

class ModelPopulationChart extends StatelessWidget {
  const ModelPopulationChart({super.key, required this.bundle});
  final ExplorerBundle bundle;
  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label:
        '${bundle.paths.length} drawn games from ${bundle.populationCount} saved games. Each path follows the recorded quarter scores.',
    child: SizedBox(
      height: 230,
      child: CustomPaint(
        painter: _WorldPainter(
          bundle,
          context.qlColors.simulation,
          QuantlayRegisterTheme.of(context).rule,
        ),
      ),
    ),
  );
}

class _WorldPainter extends CustomPainter {
  const _WorldPainter(this.bundle, this.ink, this.rule);
  final ExplorerBundle bundle;
  final Color ink, rule;
  @override
  void paint(Canvas canvas, Size size) {
    final masses = bundle.distributions[ExplorerMetric.margin]!;
    final low = math.min(masses.first.value, 0),
        high = math.max(masses.last.value, 1);
    Offset p(int q, int v) => Offset(
      12 + (size.width - 24) * q / 5,
      12 + (size.height - 24) * (high - v) / (high - low),
    );
    canvas.drawLine(p(0, 0), p(5, 0), Paint()..color = rule);
    final stroke = Paint()
      ..color = ink.withValues(alpha: .14)
      ..strokeWidth = .7
      ..style = PaintingStyle.stroke;
    for (final game in bundle.paths) {
      final path = Path()..moveTo(p(0, 0).dx, p(0, 0).dy);
      for (var i = 0; i < game.margin.length; i++) {
        final point = p(i + 1, game.margin[i]);
        path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(path, stroke);
    }
  }

  @override
  bool shouldRepaint(_WorldPainter old) =>
      old.bundle != bundle || old.ink != ink || old.rule != rule;
}

class ModelHistogram extends StatelessWidget {
  const ModelHistogram({super.key, required this.counts, required this.label});
  final List<num> counts;
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: label,
    child: SizedBox(
      height: 150,
      child: CustomPaint(
        painter: _Histogram(counts, context.qlColors.simulation),
      ),
    ),
  );
}

class _Histogram extends CustomPainter {
  const _Histogram(this.values, this.ink);
  final List<num> values;
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    final top = values.fold<num>(1, math.max),
        width = size.width / math.max(1, values.length);
    for (var i = 0; i < values.length; i++) {
      final h = values[i] / top * (size.height - 8);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * width, size.height - h, math.max(0, width - 3), h),
          const Radius.circular(2),
        ),
        Paint()..color = ink,
      );
    }
  }

  @override
  bool shouldRepaint(_Histogram old) => old.values != values || old.ink != ink;
}
