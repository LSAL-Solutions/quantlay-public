import 'package:flutter/material.dart';

import '../theme.dart';

/// Semantic surface ownership prevents a sheet nested inside another sheet
/// from looking like a third raised object. Charts keep a rectangular safe area:
/// this primitive paints a ground; it never clips its child to that shape.
class QSurface extends StatelessWidget {
  const QSurface({
    super.key,
    required this.role,
    required this.child,
    this.padding,
    this.adaptToParent = true,
  });
  final QSurfaceRole role;
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final bool adaptToParent;

  /// The role a surface of [role] paints here: a sheet inside a sheet or a
  /// well becomes a well.
  static QSurfaceRole resolve(
    BuildContext context,
    QSurfaceRole role, {
    bool adaptToParent = true,
  }) {
    final parent = QSurfaceScope.maybeOf(context);
    return adaptToParent &&
            role == QSurfaceRole.sheet &&
            (parent == QSurfaceRole.sheet || parent == QSurfaceRole.well)
        ? QSurfaceRole.well
        : role;
  }

  @override
  Widget build(BuildContext context) {
    final actual = resolve(context, role, adaptToParent: adaptToParent);
    final surfaces = QuantlaySurfaces.of(context);
    final radius = BorderRadius.circular(surfaces.radius(actual));
    // The theme's shadow shell: a card's soft outer edge, feathering it into
    // the surface beneath. The ground and a recessed well carry none.
    return QSurfaceScope(
      role: actual,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: surfaces.shadowOf(actual),
        ),
        child: Material(
          color: actual == QSurfaceRole.ground
              ? Colors.transparent
              : surfaces.color(actual),
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          shadowColor: Colors.transparent,
          borderRadius: radius,
          child: Padding(
            padding: padding ?? EdgeInsets.zero,
            child: actual == QSurfaceRole.ground
                ? child
                : QSelectableCard(child: child),
          ),
        ),
      ),
    );
  }
}

/// A card's text can be highlighted and copied. One region per outermost
/// card: a card inside a card is part of its parent's region. A host with no
/// overlay or text localizations (a bare test host) keeps the card as is.
///
/// The region takes focus when it is clicked (so Ctrl+C copies what was
/// selected) but is not a stop for Tab: a card is not a control, and a
/// stop with no name and no focus ring made a keyboard visit every card on
/// a page (twelve on the landing) to reach the next button.
class QSelectableCard extends StatefulWidget {
  const QSelectableCard({super.key, required this.child});
  final Widget child;
  @override
  State<QSelectableCard> createState() => _QSelectableCardState();
}

class _QSelectableCardState extends State<QSelectableCard> {
  final _focus = FocusNode(
    skipTraversal: true,
    debugLabel: 'QSelectableCard',
  );

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SelectionContainer.maybeOf(context) != null ||
          Overlay.maybeOf(context) == null ||
          Localizations.of<MaterialLocalizations>(
                context,
                MaterialLocalizations,
              ) ==
              null
      ? widget.child
      : SelectionArea(focusNode: _focus, child: widget.child);
}

class QSurfaceScope extends InheritedWidget {
  const QSurfaceScope({super.key, required this.role, required super.child});
  final QSurfaceRole role;
  static QSurfaceRole? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<QSurfaceScope>()?.role;
  @override
  bool updateShouldNotify(QSurfaceScope oldWidget) => role != oldWidget.role;
}

/// Prose gets a reading measure; layouts and data columns keep their full width.
class QProse extends StatelessWidget {
  const QProse(this.text, {super.key, this.quiet = false});
  final String text;
  final bool quiet;
  @override
  Widget build(BuildContext context) {
    final style = quiet ? context.qlType.caption : context.qlType.bodyLarge;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth:
              MediaQuery.textScalerOf(context).scale(style.fontSize!) *
              .52 *
              68,
        ),
        child: Text(text, style: style),
      ),
    );
  }
}

/// Related columns belong to one section, rather than a row of identical cards.
/// The group owns spacing and the responsive collapse; children own no wrapper.
class QSurfaceColumns extends StatelessWidget {
  const QSurfaceColumns({
    super.key,
    required this.children,
    this.columns = 3,
    this.minimumColumnWidth = 320,
    this.role,
  });
  final List<Widget> children;
  final int columns;
  final double minimumColumnWidth;
  final QSurfaceRole? role;
  @override
  Widget build(BuildContext context) => QSurface(
    role: role ?? QSurfaceRole.band,
    padding: context.qlSpacing.cardPadding,
    child: LayoutBuilder(
      builder: (context, box) {
        final gap = context.qlSpacing.horizontal(QSpace.roomy);
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final count =
            ((box.maxWidth + gap) / (minimumColumnWidth * scale + gap))
                .floor()
                .clamp(1, columns);
        return Wrap(
          spacing: gap,
          runSpacing: context.qlSpacing.vertical(QSpace.roomy),
          children: [
            for (final child in children)
              SizedBox(
                width: (box.maxWidth - gap * (count - 1)) / count,
                child: child,
              ),
          ],
        );
      },
    ),
  );
}
