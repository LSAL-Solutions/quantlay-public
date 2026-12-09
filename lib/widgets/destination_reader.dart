import '../features/navigation/section_router.dart';

import 'package:flutter/material.dart';

import '../features/calculations/forecast_calculator.dart'
    show compactMemoryBudget;
import 'package:flutter/scheduler.dart';

import '../theme.dart';

/// Top-level destinations share one route. Switching peers must not briefly
/// return through the homepage, duplicate routes or discard a page's draft.
///
/// Only this body changes; the shell around it never takes part. The body
/// leaving fades out in [QuantlayMotion.peerOut]; the one arriving is built
/// and laid out unseen first, then fades in over [QuantlayMotion.peer] as it
/// rises a little into place, whatever the network is doing. Forward starts
/// at the top of the new body; a return restores the place the reader
/// left.
class QuantlayDestinationReader extends StatefulWidget {
  const QuantlayDestinationReader({
    super.key,
    required this.initialDestination,
    required this.builders,
    required this.onHome,
    this.destination,
    this.returning = false,
    this.fromHistory = false,
  });
  final int initialDestination;
  final int? destination;

  /// The change is a return, not a move forward.
  final bool returning;

  /// The change came from the browser's history, whose back gesture the
  /// platform animates on iOS.
  final bool fromHistory;
  final Map<int, WidgetBuilder> builders;
  final VoidCallback onHome;
  @override
  State<QuantlayDestinationReader> createState() =>
      QuantlayDestinationReaderState();
}

class QuantlayDestinationReaderState extends State<QuantlayDestinationReader>
    with SingleTickerProviderStateMixin {
  /// Sections kept mounted: the one showing and the one most recently left,
  /// so a draft survives a detour. Older sections are released; a tour of
  /// every destination must not keep every page, its data and its surfaces
  /// resident. A phone keeps only the one showing: a page reclaimed in the
  /// background loses every draft, so a second resident page costs more
  /// than it saves. The one fading out stays through its fade, and the one
  /// just left through the frame that reads its place.
  static int get retained => compactMemoryBudget ? 1 : 2;

  /// The section just left, until its scroll place has been read.
  int? releasing;
  late int selected = widget.initialDestination, requested = selected;
  final branches = <int, GlobalKey<NavigatorState>>{};
  final recent = <int>[];
  late final opacity = AnimationController(
    vsync: this,
    value: 1,
    duration: QuantlayMotion.peer,
    animationBehavior: AnimationBehavior.preserve,
  )..addStatusListener(settled);

  /// The section on its way out: it fades out beneath the arriving one and
  /// is gone by [QuantlayMotion.peerOut], overlapping the arrival.
  int? leaving;

  /// Where each section's body was scrolled when the reader left it, so a
  /// return lands on the same place even after the section was released.
  final places = <int, double>{};

  void show(
    int destination, {
    bool returning = false,
    bool fromHistory = false,
  }) {
    if (destination == 0 && !widget.builders.containsKey(0)) {
      widget.onHome();
      return;
    }
    if (!widget.builders.containsKey(destination)) return;
    requested = destination;
    if (requested == selected) return;
    // This runs inside a rebuild (a switch arrives through didUpdateWidget),
    // where the tree must not be walked. The section being left stays
    // mounted for the fade, so its place is read once the frame is done.
    final left = selected;
    releasing = left;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final position = body(left);
      if (position != null && position.hasPixels) {
        places[left] = position.pixels;
      }
      if (releasing == left) {
        releasing = null;
        // A phone lets the section go now, unless it is still fading.
        if (retained < 2 && leaving != left) setState(() {});
      }
    });
    final kept = branches.containsKey(requested);
    // Fades become cuts under reduced motion. Where the platform animates
    // its own back gesture, a history move is its motion, not ours.
    final cut =
        MediaQuery.disableAnimationsOf(context) ||
        (fromHistory && Theme.of(context).platform == TargetPlatform.iOS);
    // A second navigation during a fade does not queue: the one in flight
    // ends where it was going and this one begins.
    setState(() {
      leaving = cut ? null : selected;
      selected = requested;
    });
    if (cut) {
      opacity.value = 1;
    } else {
      // The arriving body builds and lays out unseen this frame, while the
      // one leaving still shows; its motion starts on the next, so a heavy
      // first build never eats the first frames of the fade.
      opacity.value = 0;
      final arrive = requested;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted && selected == arrive) opacity.forward(from: 0);
      });
      SchedulerBinding.instance.scheduleFrame();
    }
    land(requested, returning: returning, kept: kept);
  }

  /// The arriving body's position: the top when moving forward, the saved
  /// place on a return. A kept section already holds its place; a rebuilt
  /// one is restored as its content grows back to that extent.
  void land(int destination, {required bool returning, required bool kept}) {
    if (returning && kept) return;
    final target = returning ? places[destination] : 0.0;
    if (target == null) return;
    var frames = 0;
    void attempt(Duration _) {
      if (!mounted || selected != destination) return;
      final position = body(destination);
      if (position != null && position.hasContentDimensions) {
        final reach = position.maxScrollExtent;
        position.jumpTo(target.clamp(position.minScrollExtent, reach));
        if (target <= reach || !returning) return;
      }
      // Content still arriving: look again for about a second.
      if (++frames < 60) {
        SchedulerBinding.instance.addPostFrameCallback(attempt);
        SchedulerBinding.instance.scheduleFrame();
      }
    }

    SchedulerBinding.instance.addPostFrameCallback(attempt);
  }

  /// The section's own page scroll: the first vertical scrollable in it.
  /// Only ever read after a frame, never while the tree is being built.
  ScrollPosition? body(int destination) {
    final root = branches[destination]?.currentContext;
    if (root == null) return null;
    ScrollPosition? found;
    void visit(Element element) {
      if (found != null) return;
      if (element is StatefulElement && element.state is ScrollableState) {
        final position = (element.state as ScrollableState).position;
        if (position.axis == Axis.vertical) {
          found = position;
          return;
        }
      }
      element.visitChildren(visit);
    }

    root.visitChildElements(visit);
    return found;
  }

  void settled(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted || leaving == null) {
      return;
    }
    setState(() => leaving = null);
  }

  @override
  void didUpdateWidget(QuantlayDestinationReader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.destination != null && widget.destination != requested) {
      show(
        widget.destination!,
        returning: widget.returning,
        fromHistory: widget.fromHistory,
      );
    }
  }

  Future<bool> back() async =>
      await branches[selected]?.currentState?.maybePop() ?? false;

  late final arriving = CurvedAnimation(
    parent: opacity,
    curve: Curves.easeOutCubic,
  );

  /// The arriving body's rise into place: a tween chained with its curve.
  late final rise = opacity.drive(
    Tween<Offset>(
      begin: const Offset(0, QuantlayMotion.peerRise),
      end: Offset.zero,
    ).chain(CurveTween(curve: Curves.easeOutCubic)),
  );
  late final departing = ReverseAnimation(
    CurvedAnimation(
      parent: opacity,
      curve: Interval(
        0,
        QuantlayMotion.peerOut.inMicroseconds /
            QuantlayMotion.peer.inMicroseconds,
        curve: Curves.easeInCubic,
      ),
    ),
  );

  @override
  void dispose() {
    arriving.dispose();
    (departing.parent as CurvedAnimation).dispose();
    opacity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    recent
      ..remove(selected)
      ..insert(0, selected);
    final kept = {selected, ?leaving, ?releasing};
    while (recent.length > retained) {
      final drop = recent.lastWhere(
        (section) => !kept.contains(section),
        orElse: () => -1,
      );
      if (drop == -1) break;
      recent.remove(drop);
      branches.remove(drop);
    }
    branches.putIfAbsent(selected, () => GlobalKey<NavigatorState>());
    // The arriving section paints last, over the one leaving.
    final ordered = [
      for (final entry in branches.entries)
        if (entry.key != selected) entry,
      for (final entry in branches.entries)
        if (entry.key == selected) entry,
    ];
    return ColoredBox(
      color: context.qlScheme.surface,
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (final entry in ordered)
            Offstage(
              key: ValueKey(entry.key),
              offstage: entry.key != selected && entry.key != leaving,
              child: FadeTransition(
                opacity: entry.key == selected
                    ? arriving
                    : entry.key == leaving
                    ? departing
                    : kAlwaysCompleteAnimation,
                child: SlideTransition(
                  position: entry.key == selected
                      ? rise
                      : const AlwaysStoppedAnimation(Offset.zero),
                  child: TickerMode(
                    enabled: entry.key == selected || entry.key == leaving,
                    child: ExcludeFocus(
                      excluding: entry.key != selected,
                      child: ExcludeSemantics(
                        excluding: entry.key != selected,
                        child: PersistentShellScope(
                          child: HeroMode(
                            enabled: false,
                            child: Semantics(
                              container: true,
                              explicitChildNodes: true,
                              child: Navigator(
                                key: entry.value,
                                pages: [
                                  MaterialPage<void>(
                                    key: ValueKey('section-${entry.key}'),
                                    child: widget.builders[entry.key]!(context),
                                  ),
                                ],
                                onDidRemovePage: (_) {},
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
