import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../platform/ambient_clock.dart';

/// A paint-only ambient clock. It pauses offscreen, behind another route, in a
/// hidden tab, and below its scene floor. The phase is retained on resume.
class SceneMotion extends StatefulWidget {
  const SceneMotion({
    super.key,
    required this.enabled,
    required this.builder,
    this.minimumHeight = 84,
  });
  final double minimumHeight;
  final bool enabled;
  final Widget Function(BuildContext, ValueListenable<double>) builder;
  @override
  State<SceneMotion> createState() => _SceneMotionState();
}

class _SceneMotionState extends State<SceneMotion>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final seconds = ValueNotifier<double>(0);
  late final Ticker ticker = createTicker((time) {
    seconds.value = before + time.inMicroseconds / 1000000;
  });
  double before = 0;
  // A phone's sky runs on the shared ambient clock, from this point on it.
  Duration _startedAt = Duration.zero;
  bool _ambient = false;
  void _ambientTick() {
    seconds.value =
        before + (AmbientClock.elapsed - _startedAt).inMicroseconds / 1000000;
  }

  ScrollPosition? scroll;
  ValueListenable<TickerModeData>? mode;
  bool foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = Scrollable.maybeOf(context)?.position;
    if (scroll != next) {
      scroll?.removeListener(afterLayout);
      scroll = next;
      scroll?.addListener(afterLayout);
    }
    final nextMode = TickerMode.getValuesNotifier(context);
    if (mode != nextMode) {
      mode?.removeListener(sync);
      mode = nextMode;
      mode?.addListener(sync);
    }
    afterLayout();
  }

  @override
  void didUpdateWidget(covariant SceneMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    afterLayout();
  }

  void afterLayout() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) sync();
  });

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    sync();
  }

  @override
  void didChangeMetrics() => afterLayout();

  void sync() {
    if (!mounted) return;
    final box = context.findRenderObject();
    var visible = false;
    if (box is RenderBox &&
        box.hasSize &&
        box.size.height > widget.minimumHeight) {
      final area = box.localToGlobal(Offset.zero) & box.size;
      final screen = Offset.zero & MediaQuery.sizeOf(context);
      visible = area.overlaps(screen);
    }
    final reduced = MediaQuery.disableAnimationsOf(context);
    final run =
        widget.enabled &&
        foreground &&
        visible &&
        !reduced &&
        (mode?.value.enabled ?? true);
    if (AmbientClock.shared) {
      if (run && !_ambient) {
        before = seconds.value;
        _startedAt = AmbientClock.elapsed;
        _ambient = true;
        AmbientClock.add(_ambientTick);
      } else if (!run && _ambient) {
        _ambient = false;
        AmbientClock.remove(_ambientTick);
      }
      return;
    }
    if (run && !ticker.isActive) {
      before = seconds.value;
      ticker.start();
    } else if (!run && ticker.isActive) {
      ticker.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    scroll?.removeListener(afterLayout);
    mode?.removeListener(sync);
    AmbientClock.remove(_ambientTick);
    ticker.dispose();
    seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, seconds);
}
