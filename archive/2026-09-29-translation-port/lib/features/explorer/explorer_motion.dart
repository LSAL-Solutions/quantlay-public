import 'package:flutter/material.dart';

import 'explorer_bundle.dart';
import 'explorer_controller.dart';

/// One clock for the graph, companion silhouette, sentence and price marks.
/// No timer advances a phase; every settled phase follows a user interaction.
class ExplorerMotion extends InheritedWidget {
  const ExplorerMotion({
    super.key,
    required super.child,
    this.progress = 1,
    this.expression = 0,
    this.reveal = 1,
    this.phase = 0,
  });
  final double progress, expression, reveal;
  final int phase;
  static ExplorerMotion? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ExplorerMotion>();
  @override
  bool updateShouldNotify(ExplorerMotion old) =>
      old.progress != progress ||
      old.expression != expression ||
      old.reveal != reveal ||
      old.phase != phase;
}

class CoordinatedExplorer extends StatefulWidget {
  const CoordinatedExplorer({
    super.key,
    required this.controller,
    required this.detailOpen,
    required this.child,
  });
  final ExplorerController controller;
  final bool detailOpen;
  final Widget child;
  @override
  State<CoordinatedExplorer> createState() => _CoordinatedExplorerState();
}

class _CoordinatedExplorerState extends State<CoordinatedExplorer>
    with SingleTickerProviderStateMixin {
  late final clock = AnimationController(vsync: this, value: 1);
  Object? identity;
  ExplorerQuestion? lastQuestion;
  String? lastSnapshot;
  double from = 0, to = 0;
  int phase = 0;
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    clock.duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 280);
    if (clock.duration == Duration.zero) clock.value = 1;
    changed();
  }

  @override
  void didUpdateWidget(CoordinatedExplorer old) {
    super.didUpdateWidget(old);
    // A new controller takes the listener; the one handed back is let go.
    if (old.controller != widget.controller) {
      old.controller.removeListener(changed);
      widget.controller.addListener(changed);
    }
    if (old.detailOpen != widget.detailOpen) changed();
  }

  double get eased => Curves.easeInOutCubic.transform(clock.value);
  void changed() {
    final c = widget.controller;
    final next = (
      c.bundle?.snapshotKey,
      c.question,
      c.market.applied?.revision,
      widget.detailOpen,
      c.comparisonPrice?.american,
      c.comparisonPrice?.quotedAt,
    );
    if (next == identity) return;
    final initial = identity == null;
    from = from + (to - from) * eased;
    to = c.hasFilter ? 1 : 0;
    // A new question replaces the old highlight, rather than replaying it.
    if (!initial &&
        c.hasFilter &&
        (lastQuestion != c.question || lastSnapshot != c.bundle?.snapshotKey)) {
      from = 0;
    }
    final changedGame = lastSnapshot != c.bundle?.snapshotKey;
    lastQuestion = c.question;
    lastSnapshot = c.bundle?.snapshotKey;
    identity = next;
    phase = widget.detailOpen
        ? 3
        : !c.hasFilter
        ? 0
        : 2;
    clock.duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Duration(milliseconds: changedGame ? 200 : 280);
    if (initial || clock.duration == Duration.zero) {
      clock.value = 1;
    } else {
      clock.forward(from: 0);
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(changed);
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: clock,
    builder: (context, child) => ExplorerMotion(
      phase: phase,
      progress: eased,
      expression: from + (to - from) * eased,
      child: child!,
    ),
    child: widget.child,
  );
}
