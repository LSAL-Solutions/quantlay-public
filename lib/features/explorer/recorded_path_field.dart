import 'dart:ui' show PointerDeviceKind;
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme.dart';
import 'explorer_bundle.dart';
import 'recorded_path_population.dart';

/// A count and a recorded checkpoint are the only targets over a path field.
/// Canvas and WebGL both use this interaction layer.
class RecordedPathField extends StatefulWidget {
  const RecordedPathField({
    super.key,
    required this.lanes,
    required this.bundle,
    required this.child,
    required this.onOpen,
    this.matching,
    this.onHover,
    this.complete = true,
    this.detailFor,
  });
  final List<RecordedPathLane> lanes;
  final GameIdentity bundle;
  final Widget child;
  final Set<int>? matching;
  final ValueChanged<RecordedPathProbe> onOpen;
  final ValueChanged<RecordedPathProbe?>? onHover;
  final bool complete;
  final String Function(RecordedPathProbe)? detailFor;
  @override
  State<RecordedPathField> createState() => _RecordedPathFieldState();
}

class _RecordedPathFieldState extends State<RecordedPathField> {
  RecordedPathProbe? probe;
  Offset? pointer;
  RecordedPathProbe? lookup(Offset p) {
    // The final line belongs to both lanes in a mirrored field. Combine the
    // actual recorded buckets there, without counting any path twice.
    final hits = widget.lanes
        .map((l) => l.probe(p, widget.matching))
        .nonNulls
        .toList();
    if (hits.isEmpty) return null;
    hits.sort(
      (a, b) => (a.point.dx - p.dx).abs().compareTo((b.point.dx - p.dx).abs()),
    );
    final hit = hits.first;
    hits.removeWhere((h) => h.station != hit.station || h.value != hit.value);
    if (hits.length == 1) return hit;
    return RecordedPathProbe(
      station: hit.station,
      value: hit.value,
      point: hit.point,
      recorded: hits.expand((h) => h.recorded).toSet().toList(),
      matching: hits.expand((h) => h.matching).toSet().toList(),
    );
  }

  void inspect(Offset? position) {
    final next = position == null ? null : lookup(position);
    setState(() {
      pointer = position;
      probe = next;
    });
    widget.onHover?.call(widget.complete ? next : null);
  }

  @override
  void didUpdateWidget(covariant RecordedPathField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bundle.snapshotKey != widget.bundle.snapshotKey) {
      pointer = null;
      probe = null;
    } else if (pointer != null) {
      probe = lookup(pointer!);
    }
  }

  String title(RecordedPathProbe p) {
    final metric = widget.lanes.first.population.metric;
    final value = metric == ExplorerMetric.total
        ? '${p.value} total points'
        : p.value == 0
        ? 'Tie'
        : '${p.value > 0 ? widget.bundle.homeCode : widget.bundle.awayCode} +${p.value.abs()}';
    return '$value · ${p.checkpoint}';
  }

  String detail(RecordedPathProbe p) =>
      widget.detailFor?.call(p) ??
      (!widget.complete
          ? 'Loading the complete saved population…'
          : p.count > 0
          ? '${grouped(p.count)} ${p.count == 1 ? 'game' : 'games'} · open one'
          : p.recorded.isEmpty
          ? 'No games landed here'
          : 'No matching games landed here');

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final p = probe;
      final labelWidth = math.min(250.0, box.maxWidth - 8);
      final chart = QuantlayChartTheme.of(context);
      return MouseRegion(
        cursor: widget.complete && p?.ordinal != null
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onHover: (event) => inspect(event.localPosition),
        onExit: (_) => inspect(null),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (event) {
            // A pointer has already revealed what it is over; a finger has
            // not. Its first tap reveals, and a second on the same games
            // opens one: nothing here is reachable only by hovering.
            final revealed = probe;
            inspect(event.localPosition);
            final next = probe;
            final again =
                revealed != null &&
                next != null &&
                revealed.station == next.station &&
                revealed.value == next.value;
            if (widget.complete &&
                next?.ordinal != null &&
                (event.kind == PointerDeviceKind.mouse || again)) {
              widget.onOpen(next!);
            }
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              IgnorePointer(
                child: CustomPaint(
                  painter: RecordedBoundaryPainter(
                    widget.lanes,
                    chart.context.withValues(alpha: .5),
                    context.qlColors.attention,
                  ),
                ),
              ),
              IgnorePointer(child: widget.child),
              if (p != null) ...[
                if (widget.complete && p.ordinal != null)
                  Positioned(
                    left: p.point.dx - 3,
                    top: p.point.dy - 3,
                    child: IgnorePointer(
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: p.thin
                              ? context.qlColors.attention
                              : chart.accent,
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  left: ((pointer?.dx ?? p.point.dx) + 12).clamp(
                    4.0,
                    math.max(4.0, box.maxWidth - labelWidth - 4),
                  ),
                  top: ((pointer?.dy ?? p.point.dy) - 78).clamp(
                    4.0,
                    math.max(4.0, box.maxHeight - 76),
                  ),
                  width: labelWidth,
                  child: IgnorePointer(
                    child: Semantics(
                      liveRegion: true,
                      child: Container(
                        key: const ValueKey('recorded-path-readout'),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          // On the well's tone over the chart, never outlined.
                          color: QuantlaySurfaces.of(context).well,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(title(p), style: context.qlType.metadata),
                            const SizedBox(height: 4),
                            Text(
                              detail(p),
                              style: context.qlType.caption.copyWith(
                                color: p.thin && p.count > 0
                                    ? context.qlColors.attention
                                    : context.qlScheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

class RecordedBoundaryPainter extends CustomPainter {
  const RecordedBoundaryPainter(this.lanes, this.edge, this.thin);
  final List<RecordedPathLane> lanes;
  final Color edge, thin;
  @override
  void paint(Canvas canvas, Size size) {
    for (final lane in lanes) {
      if (lane.population.paths.isEmpty) continue;
      final hull = lane.hull;
      canvas.save();
      canvas.clipPath(hull);
      canvas.drawPath(hull, Paint()..color = edge.withValues(alpha: .045));
      for (var station = 1; station < 6; station++) {
        final x = lane.x(station), before = lane.x(station - 1);
        final after = station < 5 ? lane.x(station + 1) : x;
        final a = (before + x) / 2, b = (after + x) / 2;
        for (final entry in lane.population.tallies[station].entries) {
          if (entry.value >= 10) continue;
          final band = Rect.fromLTRB(
            math.min(a, b),
            lane.y(entry.key + .5),
            math.max(a, b),
            lane.y(entry.key - .5),
          );
          canvas.save();
          canvas.clipRect(band);
          final pen = Paint()
            ..color = thin.withValues(alpha: .28)
            ..strokeWidth = .7;
          for (var x = band.left - band.height; x < band.right; x += 6) {
            canvas.drawLine(
              Offset(x, band.bottom),
              Offset(x + band.height, band.top),
              pen,
            );
          }
          canvas.restore();
        }
        final guide = Paint()
          ..color = edge.withValues(alpha: .25)
          ..strokeWidth = .8;
        for (var y = lane.rect.top; y < lane.rect.bottom; y += 8) {
          canvas.drawLine(
            Offset(x, y),
            Offset(x, math.min(y + 3, lane.rect.bottom)),
            guide,
          );
        }
      }
      canvas.restore();
      for (final metric in hull.computeMetrics()) {
        for (var d = 0.0; d < metric.length; d += 7) {
          canvas.drawPath(
            metric.extractPath(d, math.min(d + 3, metric.length)),
            Paint()
              ..color = edge
              ..style = PaintingStyle.stroke
              ..strokeWidth = .8,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant RecordedBoundaryPainter old) =>
      old.lanes != lanes || old.edge != edge || old.thin != thin;
}
