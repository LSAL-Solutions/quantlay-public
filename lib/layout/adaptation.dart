import 'compact_layout.dart';

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Presentation only. A narrow mouse window and a touch window use the same
/// readable composition; authorization, queries and saved worlds live elsewhere.
enum QuantlayProfile { compactReading, wideShort, roomy, wide }

@immutable
class QuantlayPresentation {
  const QuantlayPresentation({
    required this.width,
    required this.height,
    required this.windowHeight,
    required this.textScale,
    required this.keyboardInset,
    required this.safeInsets,
    required this.reducedMotion,
    required this.platform,
    required this.web,
    required this.mouseConnected,
  });

  factory QuantlayPresentation.of(BuildContext context, [BoxConstraints? box]) {
    // Each aspect on its own, so a subtree depends only on what it reads:
    // a keyboard inset never rebuilds a reader of the window size.
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final viewPadding = MediaQuery.viewPaddingOf(context);
    return QuantlayPresentation(
      // Local constraints already reflect their owner's padding. Never inset
      // them a second time. Window fallbacks are used outside LayoutBuilder.
      width: box?.hasBoundedWidth == true
          ? box!.maxWidth
          : size.width - padding.horizontal,
      height: box?.hasBoundedHeight == true
          ? box!.maxHeight
          : size.height - padding.vertical - viewInsets.bottom,
      windowHeight: size.height - viewPadding.vertical,
      textScale: MediaQuery.textScalerOf(context).scale(16) / 16,
      keyboardInset: viewInsets.bottom,
      safeInsets: viewPadding,
      // Not accessible navigation: this site keeps web semantics on,
      // which reports it for every reader.
      reducedMotion: MediaQuery.disableAnimationsOf(context),
      platform: Theme.of(context).platform,
      web: kIsWeb,
      mouseConnected: RendererBinding.instance.mouseTracker.mouseIsConnected,
    );
  }

  final double width, height, windowHeight, textScale, keyboardInset;
  final EdgeInsets safeInsets;
  final bool reducedMotion, web, mouseConnected;
  final TargetPlatform platform;
  bool get editing => keyboardInset > 0;
  bool get shortWindow => windowHeight < 540;
  bool get compact => width < 760 || shortWindow;
  bool get largeText => textScale > 1.3;
  // Shorter desktop windows need less vertical ceremony around the content.
  // Use the full window height so scrolling and the keyboard do not change it.
  bool get compactDesktop =>
      width >= 1000 && !shortWindow && windowHeight <= 1000 && !largeText;
  bool get focusedDetail => compact || width / textScale < 600;
  bool get compressedHeader => shortWindow || editing;
  // News lives in the page; the shared header stays focused on navigation.
  bool get showHeaderFeed => false;
  double get toolbarHeight => compressedHeader ? 56 : 64;
  static const innerSchedulePadding = EdgeInsets.symmetric(vertical: 2);
  double get innerScheduleHeight => 4 + math.max(48, 44 * textScale);
  double get pageInset => width < 760
      ? 16
      : width >= 1000
      ? 40
      : 24;
  double get panelInset => width < 600 ? 16 : 24;
  bool get allowAmbientMotion => !compact && !reducedMotion;
  bool get canSplitAnalysis =>
      width >= 680 && width / math.max(1, textScale) >= 680 && height >= 280;
  QuantlayProfile get profile => width / math.max(1, textScale) < 680
      ? QuantlayProfile.compactReading
      : shortWindow
      ? QuantlayProfile.wideShort
      : width < 1100
      ? QuantlayProfile.roomy
      : QuantlayProfile.wide;
}

/// Content-led 3:2 comparison, never two fixed-height scroll panes. Minimum
/// readable widths and enlarged text take precedence over the chosen ratio.
class AnalysisPair extends StatelessWidget {
  const AnalysisPair({
    super.key,
    required this.primary,
    required this.support,
    this.gap = 20,
    this.supportOffset = 24,
    this.primaryFlex = 3,
    this.supportFlex = 2,
    this.equalHeight = false,
  });
  final Widget primary;

  /// None where the page shows the support elsewhere (a phone's own card):
  /// the pair is then its primary alone, with no gap left for the other.
  final Widget? support;
  final double gap, supportOffset;
  final int primaryFlex, supportFlex;
  final bool equalHeight;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final layout = QuantlayPresentation.of(context, box);
      final support = this.support;
      if (QCompact.of(context)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: QCompact.blockGap,
          children: [primary, ?support],
        );
      }
      if (support == null) return primary;
      if (layout.canSplitAnalysis && equalHeight) {
        return _MatchedColumns(
          gap: gap,
          leading: primaryFlex,
          trailing: supportFlex,
          children: [primary, support],
        );
      }
      return Flex(
        direction: layout.canSplitAnalysis ? Axis.horizontal : Axis.vertical,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: gap,
        children: layout.canSplitAnalysis
            ? [
                Expanded(flex: primaryFlex, child: primary),
                Expanded(
                  flex: supportFlex,
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: layout.shortWindow ? 0 : supportOffset,
                    ),
                    child: support,
                  ),
                ),
              ]
            : [primary, support],
      );
    },
  );
}

/// Measures real content before matching the outer surfaces. Unlike intrinsic
/// sizing this also works with chart LayoutBuilders and enlarged type.
class _MatchedColumns extends MultiChildRenderObjectWidget {
  const _MatchedColumns({
    required this.gap,
    required this.leading,
    required this.trailing,
    required super.children,
  });
  final double gap;
  final int leading, trailing;
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _MatchedColumnsBox(gap, leading, trailing);
  @override
  void updateRenderObject(
    BuildContext context,
    _MatchedColumnsBox renderObject,
  ) => renderObject.update(gap, leading, trailing);
}

class _MatchedColumnData extends ContainerBoxParentData<RenderBox> {}

class _MatchedColumnsBox extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _MatchedColumnData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _MatchedColumnData> {
  _MatchedColumnsBox(this.gap, this.leading, this.trailing);
  double gap;
  int leading, trailing;
  void update(double space, int first, int second) {
    if (gap == space && leading == first && trailing == second) return;
    gap = space;
    leading = first;
    trailing = second;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _MatchedColumnData) {
      child.parentData = _MatchedColumnData();
    }
  }

  @override
  void performLayout() {
    final first = firstChild!, second = childAfter(first)!;
    final available = (constraints.maxWidth - gap).clamp(0.0, double.infinity);
    final left = available * leading / (leading + trailing),
        right = available - left;
    first.layout(BoxConstraints.tightFor(width: left), parentUsesSize: true);
    second.layout(BoxConstraints.tightFor(width: right), parentUsesSize: true);
    final height = first.size.height > second.size.height
        ? first.size.height
        : second.size.height;
    // Keep height loose so a child loading data can invalidate this layout.
    // A tight height would isolate that update behind a relayout boundary.
    first.layout(
      BoxConstraints(minWidth: left, maxWidth: left, minHeight: height),
      parentUsesSize: true,
    );
    second.layout(
      BoxConstraints(minWidth: right, maxWidth: right, minHeight: height),
      parentUsesSize: true,
    );
    (first.parentData! as _MatchedColumnData).offset = Offset.zero;
    (second.parentData! as _MatchedColumnData).offset = Offset(left + gap, 0);
    size = constraints.constrain(Size(constraints.maxWidth, height));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
