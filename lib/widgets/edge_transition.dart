import 'package:flutter/material.dart';

/// M3 enter/exit beyond screen bounds: the origin remains the sheet's edge.
/// Android-style surfaces also expand on that axis; iOS keeps its shape.
class QuantlayEdgeTransition extends StatelessWidget {
  const QuantlayEdgeTransition({
    super.key,
    required this.animation,
    required this.child,
    this.axis = Axis.horizontal,
  });
  final Animation<double> animation;
  final Widget child;
  final Axis axis;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return FadeTransition(opacity: animation, child: child);
    }
    final slide = animation.drive(
      Tween<Offset>(
        begin: axis == Axis.horizontal
            ? const Offset(1, 0)
            : const Offset(0, 1),
        end: Offset.zero,
      ),
    );
    if (Theme.of(context).platform == TargetPlatform.iOS) {
      return SlideTransition(position: slide, child: child);
    }
    return LayoutBuilder(
      builder: (context, bounds) => SlideTransition(
        position: slide,
        child: Align(
          alignment: Alignment.bottomRight,
          child: SizeTransition(
            axis: axis,
            alignment: Alignment.bottomRight,
            sizeFactor: animation.drive(Tween(begin: .9, end: 1.0)),
            child: SizedBox(
              width: bounds.maxWidth,
              height: bounds.maxHeight,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// M3 within-bounds entrance, used by the compact navigation menu.
class QuantlayEnterTransition extends StatelessWidget {
  const QuantlayEnterTransition({
    super.key,
    required this.animation,
    required this.child,
  });
  final Animation<double> animation;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return FadeTransition(opacity: animation, child: child);
    }
    if (Theme.of(context).platform == TargetPlatform.iOS) {
      return DualTransitionBuilder(
        animation: animation,
        forwardBuilder: (context, value, child) => ScaleTransition(
          alignment: Alignment.topRight,
          scale: value.drive(
            Tween(
              begin: .92,
              end: 1.0,
            ).chain(CurveTween(curve: Curves.easeOutCubic)),
          ),
          child: child,
        ),
        reverseBuilder: (context, value, child) => FadeTransition(
          opacity: value.drive(Tween(begin: 1.0, end: 0.0)),
          child: child,
        ),
        child: child,
      );
    }
    return SizeTransition(
      alignment: Alignment.topCenter,
      sizeFactor: animation.drive(
        CurveTween(curve: Curves.easeInOutCubicEmphasized),
      ),
      child: child,
    );
  }
}
