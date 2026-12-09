import 'package:flutter/material.dart';

import '../theme/quantlay_component_themes.dart';
import '../theme/quantlay_spacing.dart';
import '../theme/quantlay_type_tokens.dart';

export '../theme/quantlay_spacing.dart';

enum QuantlayDensity { inherited, adaptive, comfortable, compact }

/// Set density once above a page or rail. Every descendant layout and Material
/// control inherits it; no per-card viewport conditions are needed.
class QuantlaySpacingScope extends StatelessWidget {
  const QuantlaySpacingScope({
    super.key,
    required this.child,
    this.density = QuantlayDensity.adaptive,
  });
  final Widget child;
  final QuantlayDensity density;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = QuantlaySpacing.of(context);
    final compact = switch (density) {
      QuantlayDensity.inherited => current.compact,
      QuantlayDensity.comfortable => false,
      QuantlayDensity.compact => true,
      QuantlayDensity.adaptive =>
        MediaQuery.sizeOf(context).width >= 1000 &&
            MediaQuery.sizeOf(context).height -
                    MediaQuery.viewPaddingOf(context).vertical <=
                1200 &&
            MediaQuery.textScalerOf(context).scale(16) <= 16 * 1.3,
    };
    if (current.compact == compact &&
        theme.filledButtonTheme.style?.padding?.resolve({}) ==
            current.controlPadding &&
        theme.chipTheme.padding == current.chipPadding) {
      return child;
    }
    return Theme(
      data: QuantlayComponentThemes.withSpacing(
        theme.copyWith(
          extensions: [
            ...theme.extensions.values.where(
              (value) => value is! QuantlaySpacing,
            ),
            current.copyWith(compact: compact),
          ],
        ),
      ),
      child: child,
    );
  }
}

/// Containers own sibling spacing. The inherited density affects only the
/// vertical axis; chart dimensions and Material targets remain explicit.
class QFlex extends StatelessWidget {
  const QFlex({
    super.key,
    required this.direction,
    required this.children,
    this.gap = QSpace.base,
    this.mainAxisAlignment = MainAxisAlignment.start,
    this.mainAxisSize = MainAxisSize.max,
    this.crossAxisAlignment = CrossAxisAlignment.center,
    this.textDirection,
    this.verticalDirection = VerticalDirection.down,
    this.textBaseline,
    this.clipBehavior = Clip.none,
  });
  final Axis direction;
  final List<Widget> children;
  final QSpace gap;
  final MainAxisAlignment mainAxisAlignment;
  final MainAxisSize mainAxisSize;
  final CrossAxisAlignment crossAxisAlignment;
  final TextDirection? textDirection;
  final VerticalDirection verticalDirection;
  final TextBaseline? textBaseline;
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    final space = QuantlaySpacing.of(context);
    return Flex(
      direction: direction,
      mainAxisAlignment: mainAxisAlignment,
      mainAxisSize: mainAxisSize,
      crossAxisAlignment: crossAxisAlignment,
      textDirection: textDirection,
      verticalDirection: verticalDirection,
      textBaseline: textBaseline,
      clipBehavior: clipBehavior,
      spacing: direction == Axis.vertical
          ? space.vertical(gap)
          : space.horizontal(gap),
      children: children,
    );
  }
}

class QColumn extends QFlex {
  const QColumn({
    super.key,
    required super.children,
    super.gap,
    super.mainAxisAlignment,
    super.mainAxisSize,
    super.crossAxisAlignment,
    super.textDirection,
    super.verticalDirection,
    super.textBaseline,
    super.clipBehavior,
  }) : super(direction: Axis.vertical);
}

class QRow extends QFlex {
  const QRow({
    super.key,
    required super.children,
    super.gap,
    super.mainAxisAlignment,
    super.mainAxisSize,
    super.crossAxisAlignment,
    super.textDirection,
    super.verticalDirection,
    super.textBaseline,
    super.clipBehavior,
  }) : super(direction: Axis.horizontal);
}

class QWrap extends StatelessWidget {
  const QWrap({
    super.key,
    required this.children,
    this.gap = QSpace.tight,
    this.lineGap = QSpace.tight,
    this.alignment = WrapAlignment.start,
    this.runAlignment = WrapAlignment.start,
    this.crossAxisAlignment = WrapCrossAlignment.start,
    this.textDirection,
    this.verticalDirection = VerticalDirection.down,
    this.clipBehavior = Clip.none,
  });
  final List<Widget> children;
  final QSpace gap, lineGap;
  final WrapAlignment alignment, runAlignment;
  final WrapCrossAlignment crossAxisAlignment;
  final TextDirection? textDirection;
  final VerticalDirection verticalDirection;
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    final space = QuantlaySpacing.of(context);
    return Wrap(
      spacing: space.horizontal(gap),
      runSpacing: space.vertical(lineGap),
      alignment: alignment,
      runAlignment: runAlignment,
      crossAxisAlignment: crossAxisAlignment,
      textDirection: textDirection,
      verticalDirection: verticalDirection,
      clipBehavior: clipBehavior,
      children: children,
    );
  }
}

class QGap extends StatelessWidget {
  const QGap(this.size, {super.key, this.axis = Axis.vertical});
  final QSpace size;
  final Axis axis;
  @override
  Widget build(BuildContext context) {
    final space = QuantlaySpacing.of(context);
    return SizedBox(
      height: axis == Axis.vertical ? space.vertical(size) : null,
      width: axis == Axis.horizontal ? space.horizontal(size) : null,
    );
  }
}

/// Running prose held to the type theme's measure
/// ([QuantlayTypeTokens.measure]) at the start of whatever is wider, so a
/// sentence never runs the width of a wide page.
class QMeasure extends StatelessWidget {
  const QMeasure({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.topStart,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: QuantlayTypeTokens.of(context).measure,
      ),
      child: child,
    ),
  );
}
