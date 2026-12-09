import 'package:flutter/material.dart';

import '../../theme/quantlay_motion.dart';

/// A left-edge content sheet. State stays mounted across close and resize;
/// reduced motion changes presentation immediately, without a second clock.
class BuildSheetTransition extends StatefulWidget {
  const BuildSheetTransition({
    super.key,
    required this.open,
    required this.child,
  });
  final bool open;
  final Widget child;
  @override
  State<BuildSheetTransition> createState() => _BuildSheetTransitionState();
}

class _BuildSheetTransitionState extends State<BuildSheetTransition>
    with SingleTickerProviderStateMixin {
  late final animation = AnimationController(
    vsync: this,
    value: widget.open ? 1 : 0,
  );
  @override
  void didUpdateWidget(BuildSheetTransition old) {
    super.didUpdateWidget(old);
    if (old.open != widget.open) {
      if (MediaQuery.disableAnimationsOf(context)) {
        animation.value = widget.open ? 1 : 0;
      } else {
        animation.animateTo(
          widget.open ? 1 : 0,
          duration: widget.open
              ? QuantlayMotion.enterDuration
              : QuantlayMotion.exitDuration,
          curve: widget.open
              ? QuantlayMotion.enterCurve
              : QuantlayMotion.exitCurve,
        );
      }
    }
  }

  @override
  void dispose() {
    animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    child: widget.child,
    builder: (context, child) => Offstage(
      offstage: !widget.open && animation.value == 0,
      child: TickerMode(
        enabled: widget.open || animation.value > 0,
        child: ExcludeFocus(
          excluding: !widget.open,
          child: ExcludeSemantics(
            excluding: !widget.open,
            child: IgnorePointer(
              ignoring: !widget.open,
              child: FractionalTranslation(
                translation: Offset(animation.value - 1, 0),
                child: child,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
