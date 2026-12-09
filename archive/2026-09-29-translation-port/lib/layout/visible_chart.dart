import 'package:flutter/material.dart';

/// Flutter owns visibility: browser IntersectionObserver cannot reliably see
/// clipping through Flutter's platform-view slots. Selection lives above this
/// gate; an offscreen chart has no live canvas and mounts from that same state.
class VisibleChart extends StatefulWidget {
  const VisibleChart({super.key, required this.builder});
  final WidgetBuilder builder;
  @override
  State<VisibleChart> createState() => _VisibleChartState();
}

class _VisibleChartState extends State<VisibleChart>
    with WidgetsBindingObserver {
  final positions = <ScrollPosition>{};
  bool visible = false, foreground = true, scheduled = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    TickerMode.valuesOf(context)
        .enabled; // A retained peer page can leave the foreground.
    // The explorer has a horizontal PageView inside its vertical page. Watch
    // both owners: the nearest scrollable alone misses ordinary page reading.
    final next = <ScrollPosition>{
      for (final axis in Axis.values)
        ?Scrollable.maybeOf(context, axis: axis)?.position,
    };
    for (final position in positions.difference(next)) {
      position.removeListener(check);
    }
    for (final position in next.difference(positions)) {
      position.addListener(check);
    }
    positions
      ..clear()
      ..addAll(next);
    check(wake: true);
  }

  @override
  void didChangeMetrics() => check(wake: true);
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    check(wake: true);
  }

  /// A scroll already paints a frame, so its check rides that frame; a
  /// metrics or lifecycle change asks for one.
  void check({bool wake = false}) {
    if (scheduled || !mounted) return;
    scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      scheduled = false;
      if (!mounted) return;
      final box = context.findRenderObject();
      final next =
          foreground &&
          TickerMode.valuesOf(context).enabled &&
          ModalRoute.of(context)?.isCurrent != false &&
          box is RenderBox &&
          box.hasSize &&
          (box.localToGlobal(Offset.zero) & box.size).overlaps(
            (Offset.zero & MediaQuery.sizeOf(context)).inflate(64),
          );
      if (next != visible) setState(() => visible = next);
    });
    if (wake) WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    for (final position in positions) {
      position.removeListener(check);
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      visible ? widget.builder(context) : const SizedBox.expand();
}
