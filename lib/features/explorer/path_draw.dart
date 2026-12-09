import '../loading/loading_surface.dart';

import 'package:flutter/material.dart';

/// The field draws once per saved run. A question only changes its ink.
class PathDraw extends StatefulWidget {
  const PathDraw({
    super.key,
    required this.snapshot,
    required this.count,
    required this.selection,
    required this.builder,
  });
  final String snapshot;
  final int count;
  final Object selection;
  final Widget Function(BuildContext, double reveal, double recolor) builder;
  static double progress(double reveal, int ordinal, int count) {
    // A chosen game can come from beyond the drawn sample. It is already a
    // recorded path, so selecting it must never hide it behind the draw clock.
    if (reveal >= 1 || ordinal >= count) return 1;
    return ((reveal * (900 + (count - 1).clamp(0, count) * 2) - ordinal * 2) /
            900)
        .clamp(0.0, 1.0);
  }

  @override
  State<PathDraw> createState() => _PathDrawState();
}

class _PathDrawState extends State<PathDraw> with TickerProviderStateMixin {
  late final draw = AnimationController(vsync: this);
  late final ink = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 180),
  );
  bool initialized = false, reduced = false;
  void start() {
    draw.duration = Duration(
      milliseconds: 900 + (widget.count - 1).clamp(0, widget.count) * 2,
    );
    if (reduced) {
      draw.value = 1;
    } else {
      draw.forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduced = MediaQuery.disableAnimationsOf(context);
    if (!initialized && LoadingArrival.readyOf(context)) {
      initialized = true;
      start();
    } else if (reduced) {
      draw.value = ink.value = 1;
    }
  }

  @override
  void didUpdateWidget(PathDraw old) {
    super.didUpdateWidget(old);
    if (old.snapshot != widget.snapshot) start();
    if (old.selection != widget.selection) {
      if (reduced) {
        ink.value = 1;
      } else {
        ink.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    draw.dispose();
    ink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([draw, ink]),
    builder: (context, _) => widget.builder(context, draw.value, ink.value),
  );
}
