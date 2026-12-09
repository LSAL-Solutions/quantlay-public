import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';

import '../../theme.dart';
import 'path_window.dart';
import 'recorded_path_population.dart';

/// The hit geometry is shared with the recorded path fan, including its axis
/// inset. Only saved checkpoints can own a window; pointer pixels never do.
class PathWindowLayer extends StatefulWidget {
  const PathWindowLayer({
    super.key,
    required this.child,
    required this.domain,
    required this.windows,
    required this.onChanged,
    required this.enabled,
  });
  final Widget child;
  final (double, double) domain;
  final List<PathWindow> windows;
  final ValueChanged<List<PathWindow>> onChanged;
  final bool enabled;
  @override
  State<PathWindowLayer> createState() => _PathWindowLayerState();
}

class _PathWindowLayerState extends State<PathWindowLayer> {
  PathWindow? draft;
  int? replacing;
  int start = 0;
  bool? lowHandle;
  double x(int checkpoint, Size size) =>
      QuantlayChartTheme.axisInset +
      (recordedStations[checkpoint + 1] + 11.6) /
          23.2 *
          (size.width - QuantlayChartTheme.axisInset);
  double y(int value, Size size) =>
      (widget.domain.$2 - value) /
      (widget.domain.$2 - widget.domain.$1) *
      size.height;
  int value(Offset p, Size size) =>
      (widget.domain.$2 -
              p.dy.clamp(0, size.height) /
                  size.height *
                  (widget.domain.$2 - widget.domain.$1))
          .round();
  int checkpoint(Offset p, Size size) => [0, 1, 2, 3, 4].reduce(
    (a, b) => (x(a, size) - p.dx).abs() <= (x(b, size) - p.dx).abs() ? a : b,
  );
  void begin(Offset p, Size size) {
    replacing = null;
    lowHandle = null;
    for (final (i, w) in widget.windows.indexed) {
      if ((p.dx - x(w.checkpoint, size)).abs() > 24) continue;
      if ((p.dy - y(w.low, size)).abs() < 24 ||
          (p.dy - y(w.high, size)).abs() < 24) {
        replacing = i;
        lowHandle =
            (p.dy - y(w.low, size)).abs() < (p.dy - y(w.high, size)).abs();
        draft = w;
        break;
      }
    }
    if (replacing == null && widget.windows.length >= PathWindow.limit) return;
    start = value(p, size);
    setState(() {
      draft ??= PathWindow(
        checkpoint: checkpoint(p, size),
        low: start,
        high: start,
      );
    });
  }

  void move(Offset p, Size size) {
    if (draft == null) return;
    final v = value(p, size);
    setState(() {
      draft = PathWindow(
        checkpoint: checkpoint(p, size),
        low: lowHandle == false
            ? draft!.low
            : lowHandle == true
            ? math.min(v, draft!.high)
            : math.min(start, v),
        high: lowHandle == true
            ? draft!.high
            : lowHandle == false
            ? math.max(v, draft!.low)
            : math.max(start, v),
      );
    });
  }

  void end() {
    if (draft == null) return;
    final next = [...widget.windows];
    if (replacing == null) {
      next.add(draft!);
    } else {
      next[replacing!] = draft!;
    }
    widget.onChanged(next);
    setState(() {
      draft = null;
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = Size(box.maxWidth, box.maxHeight);
      final windows = [...widget.windows];
      if (draft != null) {
        if (replacing == null) {
          windows.add(draft!);
        } else {
          windows[replacing!] = draft!;
        }
      }
      return MediaQuery(
        data: MediaQuery.of(context).copyWith(
          // A mouse brush must be able to select a small score interval. Touch
          // uses the normal slop until the reader explicitly enables dragging.
          gestureSettings: widget.enabled
              ? const DeviceGestureSettings(touchSlop: 4)
              : MediaQuery.of(context).gestureSettings,
        ),
        child: GestureDetector(
          dragStartBehavior: DragStartBehavior.down,
          key: const ValueKey('fan-brush-target'),
          behavior: HitTestBehavior.translucent,
          onPanStart: widget.enabled
              ? (d) => begin(d.localPosition, size)
              : null,
          onPanUpdate: widget.enabled
              ? (d) => move(d.localPosition, size)
              : null,
          onPanEnd: widget.enabled ? (_) => end() : null,
          onPanCancel: () => setState(() {
            draft = null;
          }),
          child: Stack(
            fit: StackFit.expand,
            children: [
              widget.child,
              IgnorePointer(
                child: CustomPaint(
                  painter: _WindowsPainter(
                    windows,
                    [for (var i = 0; i < 5; i++) x(i, size)],
                    widget.domain,
                    QuantlayChartTheme.of(context).accent,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _WindowsPainter extends CustomPainter {
  _WindowsPainter(this.windows, this.xs, this.domain, this.color);
  final List<PathWindow> windows;
  final List<double> xs;
  final (double, double) domain;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    double y(int value) =>
        (domain.$2 - value) / (domain.$2 - domain.$1) * size.height;
    for (final w in windows) {
      final x = xs[w.checkpoint];
      final top = y(w.high), bottom = y(w.low);
      final rect = Rect.fromLTRB(
        x - 16,
        top - (top == bottom ? 2 : 0),
        x + 16,
        bottom + (top == bottom ? 2 : 0),
      );
      canvas.drawRect(rect, Paint()..color = color.withValues(alpha: .18));
      canvas.drawRect(
        rect,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      for (final at in [top, bottom]) {
        canvas.drawLine(
          Offset(x - 20, at),
          Offset(x + 20, at),
          Paint()
            ..color = color
            ..strokeWidth = 3,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_WindowsPainter old) => true;
}

/// Keyboard/touch equivalent of dragging, with literal score-point bounds.
Future<PathWindow?> editPathWindow(
  BuildContext context,
  (double, double) domain, [
  PathWindow? initial,
]) async {
  var station = initial?.checkpoint ?? 1;
  final low = TextEditingController(text: '${initial?.low ?? 2}');
  final high = TextEditingController(text: '${initial?.high ?? 12}');
  String? error;
  final result = await showDialog<PathWindow>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: const Text('Select a checkpoint range'),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              Text(
                'Home ahead is positive. Away ahead is negative. Bounds include both scores.',
                style: context.qlType.body,
              ),
              DropdownButtonFormField<int>(
                initialValue: station,
                decoration: const InputDecoration(labelText: 'Checkpoint'),
                items: [
                  for (var i = 0; i < PathWindow.labels.length; i++)
                    DropdownMenuItem(
                      value: i,
                      child: Text(PathWindow.labels[i]),
                    ),
                ],
                onChanged: (i) {
                  station = i!;
                },
              ),
              TextField(
                controller: low,
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                ),
                decoration: const InputDecoration(labelText: 'Lowest margin'),
              ),
              TextField(
                controller: high,
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                ),
                decoration: const InputDecoration(labelText: 'Highest margin'),
              ),
              if (error != null) Text(error!, style: context.qlType.caption),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final a = int.tryParse(low.text), b = int.tryParse(high.text);
              if (a == null ||
                  b == null ||
                  a > b ||
                  a < domain.$1 ||
                  b > domain.$2) {
                update(() {
                  error =
                      'Use whole points from ${domain.$1.round()} to ${domain.$2.round()}, lowest first.';
                });
                return;
              }
              Navigator.pop(
                context,
                PathWindow(checkpoint: station, low: a, high: b),
              );
            },
            child: const Text('Apply range'),
          ),
        ],
      ),
    ),
  );
  // Route exit animation may still hold the text fields for a frame.
  Future<void>.delayed(const Duration(milliseconds: 400), () {
    low.dispose();
    high.dispose();
  });
  return result;
}
