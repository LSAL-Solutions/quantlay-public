import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Shared tracks with optional natural heights and editorial steps, measured so
/// LayoutBuilder and platform views do not need speculative intrinsic sizes.
/// These panels are a reading flow, not a data table. Keeping normal child
/// semantics also avoids reparenting generated table cells at mobile breakpoints.
class AlignedWorkspaceRow extends MultiChildRenderObjectWidget {
  const AlignedWorkspaceRow({
    super.key,
    required this.spans,
    required super.children,
    this.gap = 16,
    this.equalHeights = true,
    this.topOffsets,
  }) : assert(spans.length == children.length),
       assert(gap >= 0),
       assert(topOffsets == null || topOffsets.length == children.length);
  final List<double> spans;
  final double gap;
  final bool equalHeights;
  final List<double>? topOffsets;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderAlignedRow(
    spans,
    gap,
    Directionality.of(context),
    equalHeights,
    topOffsets,
  );

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderAlignedRow)
      ..spans = spans
      ..gap = gap
      ..equalHeights = equalHeights
      ..topOffsets = topOffsets
      ..direction = Directionality.of(context)
      ..markNeedsLayout();
  }
}

class _AlignedParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderAlignedRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _AlignedParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _AlignedParentData> {
  _RenderAlignedRow(
    List<double> spans,
    this._gap,
    this._direction,
    this.equalHeights,
    this.topOffsets,
  ) : _spans = List.unmodifiable(spans);

  bool equalHeights;
  List<double>? topOffsets;
  double offsetFor(int index) => math.max(0, topOffsets?[index] ?? 0);

  List<double> _spans;
  double _gap;
  TextDirection _direction;
  set spans(List<double> value) {
    if (listEquals(value, _spans)) return;
    _spans = List.unmodifiable(value);
    markNeedsLayout();
  }

  set gap(double value) {
    if (_gap == value) return;
    _gap = value;
    markNeedsLayout();
  }

  set direction(TextDirection value) {
    if (_direction == value) return;
    _direction = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _AlignedParentData) {
      child.parentData = _AlignedParentData();
    }
  }

  @override
  void performLayout() {
    assert(constraints.hasBoundedWidth);
    assert(_spans.length == childCount && _spans.every((span) => span > 0));
    if (childCount == 0) {
      size = constraints.smallest;
      return;
    }
    final width = constraints.maxWidth;
    final unit = (width + _gap) / _spans.reduce((a, b) => a + b);
    final widths = [
      for (final span in _spans) math.max(0.0, unit * span - _gap),
    ];
    var height = 0.0;
    var index = 0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      child.layout(
        BoxConstraints.tightFor(width: widths[index++]),
        parentUsesSize: true,
      );
      height = math.max(height, child.size.height + offsetFor(index - 1));
    }
    size = constraints.constrain(Size(width, height));
    var x = 0.0;
    index = 0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final top = offsetFor(index);
      final cellWidth = widths[index++];
      if (equalHeights) {
        child.layout(
          // Minimum height aligns card grounds without making the child a
          // tight relayout boundary. Async content must be able to grow and
          // ask this row to remeasure itself.
          BoxConstraints(
            minWidth: cellWidth,
            maxWidth: cellWidth,
            minHeight: math.max(0, size.height - top),
          ),
          parentUsesSize: true,
        );
      }
      final data = child.parentData! as _AlignedParentData;
      data.offset = Offset(
        _direction == TextDirection.ltr ? x : width - x - cellWidth,
        top,
      );
      x += cellWidth + _gap;
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// A stack of cards in one cell of [AlignedWorkspaceRow]: each keeps its own
/// height, and the card at [grow] also takes whatever height the row asks
/// for beyond them, so the last card's ground meets its neighbour's. Given
/// no height to fill, it is a plain column. A column nested in the growing
/// card passes the height on the same way.
class FillColumn extends MultiChildRenderObjectWidget {
  const FillColumn({
    super.key,
    required super.children,
    required this.grow,
    this.gap = 0,
  }) : assert(gap >= 0);

  /// The child that takes the extra height; outside the children, none does.
  final int grow;
  final double gap;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFillColumn(grow, gap);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderFillColumn)
      ..grow = grow
      ..gap = gap;
  }
}

class _FillParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderFillColumn extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _FillParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FillParentData> {
  _RenderFillColumn(this._grow, this._gap);

  int _grow;
  double _gap;
  set grow(int value) {
    if (_grow == value) return;
    _grow = value;
    markNeedsLayout();
  }

  set gap(double value) {
    if (_gap == value) return;
    _gap = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FillParentData) {
      child.parentData = _FillParentData();
    }
  }

  double get _gaps => _gap * math.max(0, childCount - 1);

  @override
  void performLayout() {
    assert(constraints.hasBoundedWidth);
    final width = constraints.maxWidth;
    RenderBox? growing;
    var others = 0.0, index = 0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      if (index++ == _grow) {
        growing = child;
        continue;
      }
      child.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
      others += child.size.height;
    }
    growing?.layout(
      BoxConstraints(
        minWidth: width,
        maxWidth: width,
        minHeight: math.max(0, constraints.minHeight - others - _gaps),
      ),
      parentUsesSize: true,
    );
    var y = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      (child.parentData! as _FillParentData).offset = Offset(0, y);
      y += child.size.height + _gap;
    }
    size = constraints.constrain(
      Size(width, childCount == 0 ? 0 : y - _gap),
    );
  }

  @override
  double computeMinIntrinsicWidth(double height) {
    var width = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      width = math.max(width, child.getMinIntrinsicWidth(double.infinity));
    }
    return width;
  }

  @override
  double computeMaxIntrinsicWidth(double height) {
    var width = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      width = math.max(width, child.getMaxIntrinsicWidth(double.infinity));
    }
    return width;
  }

  @override
  double computeMinIntrinsicHeight(double width) {
    var height = _gaps;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      height += child.getMinIntrinsicHeight(width);
    }
    return height;
  }

  @override
  double computeMaxIntrinsicHeight(double width) {
    var height = _gaps;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      height += child.getMaxIntrinsicHeight(width);
    }
    return height;
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
