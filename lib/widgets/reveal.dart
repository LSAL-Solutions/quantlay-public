import 'package:flutter/material.dart';

import '../theme.dart';

/// Content a control opens and folds in place (owner 2026-10-17, the
/// animation pass: "apply these parts"): its height eases open from the top
/// and its content fades in together, in [QuantlayMotion.reveal]; folding runs
/// back faster, in [QuantlayMotion.revealOut], the content kept until it has
/// gone. Opacity, never a slide: what opens is read. With reduced motion the
/// height snaps and only a short fade stays.
class QReveal extends StatefulWidget {
  const QReveal({super.key, required this.open, required this.child});
  final bool open;
  final Widget child;

  @override
  State<QReveal> createState() => _QRevealState();
}

class _QRevealState extends State<QReveal> with SingleTickerProviderStateMixin {
  late final controller = AnimationController(vsync: this, value: widget.open ? 1 : 0)
    ..addStatusListener((_) => setState(() {}));
  late final eased = CurvedAnimation(parent: controller, curve: QuantlayMotion.standardCurve);

  @override
  void didUpdateWidget(QReveal old) {
    super.didUpdateWidget(old);
    if (old.open == widget.open) return;
    final reduced = MediaQuery.disableAnimationsOf(context);
    controller
      ..duration = reduced ? QuantlayMotion.reducedDuration : QuantlayMotion.reveal
      ..reverseDuration = reduced ? QuantlayMotion.reducedDuration : QuantlayMotion.revealOut;
    widget.open ? controller.forward() : controller.reverse();
  }

  @override
  void dispose() {
    eased.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (controller.isDismissed) return const SizedBox(width: double.infinity);
    final reduced = MediaQuery.disableAnimationsOf(context);
    return SizeTransition(
      sizeFactor: reduced ? kAlwaysCompleteAnimation : eased,
      alignment: Alignment.topCenter,
      child: FadeTransition(opacity: eased, child: widget.child),
    );
  }
}

/// Content that changes where it stands, its child keyed by what it shows
/// (owner 2026-10-17, the animation pass): the new crossfades in over the old,
/// in [inDuration], the old gone in [outDuration]; with [glide], the height
/// moves to the new content's in the same beat, so what lies below slides
/// rather than jumps. Only a change of key glides: the content's own changes
/// of size between swaps are left to it. With reduced motion the height
/// snaps and only a short fade stays.
class QSwap extends StatefulWidget {
  const QSwap({
    super.key,
    required this.child,
    this.glide = true,
    this.inDuration = QuantlayMotion.reveal,
    this.outDuration = QuantlayMotion.revealOut,
  });
  final Widget child;
  final bool glide;
  final Duration inDuration, outDuration;

  @override
  State<QSwap> createState() => _QSwapState();
}

class _QSwapState extends State<QSwap> with SingleTickerProviderStateMixin {
  static const _nextFrame = Duration(microseconds: 1);

  /// Running while a swap glides; the height follows the content at once
  /// otherwise.
  late final gliding = AnimationController(vsync: this)
    ..addStatusListener((_) => setState(() {}));

  @override
  void didUpdateWidget(QSwap old) {
    super.didUpdateWidget(old);
    if (widget.glide && old.child.key != widget.child.key) {
      gliding
        ..duration = widget.inDuration
        ..forward(from: 0);
    }
  }

  @override
  void dispose() {
    gliding.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final swap = AnimatedSwitcher(
      duration: reduced ? QuantlayMotion.reducedDuration : widget.inDuration,
      reverseDuration: reduced ? QuantlayMotion.reducedDuration : widget.outDuration,
      switchInCurve: QuantlayMotion.standardCurve,
      switchOutCurve: QuantlayMotion.standardCurve,
      // The new content alone sets the size; the old fades over it from the
      // top, clipped to it.
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [
          for (final p in previous) Positioned(top: 0, left: 0, right: 0, child: p),
          ?current,
        ],
      ),
      child: widget.child,
    );
    if (!widget.glide) return swap;
    return AnimatedSize(
      // Between swaps the height follows the content on the next frame (a
      // zero duration would re-dirty the box inside its own layout).
      duration: gliding.isAnimating && !reduced ? widget.inDuration : _nextFrame,
      curve: QuantlayMotion.standardCurve,
      alignment: Alignment.topCenter,
      child: swap,
    );
  }
}
