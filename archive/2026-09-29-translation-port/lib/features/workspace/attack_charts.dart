import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme.dart';
import 'attack_evidence.dart';
import 'passing_sample.dart';
import 'workspace_data.dart';

class AttackLegend extends StatelessWidget {
  const AttackLegend({super.key, required this.evidence});
  final AttackEvidence evidence;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 16,
    runSpacing: 6,
    children: [
      _LegendMark(evidence.team.name, context.qlColors.simulation, false),
      _LegendMark(
        '${evidence.opponent.name} defense',
        context.qlColors.realized,
        true,
      ),
    ],
  );
}

class _LegendMark extends StatelessWidget {
  const _LegendMark(this.label, this.color, this.outline);
  final String label;
  final Color color;
  final bool outline;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 11,
        height: 11,
        margin: const EdgeInsets.only(right: 6),
        decoration: BoxDecoration(
          color: outline ? null : color,
          border: Border.all(color: color, width: 1.5),
        ),
      ),
      Flexible(child: Text(label, style: context.qlText.labelMedium)),
    ],
  );
}

/// Paired sectors have equal angle. r² is proportional to share, so the ink
/// area (not radius) encodes the same quantity for offense and defense.
class RunFan extends StatelessWidget {
  const RunFan({
    super.key,
    required this.evidence,
    required this.onSelect,
    this.selected = 'MID',
  });
  final AttackEvidence evidence;
  final ValueChanged<String> onSelect;
  final String selected;
  double get maximum {
    final samples = [evidence.team.rushing, evidence.team.opponent];
    return samples.whereType<RushingSample>().any(
          (s) => s.lanes.any((v) => s.share(v) > .5),
        )
        ? 1
        : .5;
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      Text('Run', style: context.qlText.titleLarge),
      Text('Carry share / rushes faced', style: context.qlText.labelMedium),
      AttackLegend(evidence: evidence),
      SizedBox(
        height: 148,
        child: LayoutBuilder(
          builder: (context, bounds) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapUp: (event) {
              final center = Offset(bounds.maxWidth / 2, 138);
              final d = event.localPosition - center;
              if (d.dy > 0 ||
                  d.distance < 18 ||
                  d.distance > math.min(bounds.maxWidth / 2 - 8, 126)) {
                return;
              }
              final angle = math.atan2(d.dy, d.dx) + math.pi;
              final index = (angle / math.pi * 7).floor().clamp(0, 6);
              onSelect(runChannels[index]);
            },
            child: ExcludeSemantics(
              child: TweenAnimationBuilder<double>(
                key: ValueKey('${evidence.team.code}:$selected'),
                duration: context.qlMotion,
                curve: Curves.easeOutCubic,
                tween: Tween(begin: .0, end: 1),
                builder: (context, emphasis, _) => CustomPaint(
                  size: Size(bounds.maxWidth, 148),
                  painter: _RunPainter(
                    evidence,
                    selected,
                    maximum,
                    QuantlayRenderPalette.of(context),
                    emphasis,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      Row(
        children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Tooltip(
                message:
                    '${laneName(runChannels[i])}: ${evidence.runFinding(runChannels[i])}',
                excludeFromSemantics: true,
                child: MergeSemantics(
                  child: Semantics(
                    selected: selected == runChannels[i],
                    label:
                        '${laneName(runChannels[i])}. ${evidence.runFinding(runChannels[i])}',
                    child: TextButton(
                      onPressed: () => onSelect(runChannels[i]),
                      style: QuantlayComponentThemes.chartControl(context),
                      child: ExcludeSemantics(child: Text(runAbbreviations[i])),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      Text(
        'Left ← offense perspective → Right',
        style: context.qlText.labelSmall,
        textAlign: TextAlign.center,
      ),
      Text(
        'Area scale · 10 / 25 / ${maximum == 1 ? '100' : '50'}% · paired, not stacked',
        style: context.qlText.labelSmall,
      ),
      Text(
        'Unknown / unpublished: ${_other(evidence.team.rushing)} of ${evidence.team.rushing.n} ${evidence.team.code} rushes${evidence.team.opponent == null ? '' : '; ${_other(evidence.team.opponent!)} of ${evidence.team.opponent!.n} ${evidence.opponent.code} rushes faced'}.',
        style: context.qlText.bodySmall,
      ),
    ],
  );
  int _other(RushingSample sample) => sample.lanes
      .where((v) => !runChannels.contains(v.channel))
      .fold(0, (n, v) => n + v.count);
}

class _RunPainter extends CustomPainter {
  const _RunPainter(
    this.evidence,
    this.selected,
    this.maximum,
    this.palette,
    this.emphasis,
  );
  final AttackEvidence evidence;
  final String selected;
  final double maximum, emphasis;
  final QuantlayRenderPalette palette;
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, 138);
    final radius = math.min(size.width / 2 - 8, 126.0);
    for (final v in [.10, .25, maximum]) {
      final r = math.sqrt(324 + (radius * radius - 324) * v / maximum);
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: r),
        math.pi,
        math.pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .7
          ..color = palette.edge,
      );
    }
    const step = math.pi / 7;
    for (var i = 0; i < 7; i++) {
      final a = math.pi + i * step;
      for (var side = 0; side < 2; side++) {
        final sample = side == 0
            ? evidence.team.rushing
            : evidence.team.opponent;
        final lane = sample?.lane(runChannels[i]);
        if (sample == null || lane == null) continue; // unpublished ≠ zero
        final r = math.sqrt(
          324 + (radius * radius - 324) * sample.share(lane) / maximum,
        );
        final start = a + step * side / 2 + .016, sweep = step / 2 - .032;
        final path = Path()
          ..moveTo(
            center.dx + 18 * math.cos(start),
            center.dy + 18 * math.sin(start),
          )
          ..arcTo(
            Rect.fromCircle(center: center, radius: r),
            start,
            sweep,
            false,
          )
          ..arcTo(
            Rect.fromCircle(center: center, radius: 18),
            start + sweep,
            -sweep,
            false,
          )
          ..close();
        final color = side == 0
            ? palette.semantic.simulation
            : palette.realized;
        canvas.drawPath(
          path,
          Paint()
            ..color = color.withValues(
              alpha: side == 0
                  ? (selected == runChannels[i] ? .4 + .45 * emphasis : .4)
                  : .13,
            ),
        );
        if (side == 1 || selected == runChannels[i]) {
          canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = selected == runChannels[i] ? 1.6 : 1
              ..color = color,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_RunPainter old) =>
      old.evidence != evidence ||
      old.selected != selected ||
      old.palette != palette ||
      old.emphasis != emphasis;
}

/// A true one-to-many flow: every ribbon keeps its count-proportional width
/// across the canvas. Missing air yards get their own destination if present.
class PassFlow extends StatelessWidget {
  const PassFlow({
    super.key,
    required this.evidence,
    required this.onSelect,
    this.selected = 'short',
  });
  final AttackEvidence evidence;
  final ValueChanged<String> onSelect;
  final String selected;
  @override
  Widget build(BuildContext context) {
    final sample = evidence.team.passing;
    if (sample == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Text('Pass', style: context.qlText.titleLarge),
          const Text('No passing-depth receipt is connected.'),
        ],
      );
    }
    final ids = [
      ...passingDepths,
      if (sample.counts['unknown']! > 0) 'unknown',
    ];
    String label(String id) =>
        '${depthName(id)} · ${sample.counts[id]}\n${depthRange(id)} · ${percent(sample.share(id))}';
    return LayoutBuilder(
      builder: (context, bounds) {
        var rowExtent = 48.0;
        for (final id in ids) {
          final text = TextPainter(
            text: TextSpan(text: label(id), style: context.qlText.labelLarge),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
          )..layout(maxWidth: math.max(24, bounds.maxWidth * 4 / 7 - 32));
          rowExtent = math.max(rowExtent, text.height + 24);
          text.dispose();
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Text('Pass', style: context.qlText.titleLarge),
            Text(
              '${sample.n} targeted throws → air yards',
              style: context.qlText.labelMedium,
            ),
            SizedBox(
              height: ids.length * rowExtent,
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: LayoutBuilder(
                      builder: (context, bounds) => GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        excludeFromSemantics: true,
                        onTapUp: (event) {
                          for (final band in _passBands(
                            sample,
                            ids,
                            Size(bounds.maxWidth, bounds.maxHeight),
                          )) {
                            if (band.path.contains(event.localPosition)) {
                              onSelect(band.id);
                              break;
                            }
                          }
                        },
                        child: ExcludeSemantics(
                          child: CustomPaint(
                            size: Size(bounds.maxWidth, bounds.maxHeight),
                            painter: _PassPainter(
                              sample,
                              ids,
                              selected,
                              QuantlayRenderPalette.of(context),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 4,
                    child: Column(
                      children: [
                        for (final id in ids)
                          SizedBox(
                            height: rowExtent,
                            child: Semantics(
                              selected: selected == id,
                              child: TextButton(
                                onPressed: () => onSelect(id),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    label(id),
                                    style: context.qlText.labelLarge,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Text(
              'Ribbon width = targets · ${sample.counts['unknown']} unknown depth',
              style: context.qlText.labelSmall,
            ),
            Text(
              '${sample.unassigned} unassigned throws, ${sample.sacks} sacks and ${sample.scrambles} scrambles sit outside these ${sample.n} targets.',
              style: context.qlText.bodySmall,
            ),
          ],
        );
      },
    );
  }
}

List<({String id, Path path, double end, double height})> _passBands(
  PassingSample sample,
  List<String> ids,
  Size size,
) {
  final maxShare = ids.map(sample.share).reduce(math.max);
  final rowExtent = size.height / ids.length;
  final unit = (rowExtent - 6) / (maxShare * sample.n);
  var y = (size.height - sample.n * unit) / 2;
  return [
    for (var i = 0; i < ids.length; i++)
      (() {
        final id = ids[i], h = sample.counts[id]! * unit;
        final end = rowExtent * i + (rowExtent - h) / 2, w = size.width - 8;
        final path = Path()
          ..moveTo(8, y)
          ..cubicTo(w * .55, y, w * .45, end, w, end)
          ..lineTo(w, end + h)
          ..cubicTo(w * .45, end + h, w * .55, y + h, 8, y + h)
          ..close();
        y += h;
        return (id: id, path: path, end: end, height: h);
      })(),
  ];
}

class _PassPainter extends CustomPainter {
  const _PassPainter(this.sample, this.ids, this.selected, this.palette);
  final PassingSample sample;
  final List<String> ids;
  final String selected;
  final QuantlayRenderPalette palette;
  @override
  void paint(Canvas canvas, Size size) {
    for (final band in _passBands(sample, ids, size)) {
      final id = band.id, path = band.path;
      final w = size.width - 8, end = band.end, h = band.height;
      canvas.drawPath(
        path,
        Paint()
          ..color = palette.semantic.simulation.withValues(
            alpha: id == selected ? .88 : .3,
          ),
      );
      canvas.drawLine(
        Offset(w, end),
        Offset(w, end + h),
        Paint()
          ..strokeWidth = 3
          ..color = palette.semantic.simulation,
      );
    }
  }

  @override
  bool shouldRepaint(_PassPainter old) =>
      old.sample != sample ||
      old.selected != selected ||
      old.palette != palette;
}

/// Published quantile intervals, rather than an invented continuous density.
class RunGainComparison extends StatelessWidget {
  const RunGainComparison({
    super.key,
    required this.evidence,
    required this.channel,
  });
  final AttackEvidence evidence;
  final String channel;
  @override
  Widget build(BuildContext context) {
    final a = evidence.team.rushing.lane(channel),
        b = evidence.team.opponent?.lane(channel);
    final quantiles = [
      a?.quantiles,
      b?.quantiles,
    ].whereType<List<double>>().expand((v) => v).toList();
    if (quantiles.isEmpty) {
      return const Text('Gain intervals are not published for this lane.');
    }
    final lo = math.min(0.0, quantiles.reduce(math.min)),
        hi = math.max(1.0, quantiles.reduce(math.max));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Text(
          '${laneName(channel)} · gain in yards',
          style: context.qlText.titleMedium,
        ),
        for (final (label, lane, color) in [
          (evidence.team.name, a, context.qlColors.simulation),
          ('${evidence.opponent.name} allowed', b, context.qlColors.realized),
        ]) ...[
          Text(
            '$label · median ${lane?.median == null ? 'unpublished' : yards(lane!.median!)}',
            style: context.qlText.bodyMedium,
          ),
          if (lane?.quantiles != null)
            SizedBox(
              height: 22,
              child: CustomPaint(
                painter: _IntervalPainter(
                  lane!.quantiles!,
                  lo,
                  hi,
                  color,
                  context.qlScheme.outlineVariant,
                ),
              ),
            ),
        ],
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(yards(lo), style: context.qlText.labelMedium),
            Text(yards(hi), style: context.qlText.labelMedium),
          ],
        ),
        Text(
          'Same yards axis · line p10–p90 · band p25–p75 · dot median',
          style: context.qlText.labelSmall,
        ),
        Text(
          'Usage and gain answer different questions. Neither is a matchup adjustment.',
          style: context.qlText.bodySmall,
        ),
      ],
    );
  }
}

class _IntervalPainter extends CustomPainter {
  const _IntervalPainter(this.q, this.lo, this.hi, this.color, this.edge);
  final List<double> q;
  final double lo, hi;
  final Color color, edge;
  @override
  void paint(Canvas canvas, Size size) {
    double x(double v) => 4 + (size.width - 8) * (v - lo) / (hi - lo);
    canvas.drawLine(
      Offset(4, 11),
      Offset(size.width - 4, 11),
      Paint()..color = edge,
    );
    canvas.drawLine(
      Offset(x(q[0]), 11),
      Offset(x(q[4]), 11),
      Paint()
        ..color = color
        ..strokeWidth = 1.5,
    );
    canvas.drawLine(
      Offset(x(q[1]), 11),
      Offset(x(q[3]), 11),
      Paint()
        ..color = color.withValues(alpha: .4)
        ..strokeWidth = 10,
    );
    canvas.drawCircle(Offset(x(q[2]), 11), 4, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_IntervalPainter old) =>
      old.q != q ||
      old.lo != lo ||
      old.hi != hi ||
      old.color != color ||
      old.edge != edge;
}
