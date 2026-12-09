import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../model/navigation_destinations.dart';
import '../theme.dart';
import 'navigation_shapes.dart';

/// The product's progress indicator: a coral arc travelling all the way around
/// a muted track, with the five destination silhouettes cycling at its centre.
///
/// The mark is the same shape vocabulary the navigation uses, so a load reads
/// as this product arriving rather than as a stock spinner. Pass [value] for a
/// determinate ring; leave it null while the work has no measurable progress.
///
/// Reduced motion holds the ring and the mark still: a determinate ring shows
/// its value, and an indeterminate one shows a full quiet track.
class QuantlayProgress extends StatefulWidget {
  const QuantlayProgress({
    super.key,
    this.value,
    this.extent = 96,
    this.label = 'Loading',
  });

  /// 0..1 when known, null while indeterminate.
  final double? value;

  /// The ring's diameter.
  final double extent;

  /// What is loading, for assistive technology.
  final String label;

  /// One turn of the arc.
  static const sweepPeriod = Duration(milliseconds: 1400);

  /// One pass through all five silhouettes.
  static const markPeriod = Duration(milliseconds: 3000);

  /// Below this diameter the ring is shown without the mark.
  static const markThreshold = 48.0;

  @override
  State<QuantlayProgress> createState() => _QuantlayProgressState();
}

class _QuantlayProgressState extends State<QuantlayProgress>
    with TickerProviderStateMixin {
  late final sweep = AnimationController(
    vsync: this,
    duration: QuantlayProgress.sweepPeriod,
  );
  late final mark = AnimationController(
    vsync: this,
    duration: QuantlayProgress.markPeriod,
  );

  @override
  void dispose() {
    sweep.dispose();
    mark.dispose();
    super.dispose();
  }

  void _sync() {
    final still = MediaQuery.disableAnimationsOf(context);
    for (final controller in [sweep, mark]) {
      if (still || (widget.value != null && controller == sweep)) {
        controller.stop();
      } else if (!controller.isAnimating) {
        controller.repeat();
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(QuantlayProgress old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme;
    final accent = context.qlNav;
    final still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      container: true,
      label: widget.label,
      value: widget.value == null
          ? null
          : '${(widget.value!.clamp(0, 1) * 100).round()}%',
      child: SizedBox.square(
        dimension: widget.extent,
        child: Stack(
          alignment: Alignment.center,
          children: [
            AnimatedBuilder(
              animation: sweep,
              builder: (context, child) => CustomPaint(
                size: Size.square(widget.extent),
                painter: _Ring(
                  turn: sweep.value,
                  value: widget.value,
                  still: still,
                  track: scheme.outlineVariant,
                  arc: accent.selectedFill,
                  stroke: math.max(2, widget.extent * .045),
                ),
              ),
            ),
            if (widget.extent >= QuantlayProgress.markThreshold)
              AnimatedBuilder(
                animation: mark,
                builder: (context, child) => _Mark(
                  phase: still ? 0 : mark.value * 5,
                  extent: widget.extent,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The arc and its track. The arc grows and shrinks as it travels, so an
/// indeterminate ring reads as motion rather than as a fixed dash.
class _Ring extends CustomPainter {
  const _Ring({
    required this.turn,
    required this.value,
    required this.still,
    required this.track,
    required this.arc,
    required this.stroke,
  });
  final double turn, stroke;
  final double? value;
  final bool still;
  final Color track, arc;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(rect.center, rect.width / 2, line..color = track);
    final progress = value?.clamp(0.0, 1.0);
    if (progress != null) {
      if (progress == 0) return;
      canvas.drawArc(
        rect,
        -math.pi / 2,
        progress * 2 * math.pi,
        false,
        line..color = arc,
      );
      return;
    }
    if (still) return;
    // A head that opens and closes while the whole arc travels round.
    final open = (1 - math.cos(2 * math.pi * turn)) / 2;
    canvas.drawArc(
      rect,
      -math.pi / 2 + turn * 2 * math.pi * 1.4,
      (.08 + .62 * open) * 2 * math.pi,
      false,
      line..color = arc,
    );
  }

  @override
  bool shouldRepaint(_Ring old) =>
      old.turn != turn ||
      old.value != value ||
      old.still != still ||
      old.track != track ||
      old.arc != arc ||
      old.stroke != stroke;
}

/// The five destination silhouettes, cross-fading one into the next.
class _Mark extends StatelessWidget {
  const _Mark({required this.phase, required this.extent});

  /// 0..5 through the shape vocabulary.
  final double phase;
  final double extent;

  @override
  Widget build(BuildContext context) {
    final shapes = quantlayDestinations;
    final index = phase.floor() % shapes.length;
    final blend = Curves.easeInOut.transform(phase - phase.floor());
    final side = BorderSide(color: context.qlScheme.onSurface, width: 2);
    Widget silhouette(int at, double opacity, double scale) {
      final destination = shapes[at];
      final factor =
          extent * .42 / math.max(destination.width, destination.height);
      return Opacity(
        opacity: opacity.clamp(0, 1),
        child: Transform.scale(
          scale: scale,
          child: SizedBox(
            width: destination.width * factor,
            height: destination.height * factor,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                shape: quantlayShapeBorder(destination.shape, side: side),
              ),
            ),
          ),
        ),
      );
    }

    return Stack(
      alignment: Alignment.center,
      children: [
        silhouette(index, 1 - blend, 1 - .1 * blend),
        if (blend > 0)
          silhouette((index + 1) % shapes.length, blend, .9 + .1 * blend),
      ],
    );
  }
}
