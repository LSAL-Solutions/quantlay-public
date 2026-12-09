import 'package:flutter/widgets.dart';

/// M3's container transform, as a phone can afford it: the launcher's
/// rectangle and corners grow into the surface's own while the surface is
/// drawn whole inside the moving clip. Nothing fades across the surface (the
/// CanvasKit rule) and nothing relays out: each frame moves one clip.
///
/// [progress] runs 0 (the launcher) to 1 (the surface); give it the curve
/// you want. [from] is the launcher's rectangle in the surface's own
/// coordinates, for the surface's current size. The clip stays in the tree at
/// rest (its shape is then the surface's own), so the surface's state is
/// never remounted.
///
/// A launcher in its own colour ([fromColor]) hands that colour to the
/// surface as M3's container colour does: a flat fill of it covers the
/// surface at the start and is gone a quarter of the way (the fade threshold
/// of M3's container transform). The fill is painted over the surface's
/// layer, so the surface never repaints and nothing is saved to a layer.
///
/// A launcher that is itself a control ([launcher]: the Ask bar, which the
/// shell sets aside while the chat is open) travels in the clip: its face is
/// drawn over the fill where it stood and fades out across [handover] of
/// [fade] (by default [progress]; give it the controller itself for a
/// handover that is not eased away in a frame), the surface growing from it.
/// The launcher is only a few dp, so the fade is a small layer.
class QMorphClip extends StatelessWidget {
  const QMorphClip({
    super.key,
    required this.progress,
    required this.from,
    required this.fromRadius,
    required this.toRadius,
    required this.child,
    this.fromColor,
    this.launcher,
    this.fade,
    this.handover = _LauncherColour.handover,
  });
  final Animation<double> progress;
  final Rect Function(Size size) from;
  final BorderRadius fromRadius, toRadius;
  final Color? fromColor;
  final Widget child;

  /// The launcher's face, drawn over its colour at [from] while it hands over.
  final Widget? launcher;

  /// What the launcher's colour and face fade on, 0 to 1; [progress] if none.
  final Animation<double>? fade;

  /// How much of [fade] the launcher's colour and face take to go.
  final double handover;
  @override
  Widget build(BuildContext context) {
    final colour = fromColor, face = launcher;
    final clock = fade ?? progress;
    Widget surface = RepaintBoundary(child: child);
    if (colour != null || face != null) {
      surface = Stack(
        fit: StackFit.passthrough,
        children: [
          surface,
          if (colour != null)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _LauncherColour(clock, colour, handover),
                ),
              ),
            ),
          if (face != null)
            Positioned.fill(
              child: _LauncherFace(
                clock: clock,
                handover: handover,
                from: from,
                child: face,
              ),
            ),
        ],
      );
    }
    return ClipRRect(
      clipper: _MorphClipper(
        progress: progress,
        from: from,
        fromRadius: fromRadius,
        toRadius: toRadius,
      ),
      child: surface,
    );
  }
}

/// The launcher's face where it stood, while it hands over: only between the
/// launcher at rest and the surface's, and gone before the surface is whole.
class _LauncherFace extends StatelessWidget {
  const _LauncherFace({
    required this.clock,
    required this.handover,
    required this.from,
    required this.child,
  });
  final Animation<double> clock;
  final double handover;
  final Rect Function(Size size) from;
  final Widget child;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => AnimatedBuilder(
      animation: clock,
      builder: (context, _) {
        // Not built at rest (closed, where the launcher itself stands) nor
        // once the surface is whole, and gone once handed over.
        if (clock.status == AnimationStatus.dismissed ||
            clock.status == AnimationStatus.completed) {
          return const SizedBox.shrink();
        }
        final left = 1 - (clock.value / handover).clamp(0.0, 1.0);
        if (left <= 0) return const SizedBox.shrink();
        final rect = from(box.biggest);
        return Stack(
          children: [
            Positioned.fromRect(
              rect: rect,
              child: ExcludeSemantics(
                child: IgnorePointer(
                  child: Opacity(opacity: left, child: child),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _LauncherColour extends CustomPainter {
  _LauncherColour(this.progress, this.colour, [this.until = handover])
    : super(repaint: progress);
  final Animation<double> progress;
  final Color colour;

  /// How much of [progress] the colour takes to go.
  final double until;

  /// Where the launcher's colour has handed over (M3's container transform
  /// fades across its first quarter).
  static const handover = .25;

  @override
  void paint(Canvas canvas, Size size) {
    final left = 1 - (progress.value / until).clamp(0.0, 1.0);
    if (left <= 0) return;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = colour.withValues(alpha: colour.a * left),
    );
  }

  @override
  bool shouldRepaint(_LauncherColour old) =>
      old.progress != progress || old.colour != colour || old.until != until;
}

class _MorphClipper extends CustomClipper<RRect> {
  _MorphClipper({
    required this.progress,
    required this.from,
    required this.fromRadius,
    required this.toRadius,
  }) : super(reclip: progress);
  final Animation<double> progress;
  final Rect Function(Size size) from;
  final BorderRadius fromRadius, toRadius;

  @override
  RRect getClip(Size size) {
    final t = progress.value;
    final rect = Rect.lerp(from(size), Offset.zero & size, t)!;
    return BorderRadius.lerp(fromRadius, toRadius, t)!.toRRect(rect);
  }

  @override
  bool shouldReclip(_MorphClipper old) =>
      old.progress != progress ||
      old.fromRadius != fromRadius ||
      old.toRadius != toRadius;
}
