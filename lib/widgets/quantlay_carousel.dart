import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'scroll_field.dart';
import '../platform/ambient_clock.dart';

/// The layout changes, but item state, motion and keyboard behavior do not.
enum QCarouselLayout { hero, centerHero, uncontained, multiAspect }

class QCarouselController {
  int index = 0;
  void Function(int)? _show;
  void show(int item) => _show?.call(item);
  void move(int direction) => show(index + direction);
}

class QCarouselSurface extends StatefulWidget {
  const QCarouselSurface({
    super.key,
    required this.builder,
    this.previewBuilder,
    this.onTap,
    this.selected,
    this.enabled = true,
    this.live = false,
    this.axis,
    this.label,
    this.unavailableReason,
    this.focusNode,
    this.onHover,
    this.onFocusChange,
    this.visualExtent,
    this.surfaceColor,
    this.selectionColor,
    this.selectedInk,
    this.cardCorners,
  });
  final Widget Function(BuildContext context, Color ink) builder;
  final Widget Function(BuildContext context, Color ink)? previewBuilder;
  final VoidCallback? onTap;
  final bool? selected;
  final bool enabled, live;
  final Axis? axis;
  final String? label, unavailableReason;
  final FocusNode? focusNode;
  final ValueChanged<bool>? onHover, onFocusChange;

  /// A sliver can paint narrower than its preserved 44px input target.
  final double? visualExtent;
  final Color? surfaceColor, selectionColor, selectedInk;

  /// A component can own its outer silhouette while retaining rail interaction.
  final BorderRadius Function(double width)? cardCorners;
  @override
  State<QCarouselSurface> createState() => _QCarouselSurfaceState();
}

class _QCarouselSurfaceState extends State<QCarouselSurface> {
  bool hover = false, focus = false, pressed = false;
  BorderRadius? lastCorners, heldCorners;
  Listenable? position;
  double? measuredExtent;
  double measuredHidden = 0;
  bool measurementScheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = _CarouselItemScope.maybeOf(context)?.position;
    if (position != next) {
      position?.removeListener(measureVisible);
      position = next;
      position?.addListener(measureVisible);
    }
    measureVisible();
  }

  // Native carousels resize the leading item but clip the trailing one. Measure
  // its real intersection so both boundaries reflow into a rounded peek. Only
  // layout/scroll changes schedule work; a resting rail has no ticker.
  void measureVisible() {
    if (measurementScheduled) return;
    measurementScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      measurementScheduled = false;
      if (!mounted) return;
      final item = _CarouselItemScope.maybeOf(context);
      final viewport = item?.viewport?.currentContext?.findRenderObject();
      final box = context.findRenderObject();
      if (viewport is! RenderBox ||
          box is! RenderBox ||
          !box.hasSize ||
          !viewport.hasSize) {
        return;
      }
      final rail = viewport.localToGlobal(Offset.zero) & viewport.size;
      final rect = box.localToGlobal(Offset.zero) & box.size;
      final axis = widget.axis ?? item!.axis;
      final full = axis == Axis.horizontal ? rect.width : rect.height;
      final intersection = rect.intersect(rail);
      final visible = math.max(
        0.0,
        axis == Axis.horizontal ? intersection.width : intersection.height,
      );
      final next = visible >= full - .5 ? null : visible;
      final hidden = math.max(
        0.0,
        axis == Axis.vertical
            ? rail.top - rect.top
            : Directionality.of(context) == TextDirection.rtl
            ? rect.right - rail.right
            : rail.left - rect.left,
      );
      if ((next == null) != (measuredExtent == null) ||
          next != null && (next - (measuredExtent ?? 0)).abs() > .5 ||
          (hidden - measuredHidden).abs() > .5) {
        setState(() {
          measuredExtent = next;
          measuredHidden = hidden;
        });
      }
    });
  }

  @override
  void dispose() {
    position?.removeListener(measureVisible);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = QuantlayCarouselTheme.of(context);
    final mechanics = t.mechanics;
    final item = _CarouselItemScope.maybeOf(context);
    final selected = widget.selected ?? item?.selected ?? false;
    final interactive =
        widget.enabled && (widget.onTap != null || item != null);
    final axis = widget.axis ?? item?.axis ?? Axis.horizontal;
    final visualExtent =
        widget.visualExtent ?? item?.visibleExtent ?? measuredExtent;
    if (item?.viewport != null) measureVisible();
    void activate() {
      item?.select();
      widget.onTap?.call();
    }

    final active = widget.enabled && (hover || focus || pressed);
    final background = widget.surfaceColor ?? t.surface;
    final edge = t.edge;
    // Both orientations share one selected state. A data row can explicitly
    // use the population tone it controls without changing navigation colour.
    final ink = widget.enabled && selected
        ? widget.selectedInk ?? t.onSelected
        : t.ink;
    final fill = !widget.enabled
        ? t.unavailable
        : selected
        ? widget.selectionColor ?? t.selected
        : background;
    return Semantics(
      label: widget.label,
      value: widget.live ? 'Live' : null,
      hint: widget.enabled ? null : widget.unavailableReason,
      selected: selected,
      button: widget.onTap != null || item != null,
      enabled: widget.enabled,
      onTap: interactive ? activate : null,
      excludeSemantics: widget.label != null,
      child: FocusableActionDetector(
        focusNode: widget.focusNode,
        enabled: interactive,
        mouseCursor: interactive
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onFocusChange: (value) {
          setState(() => focus = value);
          widget.onFocusChange?.call(value);
        },
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              if (widget.enabled) activate();
              return null;
            },
          ),
        },
        child: MouseRegion(
          onEnter: (event) {
            if (event.kind == PointerDeviceKind.touch ||
                !widget.enabled ||
                hover) {
              return;
            }
            setState(() => hover = true);
            widget.onHover?.call(true);
          },
          onExit: (_) {
            if (!hover) return;
            setState(() => hover = false);
            widget.onHover?.call(false);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: interactive ? activate : null,
            onTapDown: widget.enabled
                ? (_) => setState(() => pressed = true)
                : null,
            onTapUp: widget.enabled
                ? (_) => setState(() => pressed = false)
                : null,
            onTapCancel: () => setState(() => pressed = false),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: mechanics.target,
                minHeight: mechanics.target,
              ),
              child: LayoutBuilder(
                builder: (context, box) {
                  final extent =
                      visualExtent ??
                      (axis == Axis.horizontal ? box.maxWidth : box.maxHeight);
                  final finiteExtent = extent.isFinite ? extent : box.maxWidth;
                  var corners =
                      widget.cardCorners?.call(finiteExtent) ??
                      mechanics.corners(
                        finiteExtent,
                        selected: selected,
                        axis: axis,
                        engaged: active,
                        direction: Directionality.of(context),
                      );
                  if (item?.dragging ?? false) {
                    heldCorners ??= lastCorners ?? corners;
                    corners = heldCorners!;
                  } else {
                    heldCorners = null;
                    lastCorners = corners;
                  }
                  final showContent = axis == Axis.horizontal
                      ? finiteExtent >= mechanics.labelThreshold
                      : finiteExtent >= mechanics.target;
                  final duration = QuantlayCarouselTheme.reducedMotion(context)
                      ? Duration.zero
                      : mechanics.duration;
                  Widget surface = AnimatedContainer(
                    key: const ValueKey('carousel-item-surface'),
                    duration: duration,
                    curve: mechanics.curve,
                    decoration: BoxDecoration(
                      color: fill,
                      borderRadius: corners,
                      // A transparent border holds the same inner geometry at rest.
                      border: Border.all(
                        color: active ? edge : Colors.transparent,
                        width: mechanics.edgeWidth,
                      ),
                    ),
                    foregroundDecoration: focus || pressed
                        ? BoxDecoration(
                            borderRadius: corners,
                            border: Border.all(
                              color: edge,
                              width: mechanics.edgeWidth,
                              strokeAlign:
                                  1 +
                                  2 *
                                      mechanics.focusOffset /
                                      mechanics.edgeWidth,
                            ),
                          )
                        : null,
                    child: ClipRRect(
                      borderRadius: corners,
                      child: DefaultTextStyle.merge(
                        style: TextStyle(color: ink),
                        child: IconTheme.merge(
                          data: IconThemeData(color: ink),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              if (showContent)
                                Opacity(
                                  opacity: widget.enabled
                                      ? 1
                                      : mechanics.unavailableOpacity,
                                  child: widget.builder(context, ink),
                                )
                              else if (finiteExtent >= mechanics.emptyThreshold)
                                Opacity(
                                  opacity: widget.enabled
                                      ? 1
                                      : mechanics.unavailableOpacity,
                                  child:
                                      widget.previewBuilder?.call(
                                        context,
                                        ink,
                                      ) ??
                                      const SizedBox.shrink(),
                                )
                              else
                                const SizedBox.shrink(),
                              if (widget.live &&
                                  finiteExtent >= mechanics.emptyThreshold)
                                const PositionedDirectional(
                                  top: 6,
                                  end: 6,
                                  child: QLivePip(),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                  if (visualExtent != null) {
                    final hidden = item?.visibleExtent != null
                        ? item!.hiddenLeading
                        : measuredHidden;
                    final target = math.max(mechanics.target, visualExtent);
                    final leading = math.max(
                      0.0,
                      hidden - (target - visualExtent),
                    );
                    surface = Padding(
                      padding: axis == Axis.horizontal
                          ? EdgeInsetsDirectional.only(start: leading)
                          : EdgeInsets.only(top: leading),
                      child: Align(
                        alignment: AlignmentDirectional.topStart,
                        child: SizedBox(
                          width: axis == Axis.horizontal
                              ? target
                              : box.maxWidth,
                          height: axis == Axis.vertical
                              ? target
                              : box.maxHeight,
                          child: Align(
                            alignment: hidden > 0
                                ? AlignmentDirectional.bottomEnd
                                : AlignmentDirectional.topStart,
                            child: SizedBox(
                              width: axis == Axis.horizontal
                                  ? visualExtent
                                  : box.maxWidth,
                              height: axis == Axis.vertical
                                  ? visualExtent
                                  : box.maxHeight,
                              child: surface,
                            ),
                          ),
                        ),
                      ),
                    );
                  }
                  return surface;
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The live pip: the one mark that pulses, and only for a game in play.
class QLivePip extends StatefulWidget {
  const QLivePip({super.key, this.size = 6});
  final double size;
  @override
  State<QLivePip> createState() => _LivePipState();
}

class _LivePipState extends State<QLivePip>
    with SingleTickerProviderStateMixin {
  late final pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The reader's own reduced motion. (The carousel's flag also reads
    // accessible navigation, which the web's semantics always report, so it
    // stilled every pip for every reader.)
    if (MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled) {
      if (_ambient) {
        _ambient = false;
        AmbientClock.remove(_pulse);
      }
      pulse.stop();
      pulse.value = 1;
    } else if (AmbientClock.shared) {
      // A phone pulses on the shared ambient clock, and only on screen.
      if (!_ambient) {
        _ambient = true;
        AmbientClock.add(_pulse);
      }
    } else if (!pulse.isAnimating) {
      pulse.repeat(reverse: true);
    }
  }

  bool _ambient = false;
  void _pulse() {
    if (!mounted || !AmbientClock.onScreen(context)) return;
    pulse.value = AmbientClock.pingPong(AmbientClock.elapsed, pulse.duration!);
  }

  @override
  void dispose() {
    AmbientClock.remove(_pulse);
    pulse.dispose();
    super.dispose();
  }

  @override
  // Its own layer: a pulse redraws the pip alone.
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: FadeTransition(
        opacity: pulse.drive(Tween(begin: .45, end: 1.0)),
        child: Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: QuantlayVisualLayers.of(context).live,
            shape: BoxShape.circle,
          ),
        ),
      ),
    ),
  );
}

class _CarouselItemScope extends InheritedWidget {
  const _CarouselItemScope({
    required super.child,
    required this.selected,
    required this.axis,
    required this.select,
    required this.dragging,
    this.viewport,
    this.position,
    this.visibleExtent,
    this.hiddenLeading = 0,
  });
  final bool selected, dragging;
  final GlobalKey? viewport;
  final Listenable? position;
  final Axis axis;
  final VoidCallback select;
  final double? visibleExtent;
  final double hiddenLeading;
  static _CarouselItemScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_CarouselItemScope>();
  @override
  bool updateShouldNotify(_CarouselItemScope old) =>
      selected != old.selected ||
      dragging != old.dragging ||
      viewport != old.viewport ||
      position != old.position ||
      axis != old.axis ||
      visibleExtent != old.visibleExtent ||
      hiddenLeading != old.hiddenLeading;
}

/// Equal, hero and center-hero layouts use Material's shrinking viewport.
/// Content-sized market items use explicit extents with the same surfaces,
/// leading-edge snap, 180ms motion, and keyboard navigation.
class QCarousel extends StatefulWidget {
  const QCarousel({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.layout = QCarouselLayout.uncontained,
    this.axis = Axis.horizontal,
    this.controller,
    this.itemExtent = 240,
    this.itemExtents,
    this.minimumItemExtent = 44,
    this.itemGap,
    this.selectedIndex,
    this.onSelectionChanged,
  }) : assert(itemCount >= 0),
       assert(itemExtents == null || itemExtents.length == itemCount);
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final QCarouselLayout layout;
  final Axis axis;
  final QCarouselController? controller;
  final double itemExtent;
  final List<double>? itemExtents;

  /// Dense ruled tables can share the same scrolling and keyboard behavior.
  final double minimumItemExtent;
  final double? itemGap;
  final int? selectedIndex;
  final ValueChanged<int>? onSelectionChanged;
  @override
  State<QCarousel> createState() => _QCarouselState();
}

class _QCarouselState extends State<QCarousel> {
  final native = CarouselController(), content = ScrollController();
  final viewport = GlobalKey();
  final nodes = <int, FocusNode>{};
  final own = QCarouselController();
  QCarouselController get control => widget.controller ?? own;
  int? focused;
  int selected = 0;
  int get selection => widget.itemCount == 0
      ? 0
      : (widget.selectedIndex ?? selected).clamp(0, widget.itemCount - 1);
  bool dragging = false;
  void select(int index) {
    if (selection == index) return;
    setState(() => selected = index);
    widget.onSelectionChanged?.call(index);
  }

  QuantlayCarouselMechanics get mechanics =>
      QuantlayCarouselTheme.of(context).mechanics;
  List<double> starts = [];
  bool snapping = false;
  double nativeItemExtent = 240;
  QCarouselLayout effectiveLayout = QCarouselLayout.uncontained;
  int group = 3;
  @override
  void initState() {
    super.initState();
    control._show = show;
  }

  @override
  void didUpdateWidget(QCarousel old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      (old.controller ?? own)._show = null;
      control._show = show;
    }
  }

  @override
  void dispose() {
    control._show = null;
    native.dispose();
    content.dispose();
    for (final node in nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  Duration get duration => QuantlayCarouselTheme.reducedMotion(context)
      ? Duration.zero
      : mechanics.duration;
  void show(int index) {
    if (widget.itemCount == 0) return;
    index = index.clamp(0, widget.itemCount - 1);
    control.index = index;
    if (effectiveLayout == QCarouselLayout.multiAspect) {
      if (!content.hasClients || starts.length <= index) return;
      final target = starts[index].clamp(0.0, content.position.maxScrollExtent);
      if ((target - content.offset).abs() < .5) return;
      if (duration == Duration.zero) {
        content.jumpTo(target);
      } else {
        content.animateTo(target, duration: duration, curve: mechanics.curve);
      }
    } else if (native.hasClients) {
      if (duration == Duration.zero) {
        native.animateToItem(
          index,
          duration: const Duration(microseconds: 1),
          curve: Curves.linear,
        );
      } else {
        native.animateToItem(index, duration: duration, curve: mechanics.curve);
      }
    }
  }

  void snapToLeadingEdge() {
    final multi = effectiveLayout == QCarouselLayout.multiAspect;
    final scroll = multi ? content : native;
    if (snapping || !scroll.hasClients || widget.itemCount == 0) return;
    final position = scroll.position;
    final stride = switch (effectiveLayout) {
      QCarouselLayout.hero => position.viewportDimension * .7,
      QCarouselLayout.centerHero => position.viewportDimension * .2,
      _ => nativeItemExtent,
    };
    final index = multi
        ? starts.indexOf(
            starts.reduce(
              (a, b) =>
                  (a - position.pixels).abs() < (b - position.pixels).abs()
                  ? a
                  : b,
            ),
          )
        : (position.pixels / stride).round().clamp(0, widget.itemCount - 1);
    final target = (multi ? starts[index] : index * stride).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((target - position.pixels).abs() < .5) return;
    snapping = true;
    // ScrollPosition completes its drag/ballistic activity after dispatching
    // ScrollEnd. Defer so its final goIdle cannot cancel this shared spring.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        if (!mounted || !scroll.hasClients) return;
        control.index = index;
        if (duration == Duration.zero) {
          scroll.jumpTo(target);
        } else {
          await scroll.animateTo(
            target,
            duration: duration,
            curve: mechanics.curve,
          );
        }
      } finally {
        snapping = false;
      }
    });
  }

  void moveFocus(int direction) {
    final index = ((focused ?? control.index) + direction).clamp(
      0,
      widget.itemCount - 1,
    );
    show(index);
    select(index);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final node = nodes[index];
      (node?.descendants
                  .where((n) => n.canRequestFocus && !n.skipTraversal)
                  .firstOrNull ??
              node)
          ?.requestFocus();
    });
  }

  Widget item(
    BuildContext context,
    int i, {
    double? visibleExtent,
    double hiddenLeading = 0,
  }) => Focus(
    focusNode: nodes.putIfAbsent(i, () => FocusNode(skipTraversal: true)),
    onFocusChange: (value) {
      if (value) focused = i;
    },
    child: _CarouselItemScope(
      selected: i == selection,
      axis: widget.axis,
      dragging: dragging,
      viewport: visibleExtent == null ? viewport : null,
      position: visibleExtent == null ? native : null,
      select: () => select(i),
      visibleExtent: visibleExtent,
      hiddenLeading: hiddenLeading,
      child: Builder(builder: (context) => widget.itemBuilder(context, i)),
    ),
  );
  @override
  Widget build(BuildContext context) {
    if (widget.itemCount == 0) return const SizedBox.shrink();
    return Focus(
      onKeyEvent: (_, event) {
        if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
          return KeyEventResult.ignored;
        }
        final rtl =
            widget.axis == Axis.horizontal &&
            Directionality.of(context) == TextDirection.rtl;
        final back = widget.axis == Axis.horizontal
            ? (rtl
                  ? LogicalKeyboardKey.arrowRight
                  : LogicalKeyboardKey.arrowLeft)
            : LogicalKeyboardKey.arrowUp;
        final next = widget.axis == Axis.horizontal
            ? (rtl
                  ? LogicalKeyboardKey.arrowLeft
                  : LogicalKeyboardKey.arrowRight)
            : LogicalKeyboardKey.arrowDown;
        if (event.logicalKey != back && event.logicalKey != next) {
          return KeyEventResult.ignored;
        }
        moveFocus(
          (event.logicalKey == back ? -1 : 1) *
              (HardwareKeyboard.instance.isShiftPressed ? group : 1),
        );
        return KeyEventResult.handled;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (event) {
          if (event.depth != 0) return false;
          if (event is ScrollStartNotification &&
              event.dragDetails != null &&
              !dragging) {
            setState(() => dragging = true);
          } else if (event is ScrollEndNotification) {
            if (dragging) setState(() => dragging = false);
            snapToLeadingEdge();
          }
          return false;
        },
        child: LayoutBuilder(
          key: viewport,
          builder: (context, bounds) {
            final extent = widget.axis == Axis.horizontal
                ? bounds.maxWidth
                : bounds.maxHeight;
            final itemGap = widget.itemGap ?? mechanics.gap;
            group = math.max(1, (extent / widget.itemExtent).floor());
            // A phone always gives the next item a visible 16px entrance.
            final narrow =
                widget.axis == Axis.horizontal &&
                MediaQuery.sizeOf(context).width < 768;
            final layout = narrow ? QCarouselLayout.uncontained : widget.layout;
            effectiveLayout = layout;
            final behavior = ScrollConfiguration.of(context).copyWith(
              dragDevices: {
                PointerDeviceKind.touch,
                PointerDeviceKind.mouse,
                PointerDeviceKind.trackpad,
                PointerDeviceKind.stylus,
              },
            );
            if (layout == QCarouselLayout.multiAspect) {
              starts = [];
              double cursor = 0;
              final widths = [
                for (var i = 0; i < widget.itemCount; i++)
                  math.max(
                    widget.minimumItemExtent,
                    widget.itemExtents?[i] ?? widget.itemExtent,
                  ),
              ];
              for (final width in widths) {
                starts.add(cursor);
                cursor += width + itemGap;
              }
              return QScrollPolicy(
                kind: QScrollKind.custom,
                child: ScrollConfiguration(
                  behavior: behavior,
                  child: AnimatedBuilder(
                    animation: content,
                    builder: (context, _) => SingleChildScrollView(
                      controller: content,
                      scrollDirection: widget.axis,
                      child: Flex(
                        direction: widget.axis,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < widget.itemCount; i++) ...[
                            if (i > 0)
                              SizedBox(
                                width: widget.axis == Axis.horizontal
                                    ? itemGap
                                    : 0,
                                height: widget.axis == Axis.vertical
                                    ? itemGap
                                    : 0,
                              ),
                            SizedBox(
                              width: widget.axis == Axis.horizontal
                                  ? widths[i]
                                  : bounds.maxWidth,
                              height: widget.axis == Axis.vertical
                                  ? widths[i]
                                  : bounds.maxHeight,
                              child: item(
                                context,
                                i,
                                visibleExtent: math.max(
                                  0.0,
                                  math.min(
                                        widths[i],
                                        extent -
                                            (starts[i] -
                                                (content.hasClients
                                                    ? content.offset
                                                    : 0)),
                                      ) -
                                      math.max(
                                        0.0,
                                        (content.hasClients
                                                ? content.offset
                                                : 0) -
                                            starts[i],
                                      ),
                                ),
                                hiddenLeading: math.max(
                                  0.0,
                                  (content.hasClients ? content.offset : 0) -
                                      starts[i],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }
            final ringSpace = mechanics.edgeWidth + mechanics.focusOffset;
            final padding = widget.axis == Axis.horizontal
                ? EdgeInsets.symmetric(
                    horizontal: itemGap / 2,
                    vertical: ringSpace,
                  )
                : EdgeInsets.symmetric(
                    horizontal: ringSpace,
                    vertical: itemGap / 2,
                  );
            // CarouselView's lazy builders bypass its per-item Material/padding
            // wrapper. Own this inset so every layout uses the same gap and
            // leaves room for the offset keyboard ring.
            Widget nativeItem(BuildContext context, int index) =>
                Padding(padding: padding, child: item(context, index));
            Widget rail;
            if (layout == QCarouselLayout.hero ||
                layout == QCarouselLayout.centerHero) {
              rail = CarouselView.weightedBuilder(
                controller: native,
                scrollDirection: widget.axis,
                flexWeights: layout == QCarouselLayout.hero
                    ? const [7, 2, 1]
                    : const [1, 3, 1],
                itemCount: widget.itemCount,
                itemBuilder: nativeItem,
                itemSnapping: false,
                shrinkExtent: mechanics.target + itemGap,
                padding: padding,
                backgroundColor: Colors.transparent,
                elevation: 0,
                shape: const RoundedRectangleBorder(),
                itemClipBehavior: Clip.none,
                enableSplash: false,
                onIndexChanged: (i) => control.index = i,
              );
            } else {
              final itemExtent = widget.axis == Axis.vertical
                  ? math.max(
                      mechanics.target + itemGap,
                      extent / mechanics.verticalItems,
                    )
                  : narrow
                  ? math.min(
                      widget.itemExtent,
                      math.max(
                        mechanics.target + itemGap,
                        extent - mechanics.peek - itemGap / 2,
                      ),
                    )
                  : widget.itemExtent;
              nativeItemExtent = itemExtent;
              rail = CarouselView.builder(
                controller: native,
                scrollDirection: widget.axis,
                itemExtent: itemExtent,
                itemCount: widget.itemCount,
                itemBuilder: nativeItem,
                itemSnapping: false,
                shrinkExtent: mechanics.target + itemGap,
                padding: padding,
                backgroundColor: Colors.transparent,
                elevation: 0,
                shape: const RoundedRectangleBorder(),
                itemClipBehavior: Clip.none,
                enableSplash: false,
                onIndexChanged: (i) => control.index = i,
              );
            }
            return QScrollPolicy(
              kind: QScrollKind.custom,
              child: ScrollConfiguration(behavior: behavior, child: rail),
            );
          },
        ),
      ),
    );
  }
}

/// Calendar rails keep their own grouped geometry. A partial card becomes a
/// complete small silhouette while its full-height slot stays in place.
class QCarouselPeek extends StatelessWidget {
  const QCarouselPeek({
    super.key,
    required this.child,
    required this.hiddenLeading,
    required this.visibleExtent,
    required this.label,
    required this.onTap,
    this.preview = const SizedBox.shrink(),
    this.selected = false,
    this.enabled = true,
    this.live = false,
  });
  final Widget child, preview;
  final double hiddenLeading, visibleExtent;
  final String label;
  final VoidCallback? onTap;
  final bool selected, enabled, live;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final partial = visibleExtent > 0 && visibleExtent < box.maxWidth - .5;
      final visualWidth = partial ? visibleExtent : box.maxWidth;
      final target = QuantlayCarouselTheme.of(context).mechanics.target;
      final targetWidth = math.max(target, visualWidth);
      final leading = partial
          ? math.max(0.0, hiddenLeading - math.max(0.0, target - visibleExtent))
          : 0.0;
      // Reflow the existing card, including its image, within the visible slot.
      // Keep one child and one focus target throughout the transition.
      return SizedBox(
        width: box.maxWidth,
        child: Padding(
          padding: EdgeInsetsDirectional.only(start: leading),
          child: Align(
            alignment: AlignmentDirectional.topStart,
            heightFactor: 1,
            child: SizedBox(
              width: targetWidth,
              child: Semantics(
                label: partial ? label : null,
                button: partial ? true : null,
                enabled: partial ? enabled : null,
                selected: partial ? selected : null,
                onTap: partial && enabled ? onTap : null,
                excludeSemantics: partial,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onTap: partial && enabled ? onTap : null,
                  child: Align(
                    alignment: hiddenLeading > 0
                        ? AlignmentDirectional.topEnd
                        : AlignmentDirectional.topStart,
                    heightFactor: 1,
                    child: SizedBox(width: visualWidth, child: child),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
