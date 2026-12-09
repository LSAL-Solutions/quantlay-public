import 'package:flutter/material.dart';

import '../explorer/explorer_controller.dart';
import 'game_path_delivery.dart';

/// An interaction boundary with no size, decoration or presentation of its own.
class GamePathActivity extends StatefulWidget {
  const GamePathActivity({
    super.key,
    required this.controller,
    required this.child,
  });
  final ExplorerController controller;
  final Widget child;
  @override
  State<GamePathActivity> createState() => _GamePathActivityState();
}

class _GamePathActivityState extends State<GamePathActivity>
    with WidgetsBindingObserver {
  final positions = <ScrollPosition>{};
  final pointers = <int>{};
  late final owner = 'chart:${identityHashCode(this)}';
  GamePathDelivery? previous;
  bool scheduled = false, foreground = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.addListener(check);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    TickerMode.valuesOf(context).enabled;
    final next = {
      for (final axis in Axis.values)
        ?Scrollable.maybeOf(context, axis: axis)?.position,
    };
    for (final p in positions.difference(next)) {
      p.removeListener(check);
      p.isScrollingNotifier.removeListener(check);
    }
    for (final p in next.difference(positions)) {
      p.addListener(check);
      p.isScrollingNotifier.addListener(check);
    }
    positions
      ..clear()
      ..addAll(next);
    check();
  }

  @override
  void didUpdateWidget(covariant GamePathActivity oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A new controller takes the listener; the one handed back is let go.
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(check);
      widget.controller.addListener(check);
      check();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    check();
  }

  @override
  void didChangeMetrics() => check();
  void check() {
    if (scheduled || !mounted) return;
    scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      scheduled = false;
      if (!mounted) return;
      sync();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void sync() {
    final next = widget.controller.pathDelivery;
    if (previous != next) {
      previous?.interaction(owner: owner, onScreen: false, gesture: false);
      previous = next;
    }
    final box = context.findRenderObject();
    final visible =
        foreground &&
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.of(context)?.isCurrent != false &&
        box is RenderBox &&
        box.hasSize &&
        (box.localToGlobal(Offset.zero) & box.size).overlaps(
          Offset.zero & MediaQuery.sizeOf(context),
        );
    next?.interaction(
      owner: owner,
      onScreen: visible,
      gesture:
          visible &&
          (pointers.isNotEmpty ||
              positions.any((p) => p.isScrollingNotifier.value)),
    );
  }

  @override
  void dispose() {
    previous?.interaction(owner: owner, onScreen: false, gesture: false);
    widget.controller.removeListener(check);
    WidgetsBinding.instance.removeObserver(this);
    for (final p in positions) {
      p.removeListener(check);
      p.isScrollingNotifier.removeListener(check);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (e) {
      pointers.add(e.pointer);
      sync();
    },
    onPointerUp: (e) {
      pointers.remove(e.pointer);
      sync();
    },
    onPointerCancel: (e) {
      pointers.remove(e.pointer);
      sync();
    },
    child: widget.child,
  );
}
