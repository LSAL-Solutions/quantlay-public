import 'package:flutter/material.dart';

/// Paint-only detail reveal. Semantics and hit targets remain in their final
/// position so an early tap can settle the enclosing arrival and act normally.
class QArrivalReveal extends StatelessWidget {
  const QArrivalReveal({
    super.key,
    required this.progress,
    required this.child,
    this.rise = 0,
  });
  final double progress, rise;
  final Widget child;
  @override
  Widget build(BuildContext context) => Transform.translate(
    offset: Offset(0, rise),
    transformHitTests: false,
    child: ClipRect(
      child: Opacity(
        opacity: progress.clamp(0.0, 1.0),
        alwaysIncludeSemantics: true,
        child: child,
      ),
    ),
  );
}
