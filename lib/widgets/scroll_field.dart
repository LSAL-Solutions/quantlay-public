import '../layout/compact_layout.dart';

import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../platform/device.dart';
import '../theme.dart';
import 'section_index.dart';
import 'sticky_header.dart';

export '../theme/quantlay_scroll_theme.dart' show QScrollExpression;

/// Select a family at a component boundary. The next scrollable consumes it;
/// nested scrollables then infer their own family. Counted expressions require
/// actual section keys. A custom rail keeps its existing measured field.
class QScrollPolicy extends InheritedWidget {
  const QScrollPolicy({
    super.key,
    required super.child,
    this.kind = QScrollKind.automatic,
    this.expression,
    this.sections = const [],
  }) : assert(
         expression != QScrollExpression.sections &&
                 expression != QScrollExpression.nodes ||
             sections.length > 0,
       );
  final QScrollKind kind;
  final QScrollExpression? expression;
  final List<GlobalKey> sections;
  static QScrollPolicy? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<QScrollPolicy>();
  @override
  bool updateShouldNotify(QScrollPolicy oldWidget) =>
      kind != oldWidget.kind ||
      expression != oldWidget.expression ||
      sections != oldWidget.sections;
}

/// Installed once on MaterialApp. New lists, pages, tables and sheets inherit
/// the measured boundary, including scrollbars, wheel, touch and keyboard input.
/// A page's own scroll: the platform's at its foot, held at its head (owner
/// 2026-10-17: "we do not have a pull down update feature so can we cancel
/// that"): there is nothing to pull down for, so nothing is shown above the
/// page, the game's scene included.
class QPagePhysics extends ScrollPhysics {
  const QPagePhysics({super.parent});

  @override
  QPagePhysics applyTo(ScrollPhysics? ancestor) =>
      QPagePhysics(parent: buildParent(ancestor));

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) {
    final top = position.minScrollExtent;
    // Pulling down at the head goes no further.
    if (value < position.pixels && position.pixels <= top) {
      return value - position.pixels;
    }
    if (value < top && top < position.pixels) return value - top;
    return super.applyBoundaryConditions(position, value);
  }
}

class QuantlayScrollBehavior extends MaterialScrollBehavior {
  const QuantlayScrollBehavior();
  @override
  Set<PointerDeviceKind> get dragDevices => const {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };
  // The physics are the platform's own (the Material default): a bounce
  // at the edges on iOS and macOS, a clamp elsewhere. Where the content
  // bounces the measured field's elastic band has nothing to show, since
  // no overscroll is reported there; the bounce is that motion.

  /// No platform scrollbar: the measured field is the site's one scroll
  /// treatment, and a default bar beside it reads as a second scroller.
  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    final policy = QScrollPolicy.maybeOf(context);
    final scrollable = context.widget;
    final physics =
        details.physics ??
        (scrollable is Scrollable ? scrollable.physics : null);
    // A fixed layout sometimes uses a scroll view as a clipping container.
    // Reserving a band there would create overflow that cannot be reached.
    // Paged components and custom fields already express their own position.
    if (policy?.kind == QScrollKind.custom ||
        details.controller is PageController ||
        physics?.allowUserScrolling == false) {
      return QScrollPolicy(child: child);
    }
    final axis = axisDirectionToAxis(details.direction);
    final nested = Scrollable.maybeOf(context, axis: axis) != null;
    final kind = policy?.kind != null && policy!.kind != QScrollKind.automatic
        ? policy.kind
        : axis == Axis.horizontal
        ? QScrollKind.rail
        : nested
        ? QScrollKind.panel
        : QScrollKind.page;
    return QScrollField(
      automatic: true,
      // The behavior is handed the scroll's own element: the field stands
      // around it, so it cannot find it by looking up.
      scrollable: context is StatefulElement && context.state is ScrollableState
          ? context.state as ScrollableState
          : null,
      axis: axis,
      kind: kind,
      extent: QuantlayScrollTheme.of(context)
          .extent(kind, compact: context.qlSpacing.compact),
      expression:
          policy?.expression ??
          QuantlayScrollTheme.of(context).expression(kind),
      sections: policy?.sections ?? const [],
      child: QScrollPolicy(child: child),
    );
  }
}

/// Measured chapter positions. Counted forms are only available when callers
/// register the real sections, never from an estimated page length.
@immutable
class QScrollChapters {
  const QScrollChapters(
    this.count,
    this.current,
    this.ahead, {
    this.before = 0,
  });
  final int count, current, ahead;

  /// Sections already scrolled past: the on-screen run starts after them
  /// and ends before the ones still ahead.
  final int before;
  factory QScrollChapters.fromOffsets(List<double> offsets, ScrollMetrics m) {
    // A counted list's offsets arrive in order; anything else is sorted.
    var sorted = offsets;
    for (var i = 1; i < offsets.length; i++) {
      if (offsets[i] < offsets[i - 1]) {
        sorted = [...offsets]..sort();
        break;
      }
    }
    // The first offset from which [test] holds; it holds from there on, so
    // every scroll frame reads a long list by binary search.
    int from(bool Function(double v) test) {
      var low = 0, high = sorted.length;
      while (low < high) {
        final mid = (low + high) >> 1;
        if (test(sorted[mid])) {
          high = mid;
        } else {
          low = mid + 1;
        }
      }
      return low;
    }

    // A section takes over when its top crosses the reading line, a fifth
    // of the way down. Two kinds never cross it on their own: sections side
    // by side (one top for the row) and the short ones at the foot that the
    // page cannot lift that far. Each such group shares the scroll that
    // follows its first member evenly, so the index walks through every
    // section instead of leaping to the last of a row or of the page.
    final line = m.viewportDimension * .2, end = m.maxScrollExtent;
    final n = sorted.length;
    var current = from((v) => v - line > m.pixels) - 1;
    final reachable = from((v) => v - line > end);
    final lead = current >= 0
        ? from((v) => v >= sorted[current] - .5)
        : reachable == 0 && n > 0 && m.pixels > m.minScrollExtent
        ? 0
        : -1;
    if (lead >= 0 && end > m.minScrollExtent) {
      final last = current + 1 >= reachable ? n - 1 : current;
      final from0 = lead == 0 && current < 0
          ? m.minScrollExtent
          : math.max(m.minScrollExtent, sorted[lead] - line);
      final until = last == n - 1 && current + 1 >= reachable
          ? end
          : sorted[current + 1] - line;
      final size = last - lead + 1;
      if (size > 1 && until > from0) {
        current =
            lead +
            math.min(size - 1, ((m.pixels - from0) / (until - from0) * size).floor());
      }
    }
    return QScrollChapters(
      n,
      current,
      n - from((v) => v >= m.pixels + m.viewportDimension),
      before: from((v) => v >= m.pixels - 1),
    );
  }
  @override
  bool operator ==(Object other) =>
      other is QScrollChapters &&
      count == other.count &&
      current == other.current &&
      ahead == other.ahead &&
      before == other.before;
  @override
  int get hashCode => Object.hash(count, current, ahead, before);
}

/// A measured boundary behind a normal scroll region. It never substitutes for
/// a scrollbar, takes focus, handles a gesture, or invents a section count.
/// Its reserved strip keeps the field out of copy and plotted data.
class QScrollField extends StatefulWidget {
  const QScrollField({
    super.key,
    required this.child,
    this.axis = Axis.vertical,
    this.extent = 28,
    this.expression = QScrollExpression.sag,
    this.sections = const [],
    this.offsets,
    this.lit,
    this.litInk,
    this.jumps = false,
    this.automatic = false,
    this.kind = QScrollKind.automatic,
    this.scrollable,
  }) : assert(
         expression != QScrollExpression.sections &&
                 expression != QScrollExpression.nodes ||
             sections.length > 0 ||
             (offsets != null && offsets.length > 0),
       );
  final Widget child;
  final bool automatic;
  final QScrollKind kind;

  /// The scroll an automatic field stands around, given by the scroll
  /// behavior. The field sits above the scroll's own scope, so the page's
  /// sections count against this, not against a lookup from the field.
  final ScrollableState? scrollable;
  final Axis axis;
  final double extent;
  final QScrollExpression expression;
  final List<GlobalKey> sections;

  /// A counted list with known extents (a lazy list of fixed rows) names
  /// its sections by offset instead of by key, so every node is real even
  /// when its row is not built yet.
  final List<double>? offsets;

  /// The node that is the one driving the page (a selected row): drawn in
  /// [litInk], the data ink unless the caller names it.
  final int? lit;
  final Color? litInk;

  /// A counted rail the reader can use: a tap or click on it goes to the
  /// node under it, so the rail is never something only a pointer's hover
  /// could read. Off for a measured boundary that only reports.
  final bool jumps;
  @override
  State<QScrollField> createState() => _QScrollFieldState();
}

class _QScrollFieldState extends State<QScrollField>
    with SingleTickerProviderStateMixin {
  final remaining = ValueNotifier<double?>(null);

  /// A page's own scroll field indexes the page, on every page of the site:
  /// the page's sections register here, and the index stands outside the
  /// content's edge, in this field's band (or a phone's margin).
  late final pageSections = QPageSections()..addListener(sectionsChanged);
  int sectionCount = 0;

  /// Ticks whenever the page's own scroll changes size (a section opens or
  /// closes, the window resizes), so the track measures its sections again
  /// without waiting for a scroll.
  final pageSize = ValueNotifier<int>(0);
  late final pageMoves = Listenable.merge([remaining, pageSize]);

  /// The page's own field: the automatic one around a page's scroll, or one
  /// a page builds around its scroll view by hand (a vertical field with no
  /// counted rows).
  bool get indexes =>
      (widget.automatic && widget.kind == QScrollKind.page) ||
      (!widget.automatic &&
          widget.kind == QScrollKind.automatic &&
          widget.axis == Axis.vertical &&
          widget.offsets == null);

  /// A field built by hand sits above the page's scroll; it finds it once
  /// laid out, and only then do the page's sections count.
  ScrollableState? pageScroll;
  void findPageScroll() {
    if (!mounted || widget.automatic || !indexes) return;
    ScrollableState? first;
    void visit(Element element) {
      if (first != null) return;
      if (element is StatefulElement && element.state is ScrollableState) {
        first = element.state as ScrollableState;
        return;
      }
      element.visitChildren(visit);
    }

    (context as Element).visitChildren(visit);
    if (first != pageScroll) setState(() => pageScroll = first);
  }
  void sectionsChanged() {
    final count = pageSections.keys.length;
    if (mounted && count != sectionCount) setState(() => sectionCount = count);
  }
  final chapters = ValueNotifier<QScrollChapters?>(null);
  late final elastic = AnimationController(
    vsync: this,
    duration: QuantlayScrollTheme.release,
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    elastic.duration = QuantlayScrollTheme.of(context).mechanics.release;
    if (QuantlayCarouselTheme.reducedMotion(context)) {
      elastic.stop();
      elastic.value = 0;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => findPageScroll());
  }

  @override
  void didUpdateWidget(QScrollField old) {
    super.didUpdateWidget(old);
    WidgetsBinding.instance.addPostFrameCallback((_) => findPageScroll());
  }

  bool relevant(ScrollMetrics m, int depth) =>
      depth == 0 && m.axis == widget.axis;

  /// The scroll the rail reads, from its notifications, for a jump.
  ScrollPosition? position;
  void follow(BuildContext? context) {
    if (!widget.jumps || context == null) return;
    position = Scrollable.maybeOf(context)?.position ?? position;
  }

  /// A tap on the rail goes to the node nearest it: to the first row of the
  /// run that node stands for, or to its section.
  void jump(Offset at, Size size) {
    final data = chapters.value;
    if (data == null || data.count == 0) return;
    final nodes = QScrollFieldPainter.nodes(
      data,
      size,
      QuantlayScrollTheme.of(context).mechanics,
    );
    if (nodes.isEmpty) return;
    final along = widget.axis == Axis.vertical ? at.dy : at.dx;
    final (row, _) = nodes.reduce(
      (a, b) => (a.$2 - along).abs() <= (b.$2 - along).abs() ? a : b,
    );
    final reduced = QuantlayCarouselTheme.reducedMotion(context);
    final offsets = widget.offsets;
    if (offsets != null && row < offsets.length) {
      final p = position;
      if (p == null || !p.hasContentDimensions) return;
      final target = ([...offsets]..sort())[row].clamp(
        p.minScrollExtent,
        p.maxScrollExtent,
      );
      if (reduced) {
        p.jumpTo(target);
      } else {
        p.animateTo(
          target,
          duration: QuantlayCarouselTheme.duration,
          curve: QuantlayCarouselTheme.curve,
        );
      }
    } else if (row < widget.sections.length) {
      final target = widget.sections[row].currentContext;
      if (target == null) return;
      Scrollable.ensureVisible(
        target,
        duration: reduced ? Duration.zero : QuantlayCarouselTheme.duration,
        curve: QuantlayCarouselTheme.curve,
      );
    }
  }

  void measure(ScrollMetrics m) {
    if (widget.offsets != null && widget.offsets!.isNotEmpty) {
      chapters.value = QScrollChapters.fromOffsets(widget.offsets!, m);
    } else if (widget.sections.isNotEmpty) {
      final offsets = <double>[];
      for (final key in widget.sections) {
        final target = key.currentContext?.findRenderObject();
        if (target is! RenderBox || !target.attached || !target.hasSize) {
          continue;
        }
        final viewport = RenderAbstractViewport.maybeOf(target);
        if (viewport != null) {
          offsets.add(viewport.getOffsetToReveal(target, 0).offset);
        }
      }
      chapters.value = offsets.length == widget.sections.length
          ? QScrollChapters.fromOffsets(offsets, m)
          : null;
    }
    // No fabricated end marker for a region that never had any overflow.
    remaining.value = m.maxScrollExtent > m.minScrollExtent + 1
        ? ((m.maxScrollExtent - m.pixels) /
                  (m.maxScrollExtent - m.minScrollExtent))
              .clamp(0.0, 1.0)
        : null;
  }

  bool scroll(ScrollNotification n) {
    if (!relevant(n.metrics, n.depth)) return false;
    follow(n.context);
    // A scroll can start inside layout: content shrinks under a settled
    // position and the viewport goes ballistic back into range. The rail's
    // listeners cannot rebuild in that frame, so it measures once it is drawn.
    if (WidgetsBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      final metrics = n.metrics;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) measure(metrics);
      });
    } else {
      measure(n.metrics);
    }
    if (n is OverscrollNotification &&
        n.metrics.extentAfter <= 1 &&
        !QuantlayCarouselTheme.reducedMotion(context)) {
      elastic.stop();
      elastic.value =
          (elastic.value +
                  n.overscroll.abs() /
                      QuantlayScrollTheme.of(context).mechanics.pullDistance)
              .clamp(0.0, 1.0);
    } else if (n is ScrollEndNotification && elastic.value > 0) {
      elastic.animateBack(0, curve: Curves.easeOutCubic);
    }
    return false;
  }

  @override
  void dispose() {
    pageSections.dispose();
    pageSize.dispose();
    remaining.dispose();
    chapters.dispose();
    elastic.dispose();
    super.dispose();
  }

  /// The page's sections register beneath this field, and only those that
  /// scroll with the page itself.
  Widget scoped(Widget child) => indexes
      ? QSectionIndexScope(
          sections: pageSections,
          scrollable: widget.automatic
              ? widget.scrollable ?? Scrollable.maybeOf(context)
              : pageScroll,
          child: child,
        )
      : child;

  @override
  Widget build(BuildContext context) {
    if (QCompact.of(context) &&
        QuantlayScrollTheme.of(context).hideCompactPageField &&
        (widget.kind == QScrollKind.automatic ||
            widget.kind == QScrollKind.page)) {
      final page = QScrollPolicy(
        kind: QScrollKind.custom,
        child: scoped(widget.child),
      );
      if (!indexes) return page;
      // A phone keeps no band: the track stands in the page's margin,
      // outside the cards (the dock and its pill keep inside the margins),
      // centred down the page between equal insets that clear whatever
      // pins over the page and the home indicator.
      // A jump lands beneath that pinned chrome: the collapsed title, and
      // on Games the game strip under it.
      final pinned = math.max(
        QCompactCollapsedTitle.height,
        QPinInset.of(context),
      );
      final ends =
          math.max(pinned, MediaQuery.paddingOf(context).bottom) + 8;
      return Stack(
        children: [
          NotificationListener<ScrollMetricsNotification>(
            onNotification: (n) {
              if (relevant(n.metrics, n.depth)) pageSize.value++;
              return false;
            },
            child: page,
          ),
          // A full target wide, drawn in the margin: the part over the
          // content only scrubs after a press and hold.
          Positioned(
            right: 0,
            top: ends,
            bottom: ends,
            width: QSectionIndex.width,
            child: QSectionIndex(
              sections: pageSections,
              inset: pinned,
              scroll: pageSize,
              edge: QCompact.margin,
            ),
          ),
        ],
      );
    }
    final index = indexes && sectionCount >= 2;
    return NotificationListener<ScrollMetricsNotification>(
          onNotification: (n) {
            if (relevant(n.metrics, n.depth)) {
              follow(n.context);
              measure(n.metrics);
              pageSize.value++;
            }
            return false;
          },
          child: NotificationListener<ScrollNotification>(
            onNotification: scroll,
            child: _ScrollFieldLayout(
              nodes: index || widget.expression == QScrollExpression.nodes,
              // Under a finger the index's band is a full target wide.
              extent: indexes
                  ? QDevice.atLeast(widget.extent)
                  : widget.extent,
              automatic: widget.automatic,
              direction: Directionality.of(context),
              children: [
                scoped(
                  widget.automatic
                      ? widget.child
                      : QScrollPolicy(
                          kind: QScrollKind.custom,
                          child: widget.child,
                        ),
                ),
                if (index)
                  // The track runs the band's length: its segments are the
                  // page's sections at their share of it.
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: QSectionIndex(
                      sections: pageSections,
                      scroll: pageMoves,
                    ),
                  )
                else
                IgnorePointer(
                  ignoring: !widget.jumps,
                  child: ExcludeSemantics(
                    child: RepaintBoundary(
                      child: AnimatedBuilder(
                        animation: Listenable.merge([
                          remaining,
                          elastic,
                          chapters,
                        ]),
                        builder: (context, _) => _RailTaps(
                          jumps: widget.jumps,
                          onTap: jump,
                          child: CustomPaint(
                          key: const ValueKey('measured-scroll-field'),
                          painter: QScrollFieldPainter(
                            mechanics: QuantlayScrollTheme.of(context)
                                .mechanics,
                            remaining: remaining.value,
                            chapters: chapters.value,
                            expression: widget.expression,
                            stretch: elastic.value,
                            axis: widget.axis,
                            direction: Directionality.of(context),
                            ink: context.qlScheme.onSurfaceVariant,
                            terminal: QuantlaySurfaces.of(context).focus,
                            lit: widget.lit,
                            litInk:
                                widget.litInk ??
                                QuantlayVisualLayers.of(context).litData,
                            counted: widget.offsets != null,
                          ),
                        ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
  }
}

/// The rail's own taps: a click or a tap goes to the node beneath it. A rail
/// that only reports passes every pointer through.
class _RailTaps extends StatelessWidget {
  const _RailTaps({
    required this.jumps,
    required this.onTap,
    required this.child,
  });
  final bool jumps;
  final void Function(Offset at, Size size) onTap;
  final Widget child;
  @override
  Widget build(BuildContext context) => !jumps
      ? child
      : MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            key: const ValueKey('scroll-field-jump'),
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) {
              final box = context.findRenderObject();
              if (box is RenderBox && box.hasSize) {
                onTap(d.localPosition, box.size);
              }
            },
            child: child,
          ),
        );
}

/// Measure content first and reserve its field outside the readable region.
/// Unlike LayoutBuilder this can answer a popup menu's intrinsic-size query
/// without speculatively rebuilding any widgets during layout.
class _ScrollFieldLayout extends MultiChildRenderObjectWidget {
  const _ScrollFieldLayout({
    required this.nodes,
    required this.extent,
    required this.automatic,
    required this.direction,
    required super.children,
  });
  final bool nodes, automatic;
  final double extent;
  final TextDirection direction;
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _ScrollFieldBox(nodes, extent, automatic, direction);
  @override
  void updateRenderObject(BuildContext context, _ScrollFieldBox box) =>
      box.update(nodes, extent, automatic, direction);
}

class _ScrollFieldData extends ContainerBoxParentData<RenderBox> {}

class _ScrollFieldBox extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ScrollFieldData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ScrollFieldData> {
  _ScrollFieldBox(this.nodes, this.extent, this.automatic, this.direction);
  bool nodes, automatic;
  double extent;
  TextDirection direction;
  void update(
    bool nextNodes,
    double nextExtent,
    bool nextAutomatic,
    TextDirection nextDirection,
  ) {
    if (nodes == nextNodes &&
        extent == nextExtent &&
        automatic == nextAutomatic &&
        direction == nextDirection) {
      return;
    }
    nodes = nextNodes;
    extent = nextExtent;
    automatic = nextAutomatic;
    direction = nextDirection;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ScrollFieldData) {
      child.parentData = _ScrollFieldData();
    }
  }

  double fittedExtent(BoxConstraints box) {
    final available = nodes ? box.maxWidth : box.maxHeight;
    // Every short rail retains its 44px interaction band.
    return automatic && available.isFinite
        ? math.min(extent, math.max(0.0, available - 44))
        : extent;
  }

  EdgeInsets insets(double value) => nodes
      ? (direction == TextDirection.rtl
            ? EdgeInsets.only(left: value)
            : EdgeInsets.only(right: value))
      : EdgeInsets.only(bottom: value);
  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final padding = insets(fittedExtent(constraints));
    final content = firstChild!.getDryLayout(constraints.deflate(padding));
    return constraints.constrain(
      Size(
        content.width + padding.horizontal,
        content.height + padding.vertical,
      ),
    );
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      firstChild!.getMinIntrinsicWidth(
        nodes ? height : math.max(0, height - extent),
      ) +
      (nodes ? extent : 0);
  @override
  double computeMaxIntrinsicWidth(double height) =>
      firstChild!.getMaxIntrinsicWidth(
        nodes ? height : math.max(0, height - extent),
      ) +
      (nodes ? extent : 0);
  @override
  double computeMinIntrinsicHeight(double width) =>
      firstChild!.getMinIntrinsicHeight(
        nodes ? math.max(0, width - extent) : width,
      ) +
      (nodes ? 0 : extent);
  @override
  double computeMaxIntrinsicHeight(double width) =>
      firstChild!.getMaxIntrinsicHeight(
        nodes ? math.max(0, width - extent) : width,
      ) +
      (nodes ? 0 : extent);
  @override
  void performLayout() {
    final content = firstChild!, field = lastChild!;
    final band = fittedExtent(constraints), padding = insets(band);
    content.layout(constraints.deflate(padding), parentUsesSize: true);
    size = constraints.constrain(
      Size(
        content.size.width + padding.horizontal,
        content.size.height + padding.vertical,
      ),
    );
    (content.parentData! as _ScrollFieldData).offset = padding.topLeft;
    field.layout(
      BoxConstraints.tight(
        nodes ? Size(band, size.height) : Size(size.width, band),
      ),
    );
    (field.parentData! as _ScrollFieldData).offset = nodes
        ? Offset(direction == TextDirection.rtl ? 0 : size.width - band, 0)
        : Offset(0, size.height - band);
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// Zero remaining is a flat boundary (vertical) or one landed tail (horizontal).
/// Every other frame is calculated from the scroll position, with no idle clock.
class QScrollFieldPainter extends CustomPainter {
  const QScrollFieldPainter({
    required this.remaining,
    required this.stretch,
    required this.axis,
    required this.direction,
    required this.ink,
    required this.terminal,
    this.chapters,
    this.expression = QScrollExpression.sag,
    this.mechanics = const QuantlayScrollMechanics(),
    this.lit,
    this.litInk,
    this.counted = false,
  });
  final double? remaining;
  final QScrollChapters? chapters;

  /// The lit node and its ink: the row driving the page, when one is.
  final int? lit;
  final Color? litInk;

  /// A counted list (sections named by offset): the run in the focus ink is
  /// what is on screen and the rail stops flat at the end, with no chapter
  /// mark.
  final bool counted;
  final QScrollExpression expression;
  final double stretch;
  final Axis axis;
  final TextDirection direction;
  final Color ink, terminal;
  final QuantlayScrollMechanics mechanics;
  double get sag =>
      (remaining ?? 0) * mechanics.sag + stretch * mechanics.stretch;
  @override
  void paint(Canvas canvas, Size size) {
    final rest = remaining;
    if (rest == null || size.isEmpty) return;
    if ((expression == QScrollExpression.sections ||
            expression == QScrollExpression.nodes) &&
        chapters != null) {
      paintChapters(canvas, size, chapters!);
      return;
    }
    if (expression == QScrollExpression.tail) {
      paintTail(canvas, size, rest);
      return;
    }
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (direction == TextDirection.rtl && axis == Axis.horizontal) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = mechanics.stroke;
    final rows = math.max(2, mechanics.rows);
    for (var i = 0; i < rows; i++) {
      paint.color = ink.withValues(alpha: .09 + .045 * i);
      final row = i / (rows - 1);
      final path = Path();
      if (axis == Axis.vertical) {
        final y = 3 + row * size.height * .47;
        final depth = sag * size.height * row;
        path.moveTo(0, y);
        path.cubicTo(
          size.width * .28,
          y + depth,
          size.width * .72,
          y + depth,
          size.width,
          y,
        );
      } else {
        final start = size.height * (.35 + row * .20);
        final end = size.height * .68 + (row - .5) * size.height * rest;
        final x = size.width * (rest > .001 ? 1.05 : .96);
        path.moveTo(0, start);
        path.cubicTo(size.width * .35, start, size.width * .68, end, x, end);
      }
      canvas.drawPath(path, paint);
    }
    if (rest <= .001) {
      canvas.drawCircle(
        axis == Axis.vertical
            ? Offset(size.width * .5, 3 + size.height * .47)
            : Offset(size.width * .96, size.height * .68),
        math.min(2.5, size.height * .12),
        Paint()..color = terminal,
      );
    }
    canvas.restore();
  }

  void paintTail(Canvas canvas, Size size, double rest) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (direction == TextDirection.rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    final end = Offset(
      size.width * (rest > .001 ? 1.06 : .94),
      size.height * .72,
    );
    for (var i = 0; i < 3; i++) {
      final start = Offset(0, size.height * (.15 + i * .18));
      canvas.drawPath(
        Path()
          ..moveTo(start.dx, start.dy)
          ..quadraticBezierTo(
            size.width * .48,
            start.dy + size.height * .15,
            end.dx,
            end.dy + (rest > .001 ? i * size.height * .15 : 0),
          ),
        Paint()
          ..color = ink.withValues(alpha: .4 - i * .1)
          ..style = PaintingStyle.stroke
          ..strokeWidth = mechanics.stroke,
      );
    }
    if (rest <= .001) canvas.drawCircle(end, 2.5, Paint()..color = terminal);
    canvas.restore();
  }

  void paintChapters(Canvas canvas, Size size, QScrollChapters data) {
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    if (expression == QScrollExpression.sections) {
      final origin = Offset(4, size.height / 2);
      final span = math.min(size.width - 12, 180.0);
      for (var i = 0; i < data.ahead; i++) {
        final x = 12 + span * (i + 1) / math.max(1, data.count);
        pen.color = ink.withValues(alpha: .25 + .2 * (1 - i / data.ahead));
        canvas.drawPath(
          Path()
            ..moveTo(origin.dx + x * .8, 3)
            ..quadraticBezierTo(
              origin.dx + x * 1.2,
              origin.dy,
              origin.dx + x * .8,
              size.height - 3,
            ),
          pen,
        );
      }
      if (remaining! <= .001) {
        canvas.drawCircle(origin, 2.5, Paint()..color = terminal);
      }
      return;
    }
    final count = data.count;
    final layout = nodes(data, size, mechanics);
    final runs = layout.length;
    int start(int run) => run < runs ? layout[run].$1 : count;
    int runOf(int row) => row * runs ~/ count;
    final reached = data.current < 0 ? -1 : runOf(data.current);
    final litRun = lit == null || lit! < 0 || lit! >= count
        ? null
        : runOf(lit!);
    final x = size.width / 2;
    pen.color = ink.withValues(alpha: .2);
    canvas.drawLine(Offset(x, 12), Offset(x, size.height - 12), pen);
    // A counted list's run on screen wears the focus ink, as a page rail's
    // current mark does, so every rail says where the reader is in the
    // site's own colour; a lit node is the row driving the page and holds
    // its place, in its own ink, when its row scrolls away. Without a lit
    // node a page rail keeps its reading of position: filled to the current.
    for (var i = 0; i < runs; i++) {
      final at = Offset(x, layout[i].$2);
      final chapterMark = !counted && lit == null;
      final current = i == reached;
      final isLit = litRun != null && i == litRun;
      final onScreen = chapterMark
          ? i <= reached
          : start(i) < count - data.ahead && start(i + 1) > data.before;
      canvas.drawCircle(
        at,
        isLit || (chapterMark && current) ? 3.5 : 2.4,
        Paint()
          ..color = isLit
              ? (litInk ?? terminal)
              : chapterMark && current || counted && onScreen
              ? terminal
              : ink.withValues(alpha: onScreen ? .85 : .35)
          ..style = isLit || onScreen
              ? PaintingStyle.fill
              : PaintingStyle.stroke
          ..strokeWidth = .8,
      );
    }
  }

  /// Where each node of a rail of [size] sits, with the first row it stands
  /// for: a column of real sections, extra space opening at the current
  /// chapter while the first and last marks stay at the rail's ends. A list
  /// longer than its rail can space draws one node per run of rows, as many
  /// as stay apart; a list that fits is one node per row. The painter and
  /// the rail's taps read this one layout.
  static List<(int, double)> nodes(
    QScrollChapters data,
    Size size,
    QuantlayScrollMechanics mechanics,
  ) {
    final extent = math.max(0.0, size.height - 24);
    final count = data.count;
    final runs = count == 0
        ? 0
        : math.min(count, (extent / mechanics.nodeGap).floor() + 1);
    if (runs == 0) return const [];
    final reached = data.current < 0 ? -1 : data.current * runs ~/ count;
    final weights = [
      for (var i = 0; i < runs - 1; i++)
        (i == reached || i + 1 == reached) ? mechanics.nodeSpacing : 1.0,
    ];
    final sum = weights.fold<double>(0, (a, b) => a + b);
    final out = <(int, double)>[];
    var distance = 0.0;
    for (var i = 0; i < runs; i++) {
      out.add((
        (i * count + runs - 1) ~/ runs,
        12 + (sum == 0 ? 0 : distance / sum * extent),
      ));
      if (i < weights.length) distance += weights[i];
    }
    return out;
  }

  @override
  bool shouldRepaint(QScrollFieldPainter old) =>
      remaining != old.remaining ||
      chapters != old.chapters ||
      expression != old.expression ||
      stretch != old.stretch ||
      axis != old.axis ||
      direction != old.direction ||
      ink != old.ink ||
      terminal != old.terminal ||
      lit != old.lit ||
      litInk != old.litInk ||
      counted != old.counted ||
      mechanics != old.mechanics;
}
