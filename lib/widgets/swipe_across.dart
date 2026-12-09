import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// A sideways flick across a page. A pointer listener takes no part in the
/// gesture arena, so the page's own scrollers keep every drag they want; a
/// flick counts only when no scrollable took the pointer, it ran mostly
/// sideways, and it was quick.
class QSwipeAcross extends StatefulWidget {
  const QSwipeAcross({super.key, required this.onSwipe, required this.child});

  /// 1 for a flick towards the start (the next game), -1 towards the end.
  final ValueChanged<int> onSwipe;
  final Widget child;
  static const minVelocity = 240.0;
  @override
  State<QSwipeAcross> createState() => _QSwipeAcrossState();
}

class _QSwipeAcrossState extends State<QSwipeAcross> {
  int? pointer;
  Offset? origin;
  bool scrolled = false;
  VelocityTracker? tracker;

  void down(PointerDownEvent event) {
    if (pointer != null) return;
    pointer = event.pointer;
    origin = event.position;
    scrolled = false;
    tracker = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.position);
  }

  void move(PointerMoveEvent event) {
    if (event.pointer == pointer) {
      tracker?.addPosition(event.timeStamp, event.position);
    }
  }

  void up(PointerUpEvent event) {
    if (event.pointer != pointer) return;
    final delta = event.position - origin!;
    final velocity = tracker?.getVelocity().pixelsPerSecond.dx ?? 0;
    final flick =
        !scrolled &&
        delta.dx.abs() > 1.5 * delta.dy.abs() &&
        delta.dx.abs() >= 2 * kTouchSlop &&
        velocity.abs() >= QSwipeAcross.minVelocity;
    reset();
    if (flick) widget.onSwipe(velocity < 0 ? 1 : -1);
  }

  void cancel(PointerCancelEvent event) {
    if (event.pointer == pointer) reset();
  }

  void reset() {
    pointer = null;
    origin = null;
    tracker = null;
    scrolled = false;
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollStartNotification>(
        onNotification: (notification) {
          if (notification.dragDetails != null) scrolled = true;
          return false;
        },
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: down,
          onPointerMove: move,
          onPointerUp: up,
          onPointerCancel: cancel,
          child: widget.child,
        ),
      );
}
