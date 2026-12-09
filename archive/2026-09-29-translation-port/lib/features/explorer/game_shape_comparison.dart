import '../../layout/compact_layout.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../design_system.dart';
import 'explorer_bundle.dart';
import 'game_outcome_model.dart';

class GameShapeComparison extends StatelessWidget {
  const GameShapeComparison({super.key, required this.data, this.height, this.legend = true});
  final GameOutcomeData data;
  final double? height;

  /// False when the card seats the legend as its own heading, so it pins
  /// and collapses by the theme's mechanics instead of sitting in the figure.
  final bool legend;

  /// The legend row: the kicker and the two curves' counts.
  static Widget legendRow(BuildContext context, GameOutcomeData data) {
    final chart = QuantlayChartTheme.of(context);
    final type = context.qlType;
    final selected = data.selectedMass?.fold<int>(0, (n, m) => n + m.count);
    return Row(
      spacing: 16,
      children: [
        Text('THE SHAPE', style: type.kicker),
        Flexible(
          child: Text(
            '━ Your ${selected == null ? 'selection' : grouped(selected)}',
            style: type.caption.copyWith(color: chart.accent),
            maxLines: 1,
          ),
        ),
        Flexible(
          child: Text(
            '━ All ${grouped(data.bundle.populationCount)}',
            style: type.caption,
            maxLines: 1,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final chart = QuantlayChartTheme.of(context);
    final selected = data.selectedMass?.fold<int>(0, (n, m) => n + m.count);
    final type = context.qlType;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final panelHeight = height ?? 350 * scale;
    final mass = data.fullMass;
    final low = mass.map((m) => m.value).reduce(math.min).toDouble();
    final high = mass.map((m) => m.value).reduce(math.max).toDouble();
    final zero = (-low / math.max(1, high - low)).clamp(0.0, 1.0);
    return SizedBox(
      height: panelHeight,
      child: QSurface(
        role: QSurfaceRole.sheet,
        // Shares the enclosing chart card's inset with the market table.
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (legend)
              SizedBox(
                // Compact: legend 20, chart 140, axis 20, padding 20 of the 200.
                height: QCompact.of(context)
                    ? 20
                    : QuantlayChartTheme.marketHeaderHeight * scale,
                child: legendRow(context, data),
              ),
            // The arch sits behind the distribution; the curves keep their full plot.
            Expanded(
              child: QPlotFrame(
                shape: QPlotShape.arch,
                // The dome is the band step, as the hero cards are: one
                // lighter than the recessed well.
                tone: QuantlayChartTheme.of(context).frame,
                child: Semantics(
                key: const ValueKey('game-outcome-marginal'),
                image: true,
                label: 'Final-margin distributions. Each curve is normalized to its own count. The full population stays visible.',
                child: CustomPaint(
                  painter: _ShapePainter(
                    data,
                    chart.accent,
                    context.qlScheme.onSurfaceVariant,
                    chart.rule,
                    showThreshold: QCompact.of(context),
                  ),
                  size: Size.infinite,
                ),
              ),
              ),
            ),
            SizedBox(
              height: 20 * scale,
              child: Stack(
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${data.bundle.awayCode} ahead',
                      style: type.metadata,
                    ),
                  ),
                  Align(
                    alignment: Alignment(zero * 2 - 1, 0),
                    child: Text('Even', style: type.metadata),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      '${data.bundle.homeCode} ahead',
                      style: type.metadata,
                    ),
                  ),
                ],
              ),
            ),
            if (QCompact.of(context)) const SizedBox(height: 20),
            if (panelHeight / scale >= 250)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  selected == 0
                      ? 'No games match. The full population remains visible.'
                      : 'Both curves total 100% of their own games. Compare shapes, not counts.',
                  style: type.caption,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ShapePainter extends CustomPainter {
  _ShapePainter(this.data, this.accent, this.reference, this.rule, {this.showThreshold = false});
  final bool showThreshold;
  final GameOutcomeData data;
  final Color accent, reference, rule;
  @override
  void paint(Canvas canvas, Size size) {
    // Shared bins and x/y scales; normalize by each population, never its
    // peak. The reading bins the mass once; the painter only draws it.
    final (low, high) = data.massRange;
    final all = data.fullDensity, selected = data.selectedDensity;
    final peak = math.max(.01, [...all, ...selected].reduce(math.max));
    Path line(List<double> values) {
      final p = Path();
      for (var i = 0; i < values.length; i++) {
        final x = i / (values.length - 1) * size.width,
            y = size.height - values[i] / peak * (size.height - 8);
        if (i == 0) {
          p.moveTo(x, y);
        } else {
          p.lineTo(x, y);
        }
      }
      return p;
    }

    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      Paint()..color = rule,
    );
    final x = -low / math.max(1, high - low) * size.width;
    canvas.drawLine(
      Offset(x, 0),
      Offset(x, size.height),
      Paint()..color = rule,
    );
    if (showThreshold && data.threshold != null) {
      final threshold = (data.threshold! - low) / math.max(1, high - low) * size.width;
      if (threshold >= 0 && threshold <= size.width) {
        canvas.drawLine(Offset(threshold, 0), Offset(threshold, size.height), Paint()..color = accent..strokeWidth = 1);
      }
    }
    final p = line(selected);
    canvas.drawPath(
      Path.from(p)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close(),
      Paint()..color = accent.withValues(alpha: .14),
    );
    canvas.drawPath(
      line(all),
      Paint()
        ..color = reference
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.drawPath(
      p,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_ShapePainter old) =>
      old.data != data || old.accent != accent || old.reference != reference || old.showThreshold != showThreshold;
}
