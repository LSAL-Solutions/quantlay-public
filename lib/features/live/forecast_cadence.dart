import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import 'forecast_run.dart';

/// Only published run and refresh times become marks. The client never draws
/// an invented run between receipts or extrapolates its own schedule.
class ForecastCadence extends StatelessWidget {
  const ForecastCadence({super.key, required this.run});
  final ForecastRun run;
  @override
  Widget build(BuildContext context) {
    final all = [...run.ticks]..sort((a, b) => a.at.compareTo(b.at));
    final ticks = all.skip((all.length - 16).clamp(0, all.length)).toList();
    if (ticks.isEmpty) return const SizedBox.shrink();
    final next = run.phase == ForecastRunPhase.live ? null : run.nextAt;
    final style = context.qlType.metadata;
    final scale = MediaQuery.textScalerOf(context);
    final labelHeight = scale.scale(style.fontSize!) * style.height!;
    return Tooltip(
      message: 'Tall marks are saved model runs. Short marks are input refreshes. The dot marks the next scheduled run.',
      child: Semantics(
        label:
            '${ticks.where((t) => t.kind == ForecastTickKind.run).length} saved runs and ${ticks.where((t) => t.kind == ForecastTickKind.input).length} input refreshes shown${next == null ? '' : '. Next run at ${next.toIso8601String().substring(11, 16)} UTC'}.',
        child: QColumn(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          gap: QSpace.hair,
          children: [
            ExcludeSemantics(
              child: SizedBox(
                height: labelHeight + 24,
                child: CustomPaint(
                  painter: _CadencePainter(
                    ticks: ticks,
                    next: next,
                    rule: context.qlScheme.outlineVariant,
                    ink: context.qlScheme.onSurfaceVariant,
                    accent: context.qlScheme.error,
                    textStyle: style,
                    scale: scale,
                  ),
                ),
              ),
            ),
            Text(
              run.cadence ?? 'Saved runs · input refreshes',
              style: context.qlType.caption,
            ),
          ],
        ),
      ),
    );
  }
}

class _CadencePainter extends CustomPainter {
  const _CadencePainter({
    required this.ticks,
    required this.next,
    required this.rule,
    required this.ink,
    required this.accent,
    required this.textStyle,
    required this.scale,
  });
  final List<ForecastCadenceTick> ticks;
  final DateTime? next;
  final Color rule, ink, accent;
  final TextStyle textStyle;
  final TextScaler scale;
  @override
  void paint(Canvas canvas, Size size) {
    final dates = [
      ...ticks.map((t) => t.at.millisecondsSinceEpoch),
      if (next != null) next!.millisecondsSinceEpoch,
    ]..sort();
    final start = dates.first, span = math.max(1, dates.last - start);
    double x(DateTime at) =>
        8 +
        (at.millisecondsSinceEpoch - start) /
            span *
            math.max(0, size.width - 32);
    final y = size.height - 4;
    final paint = Paint()
      ..color = rule
      ..strokeWidth = 1;
    canvas.drawLine(Offset(8, y), Offset(size.width - 8, y), paint);
    for (final tick in ticks) {
      final position = x(tick.at);
      paint.color = ink.withValues(
        alpha: tick.kind == ForecastTickKind.run ? .75 : .35,
      );
      canvas.drawLine(
        Offset(position, y),
        Offset(position, y - (tick.kind == ForecastTickKind.run ? 14 : 7)),
        paint,
      );
    }
    if (next != null) {
      final position = x(next!);
      paint.color = accent;
      canvas.drawLine(Offset(position, y), Offset(position, y - 15), paint);
      canvas.drawCircle(Offset(position, y), 2.5, paint);
      final label = TextPainter(
        text: TextSpan(
          text: 'Next',
          style: textStyle.copyWith(color: accent),
        ),
        textDirection: TextDirection.ltr,
        textScaler: scale,
      )..layout();
      label.paint(
        canvas,
        Offset(
          (position - label.width / 2).clamp(
            0,
            math.max(0, size.width - label.width),
          ),
          0,
        ),
      );
      label.dispose();
    }
  }

  @override
  bool shouldRepaint(_CadencePainter old) =>
      old.ticks != ticks ||
      old.next != next ||
      old.rule != rule ||
      old.ink != ink ||
      old.accent != accent ||
      old.textStyle != textStyle ||
      old.scale != scale;
}
