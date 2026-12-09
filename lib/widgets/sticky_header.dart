import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'package:flutter/material.dart' show Theme;

import '../theme.dart';
import 'surface.dart';
import 'section_index.dart';

/// A card's heading pins beneath the viewport's top edge while the card is
/// in view and leaves with the card's trailing edge, fading as it goes: the
/// same motion the Games scene header has. As it pins it collapses by the
/// theme's collapse mechanics, from its resting height to the instrument.
/// The heading keeps its resting place in the flow, so nothing beneath it
/// shifts; only its painted position and height move.
/// How far beneath the viewport's top a heading pins: the chrome a page
/// already stacks there, such as a collapsed title or a pinned section
/// header on compact. Zero when nothing sits above.
class QPinInset extends InheritedWidget {
  const QPinInset({super.key, required this.inset, required super.child});
  final double inset;
  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<QPinInset>()?.inset ?? 0;
  @override
  bool updateShouldNotify(QPinInset old) => inset != old.inset;
}

/// Marks the body of a pinned heading: a heading inside it keeps its place
/// in the flow, so two headings never pin on the same line.
class QPinNesting extends InheritedWidget {
  const QPinNesting({super.key, required super.child});
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<QPinNesting>() != null;
  @override
  bool updateShouldNotify(QPinNesting old) => false;
}

/// Whether the ⓘ controls beneath are live. A section's ⓘ is live where the
/// section rests in view; once the section has collapsed into a pinned form
/// (a pinned heading, the collapsed title, the game strip) the ⓘ keeps its
/// place there, disabled.
class QInfoScope extends InheritedWidget {
  const QInfoScope({super.key, required this.enabled, required super.child});
  final bool enabled;
  static bool enabledOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<QInfoScope>()?.enabled ??
      true;
  @override
  bool updateShouldNotify(QInfoScope old) => enabled != old.enabled;
}

class QStickyHeader extends StatefulWidget {
  const QStickyHeader({
    super.key,
    required this.headerBuilder,
    required this.child,
    this.enabled = true,
    this.fadeAtEnd = true,
    this.start = 0,
    this.pinOffset = 0,
    this.fillBody = false,
  });

  /// Where the heading pins, measured from the viewport's top.
  final double pinOffset;

  /// Whether a minimum height the card is given (a card taking the rest of
  /// its column) reaches the body, less the heading's rest, so the body can
  /// fill it. Off, only a tight height does.
  final bool fillBody;
  final Widget Function(BuildContext context, QCollapseLayout collapse)
  headerBuilder;
  final Widget child;
  final bool enabled, fadeAtEnd;

  /// Where the collapse begins: 0 at rest, further in for a heading that
  /// starts part-way and finishes on scroll.
  final double start;

  @override
  State<QStickyHeader> createState() => _QStickyHeaderState();
}

class _QStickyHeaderState extends State<QStickyHeader> {
  final section = GlobalKey();
  ScrollPosition? position;
  double past = 0, visibility = 1, progressPast = 0;
  bool pinned = false;

  /// The collapse rebuilds the heading in a few steps, never per pixel.
  int step = 0;
  static const steps = 12;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = widget.enabled
        ? Scrollable.maybeOf(context, axis: Axis.vertical)?.position
        : null;
    if (next != position) {
      position?.removeListener(scrolled);
      position = next;
      position?.addListener(scrolled);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && (position?.pixels ?? 0) > 0) scrolled();
    });
  }

  @override
  void didUpdateWidget(QStickyHeader old) {
    super.didUpdateWidget(old);
    if (old.enabled != widget.enabled) didChangeDependencies();
  }

  @override
  void dispose() {
    position?.removeListener(scrolled);
    super.dispose();
  }

  /// Reads last frame's geometry, as the scene header does: stable, one
  /// frame behind at most. The pinned position and the fade go straight to
  /// the render object each frame; the widget rebuilds only when the
  /// collapse moves to its next step.
  void scrolled() {
    if (!mounted) return;
    final box = section.currentContext?.findRenderObject();
    if (box is! _RenderStickyHeader || !box.hasSize || position == null) return;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return;
    final origin = viewport.getOffsetToReveal(box, 0).offset;
    final scrolled = position!.pixels - origin + widget.pinOffset;
    final header = box.headerExtent;
    final room = math.max(0.0, box.size.height - header);
    past = scrolled.clamp(0.0, room);
    visibility = widget.fadeAtEnd && header > 0
        ? ((box.size.height - scrolled) / header).clamp(0.0, 1.0)
        : 1.0;
    progressPast = math.max(0.0, scrolled);
    box
      ..past = past
      ..visibility = visibility;
    final layout = context.qlCollapse.layout(progressPast, start: widget.start);
    final nextStep = (layout.progress * steps).round();
    final nextPinned = past > 0;
    if (nextStep != step || nextPinned != pinned) {
      setState(() {
        step = nextStep;
        pinned = nextPinned;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final collapse = context.qlCollapse
        .layout(widget.enabled ? progressPast : 0, start: widget.start)
        .copyWith(pinned: widget.enabled && pinned);
    // Each child paints in its own layer: a pinned heading moving over a
    // chart repositions a layer instead of repainting the chart.
    return _StickyHeaderLayout(
      key: section,
      past: widget.enabled ? past : 0,
      visibility: widget.enabled ? visibility : 1,
      fillBody: widget.fillBody,
      children: [
        RepaintBoundary(child: widget.child),
        RepaintBoundary(child: widget.headerBuilder(context, collapse)),
      ],
    );
  }
}

class _StickyHeaderLayout extends MultiChildRenderObjectWidget {
  const _StickyHeaderLayout({
    super.key,
    required this.past,
    required this.visibility,
    required this.fillBody,
    required super.children,
  });
  final double past, visibility;
  final bool fillBody;
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderStickyHeader(past, visibility, fillBody);
  @override
  void updateRenderObject(BuildContext context, _RenderStickyHeader render) {
    render
      ..past = past
      ..visibility = visibility
      ..fillBody = fillBody;
  }
}

class _StickyParentData extends ContainerBoxParentData<RenderBox> {}

/// Two children: the body first, the heading last so it paints above the
/// body and takes hits first. The heading's flow position is the top; its
/// painted position follows the scroll until the body's end catches it.
class _RenderStickyHeader extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _StickyParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _StickyParentData> {
  _RenderStickyHeader(this._past, this._visibility, this._fillBody);

  double _past, _visibility;
  bool _fillBody;
  set fillBody(bool value) {
    if (value == _fillBody) return;
    _fillBody = value;
    markNeedsLayout();
  }

  double get past => _past;
  set past(double value) {
    if (value == _past) return;
    _past = value;
    markNeedsLayout();
  }

  double get visibility => _visibility;
  set visibility(double value) {
    if (value == _visibility) return;
    _visibility = value;
    markNeedsPaint();
  }

  RenderBox? get _body => firstChild;
  RenderBox? get _header => lastChild;
  double get headerExtent =>
      _header?.hasSize == true ? _header!.size.height : 0;

  /// The heading's resting height: the flow keeps this while the pinned
  /// heading shrinks, so the body never jumps.
  double? _rest;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _StickyParentData) {
      child.parentData = _StickyParentData();
    }
  }

  @override
  double computeMinIntrinsicWidth(double height) => math.max(
    _header?.getMinIntrinsicWidth(height) ?? 0,
    _body?.getMinIntrinsicWidth(height) ?? 0,
  );
  @override
  double computeMaxIntrinsicWidth(double height) => math.max(
    _header?.getMaxIntrinsicWidth(height) ?? 0,
    _body?.getMaxIntrinsicWidth(height) ?? 0,
  );

  /// The flow keeps the heading's resting height while the pinned heading
  /// shrinks, so the box's intrinsic and dry heights count that rest too:
  /// an equal-height row sized from them then leaves the body its room.
  double _headerRest(double measured) =>
      _rest == null ? measured : math.max(measured, _rest!);
  @override
  double computeMinIntrinsicHeight(double width) =>
      _headerRest(_header?.getMinIntrinsicHeight(width) ?? 0) +
      (_body?.getMinIntrinsicHeight(width) ?? 0);
  @override
  double computeMaxIntrinsicHeight(double width) =>
      _headerRest(_header?.getMaxIntrinsicHeight(width) ?? 0) +
      (_body?.getMaxIntrinsicHeight(width) ?? 0);

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final inner = BoxConstraints.tightFor(width: constraints.maxWidth)
        .enforce(constraints);
    final header = _header?.getDryLayout(inner) ?? Size.zero;
    final body = _body?.getDryLayout(inner) ?? Size.zero;
    return constraints.constrain(
      Size(constraints.maxWidth, _headerRest(header.height) + body.height),
    );
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final inner = BoxConstraints(minWidth: width, maxWidth: width);
    final header = _header, body = _body;
    var total = 0.0;
    if (header != null) {
      header.layout(inner, parentUsesSize: true);
      if (_rest == null || _past == 0 || header.size.height > _rest!) {
        _rest = header.size.height;
      }
      total += _rest!;
    }
    if (body != null) {
      // A bounded height (a card in an equal-height row) reaches the body
      // less the heading's rest, so its own flex can fill the card.
      final room = constraints.hasBoundedHeight
          ? math.max(0.0, constraints.maxHeight - total)
          : double.infinity;
      body.layout(
        BoxConstraints(
          minWidth: width,
          maxWidth: width,
          minHeight: constraints.hasTightHeight
              ? room
              : _fillBody
              ? math.max(0.0, constraints.minHeight - total)
              : 0,
          maxHeight: room,
        ),
        parentUsesSize: true,
      );
      (body.parentData! as _StickyParentData).offset = Offset(
        0,
        header == null ? 0 : _rest!,
      );
      total += body.size.height;
    }
    if (header != null) {
      final room = math.max(0.0, total - header.size.height);
      (header.parentData! as _StickyParentData).offset = Offset(
        0,
        _past.clamp(0.0, room),
      );
    }
    size = constraints.constrain(Size(width, total));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final body = _body, header = _header;
    if (body != null) {
      context.paintChild(
        body,
        offset + (body.parentData! as _StickyParentData).offset,
      );
    }
    if (header == null || _visibility <= 0) return;
    final at = offset + (header.parentData! as _StickyParentData).offset;
    if (_visibility >= 1) {
      context.paintChild(header, at);
    } else {
      context.pushOpacity(
        at,
        (_visibility * 255).round(),
        (context, offset) => context.paintChild(header, offset),
      );
    }
  }

  /// A heading fading out stops taking taps once it is more gone than
  /// shown, so nothing invisible answers a click; the body beneath takes it.
  static const _tappable = .5;

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final header = _header, body = _body;
    if (header != null && _visibility >= _tappable) {
      final data = header.parentData! as _StickyParentData;
      final hit = result.addWithPaintOffset(
        offset: data.offset,
        position: position,
        hitTest: (result, transformed) =>
            header.hitTest(result, position: transformed),
      );
      if (hit) return true;
    }
    if (body != null) {
      final data = body.parentData! as _StickyParentData;
      return result.addWithPaintOffset(
        offset: data.offset,
        position: position,
        hitTest: (result, transformed) =>
            body.hitTest(result, position: transformed),
      );
    }
    return false;
  }
}

/// A card's heading row and its body, composed the one way every card kind
/// shares: the heading carries the card's padding and surface so the body
/// slides beneath it while pinned, collapses by the theme's mechanics, and
/// the body follows at [gap]. Off (by theme or on compact) it is a plain
/// column with the same padding, so callers keep one code path.
class QPinnedHeading extends StatelessWidget {
  const QPinnedHeading({
    super.key,
    required this.heading,
    required this.child,
    required this.role,
    this.padding,
    this.gap = QSpace.base,
    this.start,
    this.surface,
    this.fillBody = false,
  });
  final Widget heading;
  final Widget? child;
  final QSurfaceRole role;
  final EdgeInsets? padding;
  final QSpace gap;

  /// See [QStickyHeader.fillBody].
  final bool fillBody;

  /// Where the collapse begins; the theme's heading start unless given.
  final double? start;

  /// The tone behind the pinned heading: the surface of [role] as it
  /// resolves here, unless the card names its own.
  final Color? surface;

  @override
  Widget build(BuildContext context) {
    final pad = padding ?? context.qlSpacing.cardPadding;
    final workspace = QuantlayWorkspaceTheme.of(context);
    // Only the outermost card heading pins; one nested inside another
    // pinned heading's body keeps the flow.
    final sticky = workspace.stickyHeaders && !QPinNesting.of(context);
    final space = context.qlSpacing.vertical(gap);
    final actual = QSurface.resolve(context, role);
    // A heading on the page ground pins on the page's own background, so
    // the text scrolling beneath it never shows through.
    final surface =
        this.surface ??
        (actual == QSurfaceRole.ground
            ? Theme.of(context).scaffoldBackgroundColor
            : QuantlaySurfaces.of(context).color(actual));
    // The heading stands at the token's extent for its point in the
    // collapse: taller at rest, the instrument once pinned, the card
    // padding above it giving way as it goes.
    // Off (by theme or nested), the same box lays the heading over the body
    // without pinning, so a body that needs a bounded height keeps it.
    // At rest the heading's tone wears its card's top corners, so a card
    // that does not clip keeps the shared card format; pinned, it is a bar.
    final corner = QuantlaySurfaces.of(context).radius(actual);
    // A headed card is a section of its page's edge index, named by its
    // heading, unless the page has named a section around it.
    return QIndexedSection(
      label: headingText(heading) ?? 'Section',
      automatic: true,
      child: QStickyHeader(
      enabled: sticky,
      fillBody: fillBody,
      fadeAtEnd: workspace.stickyHeaderFade,
      start: start ?? context.qlCollapse.headingStart,
      pinOffset: QPinInset.of(context),
      headerBuilder: (context, collapse) => DecoratedBox(
        decoration: BoxDecoration(
          color: surface,
          borderRadius: collapse.pinned || corner == 0
              ? null
              : BorderRadius.vertical(top: Radius.circular(corner)),
        ),
        child: Padding(
          padding: pad.copyWith(
            top: pad.top * (1 - collapse.progress),
            bottom: 0,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: collapse.extent),
            child: Theme(
              data: Theme.of(context).copyWith(visualDensity: collapse.density),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                // Pinned, the heading is the card's collapsed form: its ⓘ
                // stays in place, disabled, until the heading rests again.
                child: QInfoScope(enabled: !collapse.pinned, child: heading),
              ),
            ),
          ),
        ),
      ),
      child: QPinNesting(
        child: Padding(
          padding: pad.copyWith(top: child == null ? 0 : space),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    ),
    );
  }
}
