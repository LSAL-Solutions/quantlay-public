import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme.dart';

/// The sections of one scrolling page, in page order, for its edge index.
/// Every page's own scroll provides one (the page scroll field); a section
/// registers itself while it is on the page and leaves when it goes, so the
/// index reads what is there, never a count it was told.
class QSectionIndexScope extends InheritedWidget {
  const QSectionIndexScope({
    super.key,
    required this.sections,
    this.scrollable,
    required super.child,
  });
  final QPageSections sections;

  /// The page's own scroll. A section inside another list (a carousel, a
  /// panel that scrolls) is that list's, not the page's, and stays out.
  final ScrollableState? scrollable;
  static QSectionIndexScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<QSectionIndexScope>();
  @override
  bool updateShouldNotify(QSectionIndexScope old) =>
      sections != old.sections || scrollable != old.scrollable;
}

class QPageSections extends ChangeNotifier {
  final _keys = <GlobalKey>[];
  final _labels = <GlobalKey, String>{};
  bool _pending = false, _disposed = false;
  List<GlobalKey> get keys => List.unmodifiable(_keys);
  String? labelOf(GlobalKey key) => _labels[key];

  void register(GlobalKey key, String label) {
    if (!_keys.contains(key)) _keys.add(key);
    _labels[key] = label;
    _changed();
  }

  void unregister(GlobalKey key) {
    if (_keys.remove(key)) {
      _labels.remove(key);
      _changed();
    }
  }

  // Registration happens while the page builds; readers hear once, after.
  void _changed() {
    if (_pending || _disposed) return;
    _pending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pending = false;
      if (!_disposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Marks a subtree as one section, so the card headings inside it do not
/// count again.
class _SectionMark extends InheritedWidget {
  const _SectionMark({required super.child});
  @override
  bool updateShouldNotify(_SectionMark old) => false;
}

/// One section of an indexed page: registers itself with the page's index
/// while it is mounted. A page names its sections where it knows them; a
/// card heading names its own card ([automatic]) unless it already sits
/// inside a named section. Outside an indexed page it is its child.
class QIndexedSection extends StatefulWidget {
  const QIndexedSection({
    super.key,
    required this.label,
    required this.child,
    this.automatic = false,
  });
  final String label;
  final Widget child;
  final bool automatic;
  @override
  State<QIndexedSection> createState() => _QIndexedSectionState();
}

class _QIndexedSectionState extends State<QIndexedSection> {
  final anchor = GlobalKey();
  QPageSections? sections;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = QSectionIndexScope.maybeOf(context);
    // Only a section that scrolls with the page itself: until the page's
    // scroll is known, nothing counts.
    final ownPage =
        scope != null &&
        scope.scrollable != null &&
        Scrollable.maybeOf(context) == scope.scrollable;
    final counted =
        ownPage &&
        !(widget.automatic &&
            context.getInheritedWidgetOfExactType<_SectionMark>() != null);
    final next = counted ? scope.sections : null;
    if (next != sections) {
      sections?.unregister(anchor);
      sections = next;
    }
    sections?.register(anchor, widget.label);
  }

  @override
  void didUpdateWidget(QIndexedSection old) {
    super.didUpdateWidget(old);
    if (old.label != widget.label) sections?.register(anchor, widget.label);
  }

  @override
  void dispose() {
    sections?.unregister(anchor);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => KeyedSubtree(
    key: anchor,
    child: _SectionMark(child: widget.child),
  );
}

/// A card heading's words, for its section's name: the first text in it.
String? headingText(Widget? widget) {
  if (widget == null) return null;
  if (widget is Text) return widget.data ?? widget.textSpan?.toPlainText();
  if (widget is RichText) return widget.text.toPlainText();
  if (widget is Semantics && widget.properties.label != null) {
    return widget.properties.label;
  }
  if (widget is MultiChildRenderObjectWidget) {
    for (final child in widget.children) {
      final text = headingText(child);
      if (text != null && text.trim().isNotEmpty) return text;
    }
    return null;
  }
  if (widget is SingleChildRenderObjectWidget) return headingText(widget.child);
  if (widget is ProxyWidget) return headingText(widget.child);
  if (widget is KeyedSubtree) return headingText(widget.child);
  return null;
}

/// The page's index at its edge, as a segmented track: one segment per
/// section, each as tall as its section's share of the page, measured from
/// the content, so its length is a fact about the page rather than a hint
/// that more exists. No segment vanishes: a short or collapsed section keeps
/// [minSegment], and the count of segments is the count of sections. The
/// section in view is one tone step up and carries the clay thumb, placed by
/// how far through that section the reader is and sized by the viewport
/// against its height; it never straddles two segments. Everything else on
/// the track sits at one step, whether passed or not yet reached, and the
/// clay is its only colour.
///
/// Only the track is deformed: the page itself scrolls linearly, and a drag
/// on the page covers the same pixels everywhere. A tap on a segment goes to
/// its section, so the track is the page's index as well as its position, in
/// place of a column of nodes; a drag along it scrubs. With a pointer, hover
/// brings it up full and lights the segment a click would land on. It is
/// full while the page moves and a moment after, then settles quieter, never
/// gone, since its lengths are worth reading at rest; under reduced motion it
/// is simply there. It carries no labels: a name beside each segment would
/// make it a table of contents. It follows the page's own scroll, found from
/// its sections, unless given a [controller].
class QSectionIndex extends StatefulWidget {
  const QSectionIndex({
    super.key,
    required this.sections,
    this.controller,
    this.scroll,
    this.inset = 0,
    this.edge,
  });
  final QPageSections sections;
  final ScrollController? controller;

  /// Ticks as the page scrolls or changes size, when there is no controller
  /// to follow.
  final Listenable? scroll;

  /// What the page's pinned chrome covers at the top of the viewport; a
  /// section is reached when its top clears it.
  final double inset;

  /// A track standing in a page margin this wide (a phone's), with the
  /// rest of its target over the content: it is drawn in the margin and
  /// takes taps only there, and the part over the content scrubs only after
  /// a press and hold, so an ordinary drag there still scrolls the page.
  /// Null for a track in a band of its own, which takes every touch.
  final double? edge;

  /// The target's width, however thin the track is drawn; the shortest a
  /// segment is drawn; and the space between two segments.
  static const width = 44.0, minSegment = 8.0, gap = 4.0;

  /// How long the track stays full after the page stops, and how quiet it
  /// is at rest.
  static const linger = Duration(milliseconds: 1200);
  static const rest = .45;

  /// Where each segment sits on a track [height] tall, as top and height in
  /// page order: every one at least [minSegment], the rest of the track
  /// shared out by section length.
  static List<(double, double)> layout(List<double> lengths, double height) {
    final n = lengths.length;
    if (n == 0 || height <= 0) return const [];
    final room = math.max(0.0, height - gap * (n - 1));
    final floor = math.min(minSegment, room / n);
    final spare = room - floor * n;
    final total = lengths.fold<double>(0, (a, b) => a + b);
    var y = 0.0;
    return [
      for (final length in lengths)
        () {
          final h = floor + (total > 0 ? spare * length / total : spare / n);
          final at = (y, h);
          y += h + gap;
          return at;
        }(),
    ];
  }

  /// The segment under a point along the track: the one it falls in, or
  /// the nearest.
  static int at(List<(double, double)> segments, double y) {
    for (final (i, (top, h)) in segments.indexed) {
      if (y < top + h + gap / 2) return i;
    }
    return math.max(0, segments.length - 1);
  }

  @override
  State<QSectionIndex> createState() => _QSectionIndexState();
}

class _QSectionIndexState extends State<QSectionIndex> {
  int current = 0;

  /// Where each section starts down the page and how long it runs, in page
  /// order.
  List<double> starts = const [], lengths = const [];

  /// How far through the current section the reader is (0 at its top, 1
  /// once its end is in view) and the viewport's share of it: the thumb.
  final progress = ValueNotifier<(double, double)>((0, 1));

  /// The page is moving, or has only just stopped: the track is full.
  bool moving = false;
  Timer? settle;
  double? last;

  /// The segment under the pointer, and whether a finger is scrubbing.
  int? hovered;
  bool scrubbing = false;

  @override
  void initState() {
    super.initState();
    widget.sections.addListener(changed);
    widget.controller?.addListener(read);
    widget.scroll?.addListener(read);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      follow();
      read();
    });
  }

  /// Sections came or went: redraw the track, follow the scroll they are
  /// in, then read it.
  void changed() {
    if (!mounted) return;
    setState(() {});
    follow();
    read();
  }

  /// The page's own scroll, followed directly when no controller is given:
  /// the index keeps its place on any page, band or no band.
  ScrollPosition? followed;
  void follow() {
    final next = widget.controller == null ? position : null;
    if (next == followed) return;
    followed?.removeListener(read);
    followed = next;
    followed?.addListener(read);
  }

  @override
  void didUpdateWidget(QSectionIndex old) {
    super.didUpdateWidget(old);
    if (old.sections != widget.sections) {
      old.sections.removeListener(changed);
      widget.sections.addListener(changed);
    }
    if (old.controller != widget.controller) {
      old.controller?.removeListener(read);
      widget.controller?.addListener(read);
    }
    if (old.scroll != widget.scroll) {
      old.scroll?.removeListener(read);
      widget.scroll?.addListener(read);
    }
  }

  @override
  void dispose() {
    widget.sections.removeListener(changed);
    widget.controller?.removeListener(read);
    widget.scroll?.removeListener(read);
    followed?.removeListener(read);
    settle?.cancel();
    progress.dispose();
    super.dispose();
  }

  /// The page's scroll: its controller, or the one its sections scroll in.
  ScrollPosition? get position {
    final controller = widget.controller;
    if (controller != null) {
      return controller.hasClients ? controller.position : null;
    }
    for (final key in widget.sections.keys) {
      final context = key.currentContext;
      if (context != null) return Scrollable.maybeOf(context)?.position;
    }
    return null;
  }

  /// The sections in the order they sit on the page; one not laid out yet
  /// keeps the order it arrived in.
  List<GlobalKey> ordered() {
    final keys = widget.sections.keys;
    final placed = [
      for (final (i, key) in keys.indexed) (i, key, startOf(key)),
    ]..sort((a, b) {
        final x = a.$3, y = b.$3;
        return x != null && y != null && x != y
            ? x.compareTo(y)
            : a.$1.compareTo(b.$1);
      });
    return [for (final (_, key, _) in placed) key];
  }

  /// Where a section starts in the scroll, or null while it is not laid out:
  /// the section itself, or any sliver between it and the viewport (a
  /// padding whose inset just changed, as when a game's tools arrive with
  /// its bundle, has no resolved inset until the next layout).
  double? startOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return null;
    for (RenderObject? node = box.parent;
        node != null && node != viewport;
        node = node.parent) {
      if (node is RenderSliver &&
          (node.geometry == null ||
              (node is RenderSliverEdgeInsetsPadding &&
                  node.resolvedPadding == null))) {
        return null;
      }
    }
    return viewport.getOffsetToReveal(box, 0).offset;
  }

  /// The page moved: the track comes up full and stays so a moment after.
  void moved() {
    settle?.cancel();
    settle = Timer(QSectionIndex.linger, () {
      if (mounted) setState(() => moving = false);
    });
    if (!moving) setState(() => moving = true);
  }

  /// Measures the sections and reads the page. Each section runs from its
  /// start to the next one's (the first takes whatever leads into it, the
  /// last runs to the page's end), and the section being read is the last
  /// one whose top has reached a fifth of the way down the page beneath the
  /// chrome. Runs on every scroll and on every change of the page's size,
  /// so a section that opens or closes, or a window that resizes, is
  /// measured again.
  void read() {
    final p = position;
    if (!mounted ||
        p == null ||
        !p.hasViewportDimension ||
        !p.hasContentDimensions) {
      return;
    }
    final keys = ordered();
    if (keys.isEmpty) return;
    final page = p.maxScrollExtent + p.viewportDimension;
    // A section not laid out yet (the far end of a lazy list) stands evenly
    // between the measured ones around it until it is.
    final found = <double?>[for (final key in keys) startOf(key)];
    found[0] = 0;
    for (var i = 1; i < found.length; i++) {
      if (found[i] != null) continue;
      var j = i;
      while (j < found.length && found[j] == null) {
        j++;
      }
      final from = found[i - 1]!, to = j < found.length ? found[j]! : page;
      for (var k = i; k < j; k++) {
        found[k] = from + (to - from) * (k - i + 1) / (j - i + 1);
      }
      i = j - 1;
    }
    final at = [for (final start in found) start!];
    final next = [
      for (var i = 0; i < at.length; i++)
        math.max(0.0, (i + 1 < at.length ? at[i + 1] : page) - at[i]),
    ];
    final top = p.pixels + widget.inset;
    final line = top + p.viewportDimension * .2;
    var reached = 0;
    for (var i = 0; i < at.length; i++) {
      if (at[i] <= line) reached = i;
    }
    // At the very end the last section is the one being read.
    if (p.pixels >= p.maxScrollExtent - 1) reached = at.length - 1;
    final start = at[reached], length = next[reached];
    final visible = math.max(1.0, p.viewportDimension - widget.inset);
    progress.value = (
      length <= visible
          ? 0.0
          : ((top - start) / (length - visible)).clamp(0.0, 1.0),
      length <= 0 ? 1.0 : (visible / length).clamp(0.0, 1.0),
    );
    if (last != null && (p.pixels - last!).abs() > .5) moved();
    last = p.pixels;
    starts = at;
    if (reached != current || !same(next, lengths)) {
      setState(() {
        current = reached;
        lengths = next;
      });
    }
  }

  /// Lengths within half a pixel are the same page.
  static bool same(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if ((a[i] - b[i]).abs() > .5) return false;
    }
    return true;
  }

  /// A tap: the section's top, beneath the chrome.
  void go(int index) {
    final keys = ordered();
    final p = position;
    if (index < 0 || index >= keys.length || p == null) return;
    final start = startOf(keys[index]);
    if (start == null) {
      // Not laid out yet: bring it into view.
      final context = keys[index].currentContext;
      if (context != null) Scrollable.ensureVisible(context);
      return;
    }
    final target = (index == 0 ? 0.0 : start - widget.inset).clamp(
      p.minScrollExtent,
      p.maxScrollExtent,
    );
    if (MediaQuery.disableAnimationsOf(context)) {
      p.jumpTo(target);
    } else {
      p.animateTo(
        target,
        duration: QuantlayCarouselTheme.duration,
        curve: QuantlayCarouselTheme.curve,
      );
    }
  }

  /// A drag along the track: the page goes to the same point in the same
  /// section, as far through it as the finger is through its segment. The
  /// track's mapping is the deformed one; the page only follows it.
  void scrub(double y, List<(double, double)> segments) {
    final p = position;
    if (p == null ||
        !p.hasViewportDimension ||
        segments.isEmpty ||
        starts.length != segments.length) {
      return;
    }
    final i = QSectionIndex.at(segments, y);
    final (top, h) = segments[i];
    final through = h <= 0 ? 0.0 : ((y - top) / h).clamp(0.0, 1.0);
    final visible = math.max(1.0, p.viewportDimension - widget.inset);
    final target =
        (i == 0 ? 0.0 : starts[i] - widget.inset) +
        through * math.max(0.0, lengths[i] - visible);
    p.jumpTo(target.clamp(p.minScrollExtent, p.maxScrollExtent));
  }

  @override
  Widget build(BuildContext context) {
    final keys = ordered();
    if (keys.length < 2 || lengths.length != keys.length) {
      return const SizedBox.shrink();
    }
    final ink = context.qlScheme.onSurfaceVariant;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final edge = widget.edge;
    return LayoutBuilder(
      builder: (context, box) {
        final width = math.min(QSectionIndex.width, box.maxWidth);
        final height = box.maxHeight.isFinite ? box.maxHeight : 0.0;
        final segments = QSectionIndex.layout(lengths, height);
        void scrubAt(Offset at) {
          if (!scrubbing) setState(() => scrubbing = true);
          scrub(at.dy, segments);
        }

        void done() {
          if (scrubbing) setState(() => scrubbing = false);
        }

        final track = CustomPaint(
          painter: _SectionTrackPainter(
            lengths: lengths,
            current: current,
            hovered: hovered,
            progress: progress,
            // The track is drawn in the margin when it has one, at the
            // centre of its band otherwise.
            centre: edge == null ? width / 2 : width - edge / 2,
            column: edge ?? width,
            // One accent, for the section in view: a tone step on its
            // segment and clay on the thumb. Passed and not yet reached sit
            // at the same step; nothing else on the track takes colour.
            rest: ink.withValues(alpha: .16),
            lit: ink.withValues(alpha: .34),
            thumb: QuantlayCarouselTheme.of(context).edge,
          ),
        );
        final targets = [
          for (final (i, (top, h)) in segments.indexed)
            Positioned(
              left: 0,
              right: 0,
              top: top,
              height: h,
              child: Semantics(
                button: true,
                selected: i == current,
                label:
                    'Go to ${widget.sections.labelOf(keys[i]) ?? 'section ${i + 1}'}, ${i + 1} of ${keys.length}',
                onTap: () => go(i),
                child: const SizedBox.expand(),
              ),
            ),
        ];
        final full = reduced || moving || scrubbing || hovered != null;
        return AnimatedOpacity(
          opacity: full ? 1 : QSectionIndex.rest,
          duration: reduced
              ? Duration.zero
              : full
              ? context.qlMotion
              : QuantlayMotion.duration,
          child: SizedBox(
            key: const ValueKey('section-index'),
            width: width,
            height: height,
            child: edge == null
                // A band of its own: every touch and click is the track's.
                ? MouseRegion(
                    onHover: (e) {
                      final at = QSectionIndex.at(segments, e.localPosition.dy);
                      if (at != hovered) setState(() => hovered = at);
                    },
                    onExit: (_) => setState(() => hovered = null),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (d) =>
                          go(QSectionIndex.at(segments, d.localPosition.dy)),
                      onVerticalDragStart: (d) => scrubAt(d.localPosition),
                      onVerticalDragUpdate: (d) => scrubAt(d.localPosition),
                      onVerticalDragEnd: (_) => done(),
                      onVerticalDragCancel: done,
                      child: Stack(
                        children: [Positioned.fill(child: track), ...targets],
                      ),
                    ),
                  )
                // In a margin, with the rest of its target over the content:
                // the content keeps its taps and its drags; a press and hold
                // scrubs anywhere on the target, and a tap in the margin goes
                // to the segment.
                : Stack(
                    children: [
                      Positioned.fill(child: track),
                      ...targets,
                      Positioned.fill(
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onLongPressStart: (d) => scrubAt(d.localPosition),
                          onLongPressMoveUpdate: (d) =>
                              scrubAt(d.localPosition),
                          onLongPressEnd: (_) => done(),
                          onLongPressCancel: done,
                        ),
                      ),
                      Positioned(
                        top: 0,
                        bottom: 0,
                        right: 0,
                        width: edge,
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onTapUp: (d) => go(
                            QSectionIndex.at(segments, d.localPosition.dy),
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}

/// The track itself: the segments, the current one and the one under the
/// pointer a tone up, and the thumb inside the current one. Only the thumb
/// moves with the scroll, so only it repaints. It takes no hits of its own:
/// the track's gestures decide what a touch does.
class _SectionTrackPainter extends CustomPainter {
  _SectionTrackPainter({
    required this.lengths,
    required this.current,
    required this.hovered,
    required this.progress,
    required this.centre,
    required this.column,
    required this.rest,
    required this.lit,
    required this.thumb,
  }) : super(repaint: progress);
  final List<double> lengths;
  final int current;
  final int? hovered;
  final ValueNotifier<(double, double)> progress;

  /// Where the track is drawn across its target, and how wide the column
  /// it is drawn in.
  final double centre, column;
  final Color rest, lit, thumb;

  @override
  void paint(Canvas canvas, Size size) {
    final segments = QSectionIndex.layout(lengths, size.height);
    if (segments.isEmpty) return;
    // Thin enough to stay outside the content, wide enough to read.
    final bar = (column * .36).clamp(4.0, 10.0).toDouble();
    final paint = Paint();
    for (final (i, (top, h)) in segments.indexed) {
      paint.color = i == current || i == hovered ? lit : rest;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(centre - bar / 2, top, bar, h),
          Radius.circular(math.min(bar / 2, 3)),
        ),
        paint,
      );
    }
    if (current >= segments.length) return;
    final (top, h) = segments[current];
    final (through, share) = progress.value;
    final width = math.max(2.0, bar * .4);
    final length = (h * share).clamp(math.min(h, 6.0), h).toDouble();
    paint.color = thumb;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          centre - width / 2,
          top + (h - length) * through,
          width,
          length,
        ),
        Radius.circular(width / 2),
      ),
      paint,
    );
  }

  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_SectionTrackPainter old) =>
      old.current != current ||
      old.hovered != hovered ||
      old.centre != centre ||
      old.column != column ||
      old.rest != rest ||
      old.lit != lit ||
      old.thumb != thumb ||
      old.progress != progress ||
      !_QSectionIndexState.same(old.lengths, lengths);
}
