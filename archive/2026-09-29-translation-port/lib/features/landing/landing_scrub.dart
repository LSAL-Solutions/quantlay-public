import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// A section that plays by scroll, 0 to 1, forward and back, as it passes
/// up the screen: from the moment its top enters (at 90% of the screen) to
/// when its top nears the top of the screen (12%). Nothing is pinned, so the
/// page never stalls on it and never leaves a gap beneath it. Under reduced
/// motion it rests finished.
class LandingScrub extends StatefulWidget {
  const LandingScrub({super.key, required this.builder, this.maxWidth = 760});
  final Widget Function(BuildContext context, Animation<double> progress)
  builder;
  final double maxWidth;

  @override
  State<LandingScrub> createState() => _LandingScrubState();
}

class _LandingScrubState extends State<LandingScrub>
    with SingleTickerProviderStateMixin {
  /// The section's progress, as an animation its fades can drive without a
  /// rebuild; it is only ever set by the scroll, never run.
  late final progress = AnimationController(vsync: this);
  final stage = GlobalKey();
  ScrollPosition? position;
  bool still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    still = MediaQuery.disableAnimationsOf(context);
    final next = Scrollable.maybeOf(context)?.position;
    if (next != position) {
      position?.removeListener(measure);
      position = next?..addListener(measure);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => measure());
  }

  @override
  void dispose() {
    position?.removeListener(measure);
    progress.dispose();
    super.dispose();
  }

  void measure() {
    if (!mounted) return;
    if (still) {
      progress.value = 1;
      return;
    }
    final p = position;
    final box = stage.currentContext?.findRenderObject();
    if (p == null ||
        !p.hasPixels ||
        !p.hasViewportDimension ||
        box is! RenderBox ||
        !box.hasSize) {
      return;
    }
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return;
    final top = viewport.getOffsetToReveal(box, 0).offset - p.pixels;
    final screen = p.viewportDimension;
    final from = screen * .9, to = screen * .12;
    final next = ((from - top) / (from - to)).clamp(0.0, 1.0);
    if ((next - progress.value).abs() > .001) progress.value = next;
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: widget.maxWidth),
      child: KeyedSubtree(key: stage, child: widget.builder(context, progress)),
    ),
  );
}

/// A rectangle [by] wider than the box on every side. A fade clipped by it
/// composites through a layer the size of what fades, not of the screen:
/// on the web every opacity layer is an offscreen surface of its clip, and
/// with no clip that is the whole viewport, per frame, at the phone's
/// pixel ratio. The margin leaves room for the child's own rise or slide.
class LandingClipInflated extends CustomClipper<Rect> {
  const LandingClipInflated(this.by);
  final double by;
  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-by, -by, size.width + by, size.height + by);
  @override
  bool shouldReclip(LandingClipInflated old) => old.by != by;
}
