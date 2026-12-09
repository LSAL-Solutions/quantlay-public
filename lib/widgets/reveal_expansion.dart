import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme.dart';
import 'conversation_dock.dart';

/// An opened mobile detail stays inside the reading viewport. The reveal waits
/// for layout/expansion to settle; oversized details begin at their heading.
class QRevealExpansion extends StatefulWidget {
  const QRevealExpansion({
    super.key,
    required this.expanded,
    required this.child,
  });
  final bool expanded;
  final Widget child;
  @override
  State<QRevealExpansion> createState() => _QRevealExpansionState();
}

class _QRevealExpansionState extends State<QRevealExpansion> {
  final target = GlobalKey();
  Timer? pending;
  bool initialized = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!initialized) {
      initialized = true;
      schedule();
    }
  }

  @override
  void didUpdateWidget(QRevealExpansion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expanded != widget.expanded) schedule();
  }

  void schedule() {
    pending?.cancel();
    if (!widget.expanded || MediaQuery.sizeOf(context).width >= 760) return;
    pending = Timer(
      QuantlayMotion.durationOf(context) + const Duration(milliseconds: 48),
      reveal,
    );
  }

  void reveal() {
    if (!mounted || !widget.expanded) return;
    final anchor = target.currentContext;
    final box = anchor?.findRenderObject();
    final scroll = Scrollable.maybeOf(context, axis: Axis.vertical);
    if (box is! RenderBox || !box.hasSize || scroll == null) return;
    final position = scroll.position;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null || !position.hasContentDimensions) return;
    final inset = context.qlSpacing.vertical(QSpace.base);
    // Reserve the site's floating mobile controls and the device safe area.
    final bottom = ConversationDock.collapsedFootprint(context) + inset;
    final leading = viewport.getOffsetToReveal(box, 0).offset - inset;
    final trailing = viewport.getOffsetToReveal(box, 1).offset + bottom;
    final oversized =
        box.size.height > position.viewportDimension - inset - bottom;
    final destination = oversized || leading < position.pixels
        ? leading
        : trailing > position.pixels
        ? trailing
        : position.pixels;
    final offset = destination.clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((offset - position.pixels).abs() < 1) return;
    final duration = QuantlayMotion.durationOf(context);
    if (duration == Duration.zero) {
      position.jumpTo(offset);
    } else {
      position.animateTo(
        offset,
        duration: duration,
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    pending?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<SizeChangedLayoutNotification>(
        onNotification: (_) {
          schedule();
          return false;
        },
        child: SizeChangedLayoutNotifier(
          child: KeyedSubtree(key: target, child: widget.child),
        ),
      );
}

/// Native expansion behavior and theme, plus the shared mobile reveal.
class QExpansionTile extends StatefulWidget {
  const QExpansionTile({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.leading,
    this.trailing,
    this.initiallyExpanded = false,
    this.maintainState = false,
    this.onExpansionChanged,
    this.tilePadding,
    this.childrenPadding,
    this.controlAffinity,
    this.expandedCrossAxisAlignment,
    this.expandedAlignment,
    this.shape,
    this.collapsedShape,
    this.dense,
    this.minTileHeight,
    this.inlineControl = false,
  });

  /// A disclosure row of low rank: the chevron follows the title text
  /// instead of holding the far end, so the row reads as a line, not a bar.
  final bool inlineControl;
  final Widget title;
  final Widget? subtitle, leading, trailing;
  final List<Widget> children;
  final bool initiallyExpanded, maintainState;
  final ValueChanged<bool>? onExpansionChanged;
  final EdgeInsetsGeometry? tilePadding, childrenPadding;
  final ListTileControlAffinity? controlAffinity;
  final CrossAxisAlignment? expandedCrossAxisAlignment;
  final Alignment? expandedAlignment;
  final ShapeBorder? shape, collapsedShape;
  final bool? dense;
  final double? minTileHeight;
  @override
  State<QExpansionTile> createState() => _QExpansionTileState();
}

class _QExpansionTileState extends State<QExpansionTile> {
  late bool expanded = widget.initiallyExpanded;
  @override
  Widget build(BuildContext context) => QRevealExpansion(
    expanded: expanded,
    child: ExpansionTile(
      title: widget.inlineControl
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: widget.title),
                const SizedBox(width: 4),
                AnimatedRotation(
                  turns: expanded ? .5 : 0,
                  duration: QuantlayMotion.durationOf(context),
                  child: Icon(
                    Icons.expand_more,
                    size: 16,
                    color: context.qlScheme.onSurfaceVariant,
                  ),
                ),
              ],
            )
          : widget.title,
      showTrailingIcon: !widget.inlineControl,
      subtitle: widget.subtitle,
      leading: widget.leading,
      trailing: widget.trailing,
      initiallyExpanded: widget.initiallyExpanded,
      maintainState: widget.maintainState,
      tilePadding: widget.tilePadding,
      childrenPadding: widget.childrenPadding,
      controlAffinity: widget.controlAffinity,
      expandedCrossAxisAlignment: widget.expandedCrossAxisAlignment,
      expandedAlignment: widget.expandedAlignment,
      shape: widget.shape,
      collapsedShape: widget.collapsedShape,
      dense: widget.dense,
      minTileHeight: widget.minTileHeight,
      onExpansionChanged: (value) {
        setState(() => expanded = value);
        widget.onExpansionChanged?.call(value);
      },
      children: widget.children,
    ),
  );
}
