import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme.dart';

/// Material lateral motion: peer contents travel together, without fading.
/// The pages retain their state and supply their own natural heights.
class QuantlayLateralView extends StatefulWidget {
  const QuantlayLateralView({
    super.key,
    required this.index,
    required this.children,
    this.large = false,
  });
  final bool large;
  final int index;
  final List<Widget> children;
  @override
  State<QuantlayLateralView> createState() => _QuantlayLateralViewState();
}

class _QuantlayLateralViewState extends State<QuantlayLateralView>
    with TickerProviderStateMixin {
  late final position = AnimationController.unbounded(
    vsync: this,
    value: widget.index.toDouble(),
  );
  late final opacity = AnimationController(
    vsync: this,
    value: 1,
    animationBehavior: AnimationBehavior.preserve,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      position.value = widget.index.toDouble();
      opacity.value = 1;
    }
  }

  @override
  void didUpdateWidget(QuantlayLateralView old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      position.value = widget.index.toDouble();
      opacity.forward(from: 0);
    } else {
      opacity.value = 1;
      position.animateTo(
        widget.index.toDouble(),
        duration: widget.large
            ? QuantlayMotion.duration
            : QuantlayMotion.utilityDuration,
        curve: QuantlayMotion.curve,
      );
    }
  }

  @override
  void dispose() {
    position.dispose();
    opacity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    opacity.duration = QuantlayMotion.reducedDuration;
    return FadeTransition(
      opacity: opacity,
      child: AnimatedBuilder(
        animation: position,
        builder: (context, _) => _LateralLayout(
          position: position.value,
          children: [
            for (var i = 0; i < widget.children.length; i++)
              Offstage(
                offstage: i != widget.index && (i - position.value).abs() >= 1,
                child: TickerMode(
                  enabled: i == widget.index || (i - position.value).abs() < 1,
                  child: IgnorePointer(
                    ignoring: i != widget.index,
                    child: ExcludeFocus(
                      excluding: i != widget.index,
                      child: ExcludeSemantics(
                        excluding: i != widget.index,
                        child: widget.children[i],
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

class _LateralLayout extends MultiChildRenderObjectWidget {
  const _LateralLayout({required this.position, required super.children});
  final double position;
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderLateral(position);
  @override
  void updateRenderObject(BuildContext context, _RenderLateral renderObject) {
    renderObject.position = position;
  }
}

class _LateralParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderLateral extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _LateralParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _LateralParentData> {
  _RenderLateral(this._position);
  double _position;
  set position(double value) {
    if (_position == value) return;
    _position = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _LateralParentData) {
      child.parentData = _LateralParentData();
    }
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final bounds = BoxConstraints(
      minWidth: width,
      maxWidth: width,
      maxHeight: constraints.hasBoundedHeight
          ? constraints.maxHeight
          : double.infinity,
    );
    var child = firstChild, index = 0;
    var height = 0.0;
    while (child != null) {
      child.layout(bounds, parentUsesSize: true);
      final data = child.parentData! as _LateralParentData;
      data.offset = Offset((index - _position) * width, 0);
      final weight = (1 - (index - _position).abs()).clamp(0.0, 1.0);
      height += child.size.height * weight;
      child = data.nextSibling;
      index++;
    }
    size = constraints.constrain(Size(width, height));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    context.pushClipRect(
      needsCompositing,
      offset,
      Offset.zero & size,
      (context, offset) => defaultPaint(context, offset),
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final offset = (child.parentData! as _LateralParentData).offset;
    transform.translateByDouble(offset.dx, offset.dy, 0, 1);
  }
}
