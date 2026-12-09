import '../../layout/adaptation.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../theme.dart';

/// A slow finite sweep, never a jumping marquee or duplicated semantic list.
/// It rests at each end, pauses for readers, and stops entirely off screen.
class FeedCarousel extends StatefulWidget {
  const FeedCarousel({super.key, required this.children, this.drift = false});
  final List<Widget> children;
  final bool drift;
  @override
  State<FeedCarousel> createState() => _FeedCarouselState();
}

class _FeedCarouselState extends State<FeedCarousel>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final scroll = ScrollController();
  late final Ticker ticker;
  ScrollPosition? parentScroll;
  bool hover = false, focus = false, paused = false, foreground = true;
  int direction = 1;
  Duration? last;
  double rest = 2;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ticker = createTicker(tick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final parent = Scrollable.maybeOf(context)?.position;
    if (parent != parentScroll) {
      parentScroll?.removeListener(sync);
      parentScroll = parent;
      parentScroll?.addListener(sync);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) sync();
    });
  }

  @override
  void didUpdateWidget(FeedCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) sync();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    sync();
  }

  void sync() {
    if (!mounted) return;
    final box = context.findRenderObject();
    final visible =
        box is RenderBox &&
        box.hasSize &&
        (box.localToGlobal(Offset.zero) & box.size).overlaps(
          Offset.zero & MediaQuery.sizeOf(context),
        );
    final enabled =
        widget.drift &&
        QuantlayPresentation.of(context).allowAmbientMotion &&
        scroll.hasClients &&
        scroll.position.maxScrollExtent > 1 &&
        !paused &&
        !hover &&
        !focus &&
        foreground &&
        visible &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.of(context)?.isCurrent != false;
    if (enabled && !ticker.isActive) {
      last = null;
      ticker.start();
    } else if (!enabled && ticker.isActive) {
      ticker.stop();
      last = null;
    }
  }

  void tick(Duration elapsed) {
    if (!scroll.hasClients) return;
    final dt = last == null
        ? 0.0
        : math.min(.05, (elapsed - last!).inMicroseconds / 1000000);
    last = elapsed;
    if (rest > 0) {
      rest -= dt;
      return;
    }
    final next = (scroll.offset + dt * 12 * direction).clamp(
      0.0,
      scroll.position.maxScrollExtent,
    );
    scroll.jumpTo(next);
    if (next == 0 || next == scroll.position.maxScrollExtent) {
      direction = -direction;
      rest = 2;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    parentScroll?.removeListener(sync);
    ticker.dispose();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mask = context.qlScheme.surface;
    // The edges fade into the page with two painted caps rather than a
    // ShaderMask. A mask blends the whole strip through a saved layer on
    // every drifted frame, which is a per-frame raster the strip does not
    // need: the caps sit still while the content moves under them, and the
    // repaint boundary keeps that movement out of the rest of the header.
    Widget cap(AlignmentGeometry begin, AlignmentGeometry end) => DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: begin,
          end: end,
          colors: [mask, mask.withValues(alpha: 0)],
        ),
      ),
    );
    final viewport = ClipRect(
      child: Stack(
        children: [
          RepaintBoundary(
            child: SingleChildScrollView(
              controller: scroll,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 12,
                children: widget.children,
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: Row(
                children: [
                  Expanded(
                    flex: 7,
                    child: cap(Alignment.centerLeft, Alignment.centerRight),
                  ),
                  const Spacer(flex: 186),
                  Expanded(
                    flex: 7,
                    child: cap(Alignment.centerRight, Alignment.centerLeft),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    final readingRegion = MouseRegion(
      onEnter: (_) {
        hover = true;
        sync();
      },
      onExit: (_) {
        hover = false;
        sync();
      },
      child: Focus(
        canRequestFocus: false,
        onFocusChange: (value) {
          focus = value;
          sync();
        },
        child: Listener(
          onPointerDown: (_) {
            if (widget.drift) {
              setState(() => paused = true);
              sync();
            }
          },
          child: viewport,
        ),
      ),
    );
    return Row(
      children: [
        Expanded(child: readingRegion),
        if (widget.drift &&
            QuantlayPresentation.of(context).allowAmbientMotion &&
            widget.children.length > 1 &&
            !MediaQuery.disableAnimationsOf(context))
          IconButton(
            tooltip: paused
                ? 'Resume updates carousel'
                : 'Pause updates carousel',
            icon: Icon(paused ? Icons.play_arrow : Icons.pause, size: 18),
            onPressed: () {
              setState(() => paused = !paused);
              sync();
            },
          ),
      ],
    );
  }
}
