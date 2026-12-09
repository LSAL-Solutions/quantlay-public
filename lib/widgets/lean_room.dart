import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../theme/quantlay_surface_shapes.dart';

/// Room inside a leaning surface. The child is laid out clear of the slanted
/// ends by exactly what the lean takes at the surface's own height, and that
/// height depends on the child, so the layout is settled in a pass or two
/// rather than guessed from a nominal size. [padding] is the surface's
/// ordinary padding, applied inside the lean. Without a [lean] it is plain
/// padding.
class LeanRoom extends SingleChildRenderObjectWidget {
  const LeanRoom({
    super.key,
    this.lean,
    this.padding = EdgeInsets.zero,
    super.child,
  });
  final SlantBorder? lean;
  final EdgeInsets padding;

  @override
  RenderLeanRoom createRenderObject(BuildContext context) =>
      RenderLeanRoom(lean: lean, padding: padding);

  @override
  void updateRenderObject(BuildContext context, RenderLeanRoom renderObject) {
    renderObject
      ..lean = lean
      ..padding = padding;
  }
}

class RenderLeanRoom extends RenderShiftedBox {
  RenderLeanRoom({
    SlantBorder? lean,
    EdgeInsets padding = EdgeInsets.zero,
    RenderBox? child,
  }) : _lean = lean,
       _padding = padding,
       super(child);
  SlantBorder? _lean;
  EdgeInsets _padding;

  set lean(SlantBorder? value) {
    if (value == _lean) return;
    _lean = value;
    markNeedsLayout();
  }

  set padding(EdgeInsets value) {
    if (value == _padding) return;
    _padding = value;
    markNeedsLayout();
  }

  double _reachAt(double width, double height) =>
      _lean?.reachFor(Size(width, height)) ?? 0;

  /// Lays the child out at the width the lean leaves, then checks the lean
  /// at the height that produced and goes again if it asks for more. A
  /// taller child leans further in, which can only make it taller still, so
  /// the passes climb to a fixed point; a few are plenty.
  ({double reach, Size inner}) _settle(
    BoxConstraints constraints,
    Size Function(BoxConstraints) measure,
  ) {
    final width = constraints.hasBoundedWidth
        ? constraints.maxWidth
        : measure(constraints.loosen().deflate(_padding)).width +
              _padding.horizontal;
    final maxHeight = math.max(0.0, constraints.maxHeight - _padding.vertical);
    var reach = _reachAt(width, _padding.vertical);
    var passes = 0;
    while (true) {
      final room = math.max(0.0, width - _padding.horizontal - 2 * reach);
      final inner = measure(
        BoxConstraints(minWidth: room, maxWidth: room, maxHeight: maxHeight),
      );
      final next = _reachAt(width, inner.height + _padding.vertical);
      if ((next - reach).abs() < .5 || ++passes >= 4) {
        return (reach: reach, inner: inner);
      }
      reach = next;
    }
  }

  Size _outer(BoxConstraints constraints, double width, Size inner) =>
      constraints.constrain(Size(width, inner.height + _padding.vertical));

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final child = this.child;
    if (child == null) return constraints.constrain(_padding.collapsedSize);
    final settled = _settle(constraints, child.getDryLayout);
    final width = constraints.hasBoundedWidth
        ? constraints.maxWidth
        : settled.inner.width + _padding.horizontal + 2 * settled.reach;
    return _outer(constraints, width, settled.inner);
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.constrain(_padding.collapsedSize);
      return;
    }
    final settled = _settle(constraints, (c) {
      child.layout(c, parentUsesSize: true);
      return child.size;
    });
    final width = constraints.hasBoundedWidth
        ? constraints.maxWidth
        : settled.inner.width + _padding.horizontal + 2 * settled.reach;
    (child.parentData! as BoxParentData).offset = Offset(
      _padding.left + settled.reach,
      _padding.top,
    );
    size = _outer(constraints, width, settled.inner);
  }
}
