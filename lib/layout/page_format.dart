import 'dart:math' as math;

import 'compact_layout.dart';
import '../features/walkthrough/reading_guide.dart';

import 'package:flutter/material.dart';

import '../theme.dart';
import 'adaptation.dart';
import 'spacing.dart';

/// The landing page and inner readers use one width, inset and height budget.
/// Large text keeps its natural flow instead of being scaled or clipped.
class QuantlayPageFormat {
  QuantlayPageFormat.of(BuildContext context)
    : presentation = QuantlayPresentation.of(context),
      spacing = QuantlaySpacing.of(context);
  static const maxWidth = QuantlaySpacing.contentMaxWidth;
  final QuantlayPresentation presentation;
  final QuantlaySpacing spacing;
  bool get compact =>
      !presentation.largeText && presentation.windowHeight <= 1200;
  bool get tight =>
      compact && presentation.width >= 760 && presentation.windowHeight <= 900;
  bool get short => tight && presentation.windowHeight <= 740;
  double get inset => spacing.pageMargin(presentation.width);
  bool hasSidebar(double width) =>
      !presentation.shortWindow && width / presentation.textScale >= 1120;
  double get heroBodyTop => spacing.vertical(
    short || tight
        ? QSpace.tight
        : compact
        ? QSpace.snug
        : QSpace.roomy,
  );
  double get plotHeight => short
      ? 88
      : compact
      ? (presentation.windowHeight * .16).clamp(124.0, 192.0)
      : 280;
  TextStyle title(BuildContext context, {double? width}) =>
      (width ?? presentation.width) / presentation.textScale < 650 || tight
      ? context.qlType.displayMedium
      : context.qlType.displayLarge;
}

/// Use for both the app header and the page body; neither owns separate edges.
class QPageFrame extends StatelessWidget {
  const QPageFrame({
    super.key,
    required this.child,
    this.top = 0,
    this.bottom = 0,
    this.inset = true,
  });
  final Widget child;
  final double top, bottom;
  final bool inset;

  /// How far in from the edges of a box [width] wide the frame's column
  /// starts: the page's inset, more once the column is at its widest. What
  /// runs full bleed (a game's scene) sets its words on the same column the
  /// page under it reads in; on a phone, the phone's margin.
  static double edge(BuildContext context, double width) {
    final inset = QCompact.of(context)
        ? QCompact.margin
        : QuantlayPageFormat.of(context).inset;
    final column = math.min(width - 2 * inset, QuantlayPageFormat.maxWidth);
    return math.max(inset, (width - column) / 2);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(
      horizontal: inset ? (QCompact.of(context) ? QCompact.margin : QuantlayPageFormat.of(context).inset) : 0,
    ).copyWith(top: top, bottom: bottom),
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: QuantlayPageFormat.maxWidth,
        ),
        child: child,
      ),
    ),
  );
}

class QPageTitle extends StatelessWidget {
  const QPageTitle(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) => Semantics(
      header: true,
      headingLevel: 1,
      container: true,
      child: Text(
        title,
        style: QuantlayPageFormat.of(context)
            .title(context, width: bounds.maxWidth),
      ),
    ),
  );
}

/// A section-led heading with its current scope and result alongside it.
/// Controls wrap below the title when space or text scaling requires it.
class QPageMasthead extends StatelessWidget {
  const QPageMasthead({
    super.key,
    required this.title,
    required this.eyebrow,
    this.eyebrowControl,
    this.controls,
    this.compactControls,
    this.supporting,
  });
  final String title, eyebrow;
  final Widget? controls, compactControls, supporting;

  /// The kicker as a control, in the kicker's own place, when the kicker is
  /// itself a choice (What happened's week); [eyebrow] stays its words.
  final Widget? eyebrowControl;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: Padding(
      padding: context.qlSpacing.cardPadding,
      child: LayoutBuilder(
        builder: (context, bounds) => SizedBox(
          width: bounds.maxWidth,
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            gap: QSpace.snug,
            children: [
              QWrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                gap: QSpace.roomy,
                lineGap: QSpace.base,
                children: [
                  if (compactControls != null &&
                      QuantlayPresentation.of(context).compact)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: context.qlSpacing.horizontal(QSpace.tight),
                      children: [
                        Flexible(child: heading(context, bounds.maxWidth)),
                        compactControls!,
                      ],
                    )
                  else
                    heading(context, bounds.maxWidth),
                  if (compactControls == null ||
                      !QuantlayPresentation.of(context).compact)
                    ?controls,
                  // Every page's masthead carries the one shared guide.
                  const ReadingReplay(),
                ],
              ),
              ?supporting,
            ],
          ),
        ),
      ),
    ),
  );

  Widget heading(BuildContext context, double width) => QColumn(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    gap: QSpace.tight,
    children: [
      if (eyebrowControl != null)
        eyebrowControl!
      else if (eyebrow.isNotEmpty)
        Text(eyebrow, style: context.qlType.kicker),
      Semantics(
        header: true,
        headingLevel: 1,
        container: true,
        child: Text(
          title,
          style: QuantlayPageFormat.of(context).title(context, width: width),
        ),
      ),
    ],
  );
}

/// The main story gets two shares; its supporting rail gets one. Both readers
/// inherit the same gutter, rail inset and separating rule.
class QPageColumns extends StatelessWidget {
  const QPageColumns({
    super.key,
    required this.primary,
    required this.secondary,
  });
  final Widget primary, secondary;

  @override
  Widget build(BuildContext context) => QRow(
    crossAxisAlignment: CrossAxisAlignment.start,
    gap: QSpace.roomy,
    children: [
      Expanded(flex: 2, child: primary),
      Expanded(
        child: Container(
          padding: EdgeInsets.only(
            left: context.qlSpacing.horizontal(QSpace.roomy),
          ),
          child: secondary,
        ),
      ),
    ],
  );
}

/// The space left below persistent navigation, with floating controls reserved.
/// Opening cards can spend this budget without guessing at header heights.
class QViewportBudget extends InheritedWidget {
  const QViewportBudget({
    super.key,
    required this.height,
    required super.child,
  });
  final double height;

  static double? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<QViewportBudget>()?.height;

  @override
  bool updateShouldNotify(QViewportBudget oldWidget) =>
      height != oldWidget.height;
}

/// Spend a page's opening budget after measuring the actual title sliver.
/// precedingScrollExtent is stable while scrolling: the chart never resizes
/// just because its header has moved out of view.
class QSliverViewportBudget extends StatelessWidget {
  const QSliverViewportBudget({
    super.key,
    required this.leadingExtent,
    required this.child,
  });
  final double leadingExtent;
  final Widget child;
  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, constraints) => SliverToBoxAdapter(
      child: QViewportBudget(
        height:
            (QViewportBudget.maybeOf(context) ??
                constraints.viewportMainAxisExtent) -
            constraints.precedingScrollExtent -
            leadingExtent,
        child: child,
      ),
    ),
  );
}
