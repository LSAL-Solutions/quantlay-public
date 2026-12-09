import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'loading_surface.dart';

/// A block arrives once. Its placeholder keeps the slot, and the page keeps
/// scrolling, until the block's owner says its data is complete ([ready])
/// and the block's own layout has held still; then the placeholder leaves,
/// the slot takes the block's height and the block fades in, in the same
/// box. The placeholder never lies over the block it gave way to (owner
/// 2026-10-18: "when we update or supersede a component we need to detach
/// it not overlay the new element"). A block never goes back to its
/// placeholder: later changes land in place. A block that is complete when
/// it is first built appears at once.
class QArrivalGate extends StatefulWidget {
  const QArrivalGate({
    super.key,
    required this.identity,
    required this.ready,
    required this.placeholder,
    required this.child,
    this.settleFrames = 3,
    this.settleLimit = const Duration(milliseconds: 900),
  });
  final String identity;
  final bool ready;
  final Widget placeholder, child;

  /// How many consecutive frames the block's size must hold before it
  /// arrives, and the longest the placeholder waits for that.
  final int settleFrames;
  final Duration settleLimit;
  @override
  State<QArrivalGate> createState() => _QArrivalGateState();
}

enum _Stage { waiting, settling, arrived }

class _QArrivalGateState extends State<QArrivalGate>
    with SingleTickerProviderStateMixin {
  late final fade = AnimationController(
    vsync: this,
    duration: QuantlayLoading.handoff,
    value: 1,
  );
  final measure = GlobalKey(debugLabel: 'arrival');
  late _Stage stage = widget.ready ? _Stage.arrived : _Stage.waiting;
  Size? lastSize;
  int held = 0;
  DateTime? settlingSince;
  bool checking = false;

  @override
  void didUpdateWidget(QArrivalGate old) {
    super.didUpdateWidget(old);
    if (old.identity != widget.identity) {
      // Arrival belongs to this content identity, not to the screen slot.
      // A different game must not inherit another game's completed gate.
      fade.stop();
      fade.value = 1;
      stage = widget.ready ? _Stage.arrived : _Stage.waiting;
      settlingSince = null;
      lastSize = null;
      held = 0;
    }
    if (stage == _Stage.waiting && widget.ready) {
      setState(() {
        stage = _Stage.settling;
        settlingSince = DateTime.now();
        held = 0;
        lastSize = null;
      });
      check();
    }
  }

  /// One look per frame at the block laid out beneath the placeholder.
  void check() {
    if (checking) return;
    checking = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      checking = false;
      if (!mounted || stage != _Stage.settling) return;
      final box = measure.currentContext?.findRenderObject();
      final size = box is RenderBox && box.hasSize ? box.size : null;
      if (size != null && size == lastSize) {
        held++;
      } else {
        held = 0;
        lastSize = size;
      }
      final waited = DateTime.now().difference(settlingSince!);
      if (size != null &&
          (held >= widget.settleFrames || waited >= widget.settleLimit)) {
        arrive();
      } else {
        check();
        SchedulerBinding.instance.scheduleFrame();
      }
    });
    SchedulerBinding.instance.scheduleFrame();
  }

  void arrive() {
    final own = context.findRenderObject();
    final onScreen =
        own is RenderBox &&
        own.hasSize &&
        (own.localToGlobal(Offset.zero) & own.size).overlaps(
          Offset.zero & MediaQuery.sizeOf(context),
        );
    setState(() => stage = _Stage.arrived);
    if (onScreen && !MediaQuery.disableAnimationsOf(context)) {
      fade.value = 0;
      fade.forward();
    } else {
      fade.value = 1;
    }
  }

  @override
  void dispose() {
    fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final arrived = stage == _Stage.arrived;
    final content = AnimatedBuilder(
      animation: fade,
      builder: (context, block) => Stack(
        fit: StackFit.passthrough,
        children: [
          LoadingArrival(ready: arrived && fade.isCompleted, child: block!),
          // The placeholder holds the slot while the block is not yet
          // built or is settling beneath it, and is gone once it arrives.
          if (!arrived) widget.placeholder,
        ],
      ),
      // The block's slot keeps one shape through every stage, so the
      // block is built once and never re-mounted: laid out but unseen
      // while it settles, then shown.
      child: Offstage(
        offstage: !arrived,
        child: TickerMode(
          enabled: arrived,
          child: FadeTransition(
            opacity: fade,
            child: KeyedSubtree(
              key: measure,
              child: stage == _Stage.waiting
                  ? const SizedBox.shrink()
                  : widget.child,
            ),
          ),
        ),
      ),
    );
    // A zero-duration AnimatedSize can complete during its own layout and
    // dirty that render object. Reduced motion uses the settled size directly.
    // While the slot resizes it clips only top and foot: a block that runs
    // past its column's sides (the week's scene, edge to edge) keeps them,
    // rather than losing them each time it grows (owner 2026-10-18: "side
    // is still blinking").
    return reduced
        ? content
        : ClipRect(
            clipper: const _TopAndFoot(),
            child: AnimatedSize(
              duration: QuantlayLoading.handoff,
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              clipBehavior: Clip.none,
              child: content,
            ),
          );
  }
}

/// A clip at a box's top and foot alone, its sides left open.
class _TopAndFoot extends CustomClipper<Rect> {
  const _TopAndFoot();
  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-size.width, 0, size.width * 2, size.height);
  @override
  bool shouldReclip(_TopAndFoot old) => false;
}
