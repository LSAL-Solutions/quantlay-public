import 'dart:math' as math;

import '../layout/compact_layout.dart';

import 'package:flutter/material.dart';

import '../theme.dart';

/// Secondary navigation is one rule and one selected label: the selected
/// tab's piece of the rule stands lifted out of it, in the accent, and slides
/// to the next tab chosen ([QuantlayReaderTheme.tabLift]). A one-panel reader
/// collapses the redundant control while keeping its explanatory sentence.
/// The labels sit centred on the rule at the reader theme's tab size, as
/// large as the width allows ([QuantlayReaderTheme.tabLabelSize]).
class SectionTabs extends StatefulWidget {
  const SectionTabs({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
    required this.caption,
    this.leading = const {},
    this.counts = const {},
  });
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final String caption;

  /// A mark before a tab's label, by index (the live pip before "Live").
  final Map<int, Widget> leading;

  /// A count after a tab's label, by index, in the quieter figure style
  /// (owner 2026-10-05, the board's "Props 212").
  final Map<int, int> counts;
  @override
  State<SectionTabs> createState() => _SectionTabsState();
}

class _SectionTabsState extends State<SectionTabs>
    with SingleTickerProviderStateMixin {
  final keys = <int, GlobalKey>{};

  /// The rule's own box, which the selected tab is measured against.
  final rule = GlobalKey();
  final scroll = ScrollController();

  /// The selected piece's way from the tab it left ([from]).
  late final slide = AnimationController(vsync: this, value: 1);
  late int from = widget.index;
  void reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final target = keys[widget.index]?.currentContext;
    if (mounted && target != null) {
      Scrollable.ensureVisible(
        target,
        alignment: .5,
        duration: context.qlMotion,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    }
  });
  @override
  void initState() {
    super.initState();
    reveal();
  }

  @override
  void didUpdateWidget(SectionTabs old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      from = old.index;
      slide.forward(from: 0);
      reveal();
    }
  }

  @override
  void dispose() {
    slide.dispose();
    scroll.dispose();
    super.dispose();
  }

  /// The space between a mark or a count and its label.
  static const _markGap = 6.0;

  // M3: one label style; the selected tab is told by its ink and its rule,
  // not its weight. The count keeps its proportion to the label.
  TextStyle _labelStyle(BuildContext context, double size) =>
      context.qlType.label.copyWith(fontSize: size);
  TextStyle _countStyle(BuildContext context, double size) {
    final type = context.qlType;
    return type.caption.copyWith(
      fontSize: type.caption.fontSize! * size / type.label.fontSize!,
      color: context.qlScheme.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  /// The label size the row takes at [width]: the theme's tab size when it
  /// fits, else the largest that fits, never under the minimum (the row then
  /// scrolls). Text widths grow with the size, so one measure at the tab size
  /// gives every other.
  (Object, double)? _fitted;
  double _size(BuildContext context, double width, double gap) {
    final theme = QuantlayReaderTheme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final key = (
      width,
      gap,
      scaler,
      theme.tabLabelSize,
      theme.tabLabelMinSize,
      context.qlType.label,
      Object.hashAll(widget.labels),
      Object.hashAll(widget.counts.entries.map((e) => (e.key, e.value))),
      Object.hashAll(widget.leading.keys),
    );
    if (_fitted case (final k, final size) when k == key) return size;
    final top = theme.tabLabelSize;
    double measure(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    var text = 0.0;
    for (final (i, label) in widget.labels.indexed) {
      text += measure(label, _labelStyle(context, top));
      if (widget.counts[i] case final count?) {
        text += measure('$count', _countStyle(context, top));
      }
    }
    // A leading mark is at most an inline icon.
    final fixed =
        gap * (widget.labels.length - 1) +
        _markGap * widget.counts.length +
        (_markGap + QuantlayInfoTokens.inlineIconSize) * widget.leading.length;
    final room = width - fixed;
    final size = text <= room
        ? top
        : math.max(theme.tabLabelMinSize, top * room / text);
    _fitted = (key, size);
    return size;
  }

  /// A tab's label, after its leading mark when it has one.
  Widget _label(BuildContext context, int i, String label, double size) {
    final text = Text(
      label,
      maxLines: 1,
      softWrap: false,
      style: _labelStyle(context, size).copyWith(
        color: widget.index == i
            ? context.qlScheme.onSurface
            : context.qlScheme.onSurfaceVariant,
      ),
    );
    final mark = widget.leading[i];
    final count = widget.counts[i];
    if (mark == null && count == null) return text;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      spacing: _markGap,
      children: [
        ?mark,
        text,
        if (count != null)
          Text(
            '$count',
            key: ValueKey('section-tab-count-$i'),
            style: _countStyle(context, size),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = QuantlayReaderTheme.of(context);
    final palette = QuantlayRegisterTheme.of(context);
    final gap = QCompact.of(context) ? QCompact.gap : theme.tabGap;
    slide.duration = context.qlMotion;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.labels.length > 1)
          CustomPaint(
            key: rule,
            painter: _TabRule(
              rule: rule,
              tabs: keys,
              from: from,
              to: widget.index,
              slide: slide,
              scroll: scroll,
              ruleColor: palette.rule,
              accent: palette.accent,
              thickness: theme.tabRule,
              lift: theme.tabLift,
              crumb: gap,
            ),
            child: LayoutBuilder(
              builder: (context, box) {
                final size = _size(context, box.maxWidth, gap);
                return SingleChildScrollView(
                  controller: scroll,
                  clipBehavior: QCompact.of(context)
                      ? Clip.none
                      : Clip.hardEdge,
                  scrollDirection: Axis.horizontal,
                  // On a phone, centred on the rule while the row fits; wider,
                  // from the column's start, where the page reads (owner
                  // 2026-10-22: "on desktop the tabs left align them not
                  // center on wide views"). A row wider than the page scrolls
                  // from its start.
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: box.maxWidth),
                    child: Row(
                      mainAxisAlignment: QCompact.of(context)
                          ? MainAxisAlignment.center
                          : MainAxisAlignment.start,
                      children: [
                        for (final (i, label) in widget.labels.indexed) ...[
                          if (i > 0) SizedBox(width: gap),
                          MergeSemantics(
                            child: Semantics(
                              selected: widget.index == i,
                              child: TextButton(
                                key: keys.putIfAbsent(i, GlobalKey.new),
                                onPressed: () => widget.onChanged(i),
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  minimumSize: Size(0, theme.tabHeight),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  shape: const RoundedRectangleBorder(),
                                  foregroundColor: widget.index == i
                                      ? context.qlScheme.onSurface
                                      : context.qlScheme.onSurfaceVariant,
                                ),
                                child: Container(
                                  height: theme.tabHeight,
                                  alignment: Alignment.center,
                                  child: _label(context, i, label, size),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        Padding(
          padding: EdgeInsets.only(
            top: context.qlSpacing.vertical(QSpace.snug),
          ),
          child: Text(widget.caption, style: context.qlType.caption),
        ),
      ],
    );
  }
}

/// The section rule across the row's width, broken under the selected tab,
/// whose own piece stands [lift] above it in the accent; between two tabs the
/// piece slides from the one left. Read from the laid-out tabs as it paints,
/// so it follows the row as it scrolls. A piece of the rule shorter than the
/// gap between two tabs is a crumb, and is left out.
class _TabRule extends CustomPainter {
  _TabRule({
    required this.rule,
    required this.tabs,
    required this.from,
    required this.to,
    required this.slide,
    required this.scroll,
    required this.ruleColor,
    required this.accent,
    required this.thickness,
    required this.lift,
    required this.crumb,
  }) : super(repaint: Listenable.merge([slide, scroll]));
  final GlobalKey rule;
  final Map<int, GlobalKey> tabs;
  final int from, to;
  final Animation<double> slide;
  final ScrollController scroll;
  final Color ruleColor, accent;
  final double thickness, lift, crumb;

  /// Tab [i]'s box in the rule's own space, once both are laid out.
  Rect? _tab(int i) {
    final origin = rule.currentContext?.findRenderObject();
    final box = tabs[i]?.currentContext?.findRenderObject();
    if (origin is! RenderBox || box is! RenderBox) return null;
    if (!origin.hasSize || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero, ancestor: origin) & box.size;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final line = Paint()..color = ruleColor;
    final y = size.height - 1;
    void segment(double left, double right) {
      if (right - left >= crumb) {
        canvas.drawRect(Rect.fromLTRB(left, y, right, y + 1), line);
      }
    }

    final target = _tab(to);
    if (target == null) {
      segment(0, size.width);
      return;
    }
    final at = Rect.lerp(
      _tab(from) ?? target,
      target,
      Curves.easeOutCubic.transform(slide.value),
    )!;
    segment(0, at.left - lift);
    segment(at.right + lift, size.width);
    canvas.drawRRect(
      RRect.fromLTRBR(
        at.left,
        y - lift - thickness,
        at.right,
        y - lift,
        Radius.circular(thickness / 2),
      ),
      Paint()..color = accent,
    );
  }

  @override
  bool shouldRepaint(_TabRule old) =>
      old.from != from ||
      old.to != to ||
      old.ruleColor != ruleColor ||
      old.accent != accent ||
      old.thickness != thickness ||
      old.lift != lift ||
      old.crumb != crumb;
}
