import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'arrival_gate.dart';

/// Keep the layout slot, then start work one screen ahead. A fast scroll does
/// not start optional work for every section it passes. Once mounted, retain
/// it. The section arrives through the shared gate: the placeholder holds
/// until the built block settles, then fades out over it.
class DeferredSection extends StatefulWidget {
  const DeferredSection({
    super.key,
    required this.builder,
    required this.placeholder,
    this.identity = 'deferred',
    this.enabled = true,
    this.onApproach,
  });
  final WidgetBuilder builder;
  final Widget placeholder;
  final String identity;
  final bool enabled;
  final VoidCallback? onApproach;
  @override
  State<DeferredSection> createState() => _DeferredSectionState();
}

class _DeferredSectionState extends State<DeferredSection> {
  ScrollPosition? position;
  bool started = false, scheduled = false, fast = false;
  double lastOffset = 0;
  DateTime lastAt = DateTime.now();
  Timer? idle, ceiling;

  /// How long an approached section waits for the scheduler to go idle.
  /// Idle tasks never run while any animation ticks, and some never stop
  /// (a running readout breathing, a live pip, a scene's motion), so idle
  /// alone could hold a section in its placeholder for good.
  static const approachCeiling = Duration(milliseconds: 300);
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    if (next != position) {
      position?.removeListener(scrolled);
      position = next;
      lastOffset = next?.pixels ?? 0;
      lastAt = DateTime.now();
      position?.addListener(scrolled);
    }
    check();
  }

  @override
  void didUpdateWidget(DeferredSection old) {
    super.didUpdateWidget(old);
    if (widget.enabled && !old.enabled) check();
  }

  void scrolled() {
    final now = DateTime.now(), offset = position?.pixels ?? 0;
    final elapsed = now.difference(lastAt).inMilliseconds;
    if (elapsed > 0) {
      fast =
          (offset - lastOffset).abs() / elapsed * 1000 >
          MediaQuery.sizeOf(context).height * 2;
    }
    lastOffset = offset;
    lastAt = now;
    idle?.cancel();
    idle = Timer(const Duration(milliseconds: 180), () {
      fast = false;
      check();
    });
    check();
  }

  void check() {
    if (started || scheduled || !widget.enabled || !mounted) return;
    scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      scheduled = false;
      if (!mounted ||
          started ||
          fast ||
          !widget.enabled ||
          !TickerMode.valuesOf(context).enabled) {
        return;
      }
      final box = context.findRenderObject(),
          viewport = MediaQuery.sizeOf(context);
      if (box is! RenderBox ||
          !box.hasSize ||
          !(box.localToGlobal(Offset.zero) & box.size).overlaps(
            Rect.fromLTWH(
              0,
              -viewport.height,
              viewport.width,
              viewport.height * 3,
            ),
          )) {
        return;
      }
      // Safe to call twice: whichever of idle or the ceiling comes second
      // finds the section started.
      void begin() {
        if (!mounted ||
            started ||
            fast ||
            !widget.enabled ||
            !TickerMode.valuesOf(context).enabled) {
          return;
        }
        widget.onApproach?.call();
        if (mounted) setState(() => started = true);
      }

      // Idle time first; if the page never goes idle, start between frames
      // after a short wait rather than never.
      SchedulerBinding.instance.scheduleTask(begin, Priority.idle);
      ceiling?.cancel();
      ceiling = Timer(approachCeiling, begin);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    idle?.cancel();
    ceiling?.cancel();
    position?.removeListener(scrolled);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => QArrivalGate(
    identity: widget.identity,
    ready: started,
    placeholder: widget.placeholder,
    child: started ? widget.builder(context) : const SizedBox.shrink(),
  );
}
