import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../theme.dart';

/// Two things counted together over the sims (the Desk's
/// `population_heatmap`, owner 2026-09-30, in the site's own theme): a grid
/// whose cells darken from the surface to the primary as more sims land in
/// them, the bins' edges as whole-number ticks on both axes and the fields'
/// names as the axis titles. A tap (or a pointer over a cell) reads it out:
/// "212 of 8,192 sims: home points 21–24, away points 17–20". Phone width
/// first: the cells share the width and never scroll.
class HeatGrid extends StatefulWidget {
  const HeatGrid({
    super.key,
    required this.xLabel,
    required this.yLabel,
    required this.edgesX,
    required this.edgesY,
    required this.counts,
    this.support,
  });

  /// The gateway's `HeatGrid` part: `x`, `y`, `edges_x`, `edges_y`,
  /// `counts[y][x]` and `support`. Null when the part cannot be drawn.
  static HeatGrid? fromProps(Map<String, Object?> props, {Key? key}) {
    List<double> edges(Object? v) => [
      for (final e in (v as List?) ?? const [])
        if (e is num) e.toDouble(),
    ];
    final counts = [
      for (final row in (props['counts'] as List?) ?? const [])
        if (row is List) [for (final c in row) c is num ? c.toInt() : 0],
    ];
    final ex = edges(props['edges_x']), ey = edges(props['edges_y']);
    if (counts.isEmpty || ex.length < 2 || ey.length < 2) return null;
    return HeatGrid(
      key: key,
      xLabel: '${props['x'] ?? 'x'}',
      yLabel: '${props['y'] ?? 'y'}',
      edgesX: ex,
      edgesY: ey,
      counts: counts,
      support: props['support'] is num
          ? (props['support'] as num).toInt()
          : null,
    );
  }

  final String xLabel, yLabel;
  final List<double> edgesX, edgesY;

  /// Rows by y bin (lowest first), columns by x bin.
  final List<List<int>> counts;

  /// How many sims were counted; the counts' sum when not given.
  final int? support;

  @override
  State<HeatGrid> createState() => _HeatGridState();
}

String _field(String name) => name.replaceAll('_', ' ').trim();

String _edge(double e) => (e - e.roundToDouble()).abs() < 1e-6
    ? '${e.round()}'
    : e.toStringAsFixed(1);

String _grouped(int n) =>
    n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

class _HeatGridState extends State<HeatGrid> {
  (int, int)? picked;

  int get columns => math.min(
    widget.edgesX.length - 1,
    widget.counts.fold(0, (m, r) => math.max(m, r.length)),
  );
  int get rows => math.min(widget.edgesY.length - 1, widget.counts.length);

  int count(int x, int y) =>
      y < widget.counts.length && x < widget.counts[y].length
      ? widget.counts[y][x]
      : 0;

  String readout(int x, int y) {
    final total =
        widget.support ??
        widget.counts.fold<int>(0, (s, r) => s + r.fold(0, (a, b) => a + b));
    return '${_grouped(count(x, y))} of ${_grouped(total)} sims: '
        '${_field(widget.xLabel)} ${_edge(widget.edgesX[x])}–${_edge(widget.edgesX[x + 1])}, '
        '${_field(widget.yLabel)} ${_edge(widget.edgesY[y])}–${_edge(widget.edgesY[y + 1])}';
  }

  /// The busiest cell, for the summary a screen reader hears first.
  (int, int)? get busiest {
    (int, int)? best;
    var most = -1;
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < columns; x++) {
        if (count(x, y) > most) {
          most = count(x, y);
          best = (x, y);
        }
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme, type = context.qlType;
    final nx = columns, ny = rows;
    if (nx < 1 || ny < 1) return const SizedBox.shrink();
    final most = [
      for (var y = 0; y < ny; y++)
        for (var x = 0; x < nx; x++) count(x, y),
    ].fold(0, math.max);
    const axis = 36.0, ticks = 18.0;
    final tick = type.dataCompact.copyWith(
      fontSize: 10,
      color: scheme.onSurfaceVariant,
    );
    final top = busiest;
    return Semantics(
      container: true,
      label:
          'Heat grid of ${_field(widget.yLabel)} by ${_field(widget.xLabel)}'
          '${top == null ? '' : '. Most sims: ${readout(top.$1, top.$2)}'}',
      child: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth.isFinite ? box.maxWidth : 360.0;
          final plotWidth = math.max(0.0, width - axis);
          final cell = plotWidth / nx;
          final cellHeight = cell.clamp(10.0, 26.0);
          final plotHeight = cellHeight * ny;
          (int, int)? at(Offset p) {
            final x = (p.dx / cell).floor(),
                y = ny - 1 - (p.dy / cellHeight).floor();
            return x >= 0 && x < nx && y >= 0 && y < ny ? (x, y) : null;
          }

          // At most six ticks an axis, so their numbers never collide.
          List<int> every(int n) {
            final step = math.max(1, (n / 6).ceil());
            return [for (var i = 0; i <= n; i += step) i];
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: plotHeight,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: axis,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned(
                            left: 0,
                            top: 0,
                            bottom: 0,
                            width: 14,
                            child: RotatedBox(
                              quarterTurns: 3,
                              child: Center(
                                child: Text(
                                  _field(widget.yLabel),
                                  style: type.metadata,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ),
                          for (final i in every(ny))
                            Positioned(
                              right: 4,
                              top: plotHeight - i * cellHeight - 6,
                              child: Text(_edge(widget.edgesY[i]), style: tick),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: MouseRegion(
                        onHover: (e) {
                          final hit = at(e.localPosition);
                          if (hit != picked) setState(() => picked = hit);
                        },
                        child: GestureDetector(
                          onTapDown: (e) =>
                              setState(() => picked = at(e.localPosition)),
                          child: CustomPaint(
                            painter: _Cells(
                              counts: widget.counts,
                              nx: nx,
                              ny: ny,
                              most: most,
                              low: scheme.surfaceContainerHigh,
                              high: scheme.primary,
                              edge: scheme.surface,
                              ring: scheme.onSurface,
                              picked: picked,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: ticks,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (final i in every(nx))
                      Positioned(
                        left:
                            axis +
                            i * cell -
                            (i == nx
                                ? 16
                                : i == 0
                                ? 0
                                : 8),
                        top: 3,
                        child: Text(_edge(widget.edgesX[i]), style: tick),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: axis),
                child: Text(
                  _field(widget.xLabel),
                  style: type.metadata,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: Text(
                  picked == null
                      ? 'Tap a cell to read it.'
                      : readout(picked!.$1, picked!.$2),
                  style: picked == null ? type.caption : type.body,
                ),
              ),
              const SizedBox(height: 6),
              ExcludeSemantics(
                child: Row(
                  children: [
                    SizedBox(
                      width: 56,
                      height: 8,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(
                            context.qlShapes.xs,
                          ),
                          gradient: LinearGradient(
                            colors: [
                              scheme.surfaceContainerHigh,
                              scheme.primary,
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('darker = more sims', style: type.caption),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Cells extends CustomPainter {
  _Cells({
    required this.counts,
    required this.nx,
    required this.ny,
    required this.most,
    required this.low,
    required this.high,
    required this.edge,
    required this.ring,
    required this.picked,
  });
  final List<List<int>> counts;
  final int nx, ny, most;
  final Color low, high, edge, ring;
  final (int, int)? picked;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width / nx, h = size.height / ny;
    final fill = Paint();
    final gap = Paint()
      ..color = edge
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var y = 0; y < ny; y++) {
      for (var x = 0; x < nx; x++) {
        final c = y < counts.length && x < counts[y].length ? counts[y][x] : 0;
        // A square root spreads the light cells apart from the empty ones.
        final t = most == 0 ? 0.0 : math.sqrt(c / most);
        fill.color = Color.lerp(low, high, t)!;
        // The lowest y sits at the bottom, as on any chart.
        final r = Rect.fromLTWH(x * w, (ny - 1 - y) * h, w, h);
        canvas
          ..drawRect(r, fill)
          ..drawRect(r, gap);
      }
    }
    final p = picked;
    if (p != null) {
      canvas.drawRect(
        Rect.fromLTWH(p.$1 * w, (ny - 1 - p.$2) * h, w, h).deflate(1),
        Paint()
          ..color = ring
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_Cells old) =>
      old.counts != counts ||
      old.picked != picked ||
      old.most != most ||
      old.low != low ||
      old.high != high;
}
