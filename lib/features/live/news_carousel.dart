import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

/// A manual news rail: its height follows the headlines, and changing the
/// selected news scope starts at the first story. Incoming reports never drift.
class NewsCarousel extends StatefulWidget {
  const NewsCarousel({
    super.key,
    required this.heading,
    required this.filters,
    required this.children,
    this.actions,
    this.empty,
    this.resetKey,
  });
  final Widget heading, filters;
  final Widget? actions, empty;
  final List<Widget> children;
  final Object? resetKey;
  @override
  State<NewsCarousel> createState() => _NewsCarouselState();
}

class _NewsCarouselState extends State<NewsCarousel> {
  final scroll = ScrollController();
  bool previous = false, next = false;
  double step = 360;

  @override
  void initState() {
    super.initState();
    scroll.addListener(sync);
  }

  void sync() {
    if (!mounted ||
        !scroll.hasClients ||
        !scroll.position.hasContentDimensions) {
      return;
    }
    final canPrevious = scroll.position.extentBefore > 1;
    final canNext = scroll.position.extentAfter > 1;
    if (previous != canPrevious || next != canNext) {
      setState(() {
        previous = canPrevious;
        next = canNext;
      });
    }
  }

  @override
  void didUpdateWidget(NewsCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.resetKey != widget.resetKey) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && scroll.hasClients) scroll.jumpTo(0);
      });
    }
  }

  void move(int direction) {
    if (!scroll.hasClients) return;
    final offset = (scroll.offset + step * direction).clamp(
      0.0,
      scroll.position.maxScrollExtent,
    );
    if (MediaQuery.disableAnimationsOf(context)) {
      scroll.jumpTo(offset);
    } else {
      scroll.animateTo(
        offset,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 8,
        children: [
          Wrap(
            spacing: 20,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(header: true, child: widget.heading),
              widget.filters,
            ],
          ),
          Wrap(
            spacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (widget.actions != null) widget.actions!,
              if (widget.children.length > 1) ...[
                IconButton(
                  tooltip: 'Previous news',
                  onPressed: previous ? () => move(-1) : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                IconButton(
                  tooltip: 'Next news',
                  onPressed: next ? () => move(1) : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ],
          ),
        ],
      ),
      if (widget.children.isEmpty)
        ?widget.empty
      else
        LayoutBuilder(
          builder: (context, bounds) {
            final scale = MediaQuery.textScalerOf(context).scale(1);
            final width = (bounds.maxWidth * .42).clamp(
              300.0 * scale,
              420.0 * scale,
            );
            step = width + 24;
            WidgetsBinding.instance.addPostFrameCallback((_) => sync());
            final behavior = ScrollConfiguration.of(context);
            return NotificationListener<ScrollMetricsNotification>(
              onNotification: (_) {
                sync();
                return false;
              },
              child: ScrollConfiguration(
                behavior: behavior.copyWith(
                  dragDevices: {
                    ...behavior.dragDevices,
                    PointerDeviceKind.mouse,
                  },
                ),
                child: SingleChildScrollView(
                  key: const ValueKey('news-carousel-scroll'),
                  controller: scroll,
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 24,
                    children: [
                      for (final child in widget.children)
                        SizedBox(width: width, child: child),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
    ],
  );
}
