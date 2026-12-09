import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme.dart';
import '../homepage/home_analysis.dart';
import '../explorer/explorer_bundle.dart';

/// Charts require an admitted analysis. There is no synthetic-curve fallback.
class HighlightChart extends StatelessWidget {
  const HighlightChart({super.key, required this.analysis});
  final HomeAnalysis analysis;
  @override
  Widget build(BuildContext context) {
    if (analysis.kind == AnalysisKind.unavailable) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(28, 40, 28, 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 12,
          children: [
            Icon(
              Icons.cloud_outlined,
              size: 30,
              color: context.qlScheme.onSurfaceVariant,
            ),
            Text('Weather · venue · roof', style: context.qlText.titleSmall),
            Text('Awaiting verified context', style: context.qlText.labelSmall),
          ],
        ),
      );
    }
    final semantics = switch (analysis.kind) {
      AnalysisKind.question =>
        '${analysis.axisLabel}. ${analysis.forecast.countFor(analysis.question)} of ${analysis.forecast.populationCount} games match ${analysis.forecast.questionLabel(analysis.question)}.',
      AnalysisKind.interval =>
        '${analysis.axisLabel}. p10 to p90: ${analysis.percentile(.1)} to ${analysis.percentile(.9)}. p25 to p75: ${analysis.percentile(.25)} to ${analysis.percentile(.75)}. No actual result connected.',
      _ =>
        '${analysis.unit}: ${analysis.data.map((d) => '${d.label} ${d.value.toStringAsFixed(1)}').join(', ')}.',
    };
    return Semantics(
      image: true,
      label: semantics,
      child: LayoutBuilder(
        builder: (context, c) => CustomPaint(
          size: Size(c.maxWidth, c.maxHeight),
          painter: _AnalysisPainter(
            analysis,
            QuantlayRenderPalette.of(context),
            context.qlText.labelSmall!,
          ),
        ),
      ),
    );
  }
}

class _AnalysisPainter extends CustomPainter {
  const _AnalysisPainter(this.analysis, this.palette, this.style);
  final HomeAnalysis analysis;
  final QuantlayRenderPalette palette;
  final TextStyle style;
  void text(
    Canvas c,
    String value,
    Offset at, {
    bool right = false,
    double? width,
  }) {
    final p = TextPainter(
      text: TextSpan(
        text: value,
        style: style.copyWith(color: palette.scheme.onSurfaceVariant),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: width ?? double.infinity);
    p.paint(c, at - Offset(right ? p.width : 0, 0));
    p.dispose();
  }

  @override
  void paint(Canvas c, Size size) {
    final labelBand = analysis.kind == AnalysisKind.question ? 40.0 : 22.0;
    // Open plots share the text column edges; only labels need vertical room.
    final r = Rect.fromLTRB(0, 24 + labelBand, size.width, size.height - 36);
    if (r.width < 10 || r.height < 10) return;
    final a = analysis, ref = palette.semantic.forecastReference;
    if (a.kind == AnalysisKind.tendency || a.kind == AnalysisKind.workload) {
      final maxValue = a.kind == AnalysisKind.tendency
          ? 100.0
          : (a.data.map((d) => d.value).reduce(math.max) / 25).ceil() * 25.0;
      final step = r.height / a.data.length;
      text(c, a.unit, Offset(r.left, r.top - labelBand), width: r.width);
      for (final (i, d) in a.data.indexed) {
        final y = r.top + i * step;
        text(c, d.label, Offset(r.left, y), width: r.width * .7);
        text(
          c,
          a.kind == AnalysisKind.tendency
              ? '${d.value.toStringAsFixed(1)}%'
              : d.value.round().toString(),
          Offset(r.right, y),
          right: true,
        );
        c.drawRect(
          Rect.fromLTWH(r.left, y + 19, r.width, 4),
          Paint()..color = palette.edge,
        );
        c.drawRect(
          Rect.fromLTWH(r.left, y + 19, r.width * d.value / maxValue, 4),
          Paint()..color = ref,
        );
      }
      text(c, '0', Offset(r.left, r.bottom + 9));
      text(
        c,
        '${maxValue.round()}${a.kind == AnalysisKind.tendency ? '%' : ''}',
        Offset(r.right, r.bottom + 9),
        right: true,
      );
      return;
    }
    final mass = a.distribution, lo = mass.first.value, hi = mass.last.value;
    final span = hi - lo + 1;
    double x(num value) => r.left + (value - lo + .5) / span * r.width;
    text(c, a.axisLabel, Offset(r.left, r.top - labelBand), width: r.width);
    if (a.kind == AnalysisKind.interval) {
      final mid = r.center.dy;
      c.drawLine(
        Offset(r.left, mid),
        Offset(r.right, mid),
        Paint()..color = palette.edge,
      );
      c.drawRect(
        Rect.fromLTRB(
          x(a.percentile(.1)),
          mid - 7,
          x(a.percentile(.9)),
          mid + 7,
        ),
        Paint()..color = ref.withValues(alpha: .75),
      );
      c.drawRect(
        Rect.fromLTRB(
          x(a.percentile(.25)),
          mid - 7,
          x(a.percentile(.75)),
          mid + 7,
        ),
        Paint()..color = ref,
      );
      text(
        c,
        'p10–p90 · ${a.percentile(.1)}–${a.percentile(.9)}',
        Offset(r.left, mid - 31),
      );
      text(
        c,
        'p25–p75 · ${a.percentile(.25)}–${a.percentile(.75)}',
        Offset(r.left, mid + 14),
      );
    } else {
      final peak = mass.map((v) => v.count).reduce(math.max);
      final step = r.width / span;
      for (final m in mass) {
        final h = m.count / peak * r.height;
        c.drawRect(
          Rect.fromLTWH(
            x(m.value) - step * .4,
            r.bottom - h,
            math.max(.6, step * .8),
            h,
          ),
          Paint()
            ..color = a.forecast.valueMatches(m.value, a.question)
                ? palette.semantic.simulation
                : palette.semantic.chartContext,
        );
      }
      // Integer outcomes: a cover at −2.5 starts at the edge between bins 2
      // and 3; each line is the game's own, and a question without one
      // draws none.
      final threshold = a.bundle.questionLine(a.question);
      final tx = threshold == null ? double.nan : x(threshold);
      if (tx >= r.left && tx <= r.right) {
        c.drawLine(
          Offset(tx, r.top),
          Offset(tx, r.bottom),
          Paint()
            ..color = palette.ink
            ..strokeWidth = 2,
        );
        text(c, switch (a.question) {
          ExplorerQuestion.over => '>${a.bundle.lines.total!.number}',
          ExplorerQuestion.awayWin => '${a.bundle.awayCode} wins',
          ExplorerQuestion.homeWin => '${a.bundle.homeCode} wins',
          _ => '${a.bundle.marginClaim!.$2}+',
        }, Offset((tx + 4).clamp(r.left, r.right - 42), r.top - 18));
      }
    }
    c.drawLine(r.bottomLeft, r.bottomRight, Paint()..color = palette.edge);
    text(c, lo.toString(), Offset(r.left, r.bottom + 6));
    text(c, hi.toString(), Offset(r.right, r.bottom + 6), right: true);
  }

  @override
  bool shouldRepaint(_AnalysisPainter old) =>
      old.analysis != analysis || old.palette != palette || old.style != style;
}
