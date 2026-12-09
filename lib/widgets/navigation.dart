import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../model/navigation_destinations.dart';
import '../theme.dart';
import 'navigation_shapes.dart';
import 'navigation_rule.dart';

/// Where the destinations sit. The page decides this from the window width,
/// so page margins cannot change the arrangement.
enum QuantlayNavigationPlacement { tray, header, bar }

/// Four persistent geometric destinations. Narrow rows drop the connecting
/// tail, then inactive labels. Only an accessibility or physical constraint
/// that cannot fit four targets uses the current mark and name as a dropdown.
class QuantlayNavigation extends StatelessWidget {
  const QuantlayNavigation({
    super.key,
    required this.selected,
    required this.onSelect,
    this.placement = QuantlayNavigationPlacement.tray,
    this.onMenuOpened,
    this.onSupport,
  });

  /// The active section (its place in `SectionNavigation.paths`); a
  /// section the navigation has no destination for selects none. [onSelect]
  /// is handed sections too, never positions in the row.
  final int selected;
  final ValueChanged<int> onSelect;
  final QuantlayNavigationPlacement placement;

  /// The selected destination's position in the row, or -1.
  int get _slot => quantlayDestinationSlot(selected);
  final VoidCallback? onMenuOpened, onSupport;

  /// Destination identity, order and shape mapping, shared with the compact
  /// bar and the section list.
  static const items = quantlayDestinations;

  /// Centred tray metrics: the destinations row, then a divider the width of
  /// the tray.
  static const trayHeight = 100.0, trayMaxWidth = 760.0;

  /// Bottom bar metrics, before the bottom safe-area inset.
  static const barHeight = 80.0;

  /// How far the live feed reaches past the navigation above it. 13:8 is the
  /// Fibonacci pair nearest the golden section at this scale: wide enough
  /// that the band reads as its own thing, close enough that it looks
  /// intended rather than arbitrary.
  static const feedRatio = 13 / 8;

  /// The feed's width for a navigation of [navWidth], never wider than the
  /// room [available].
  static double feedWidth(double navWidth, double available) =>
      math.min(available, navWidth * feedRatio);

  /// The Material divider that separates the navigation from the content.
  static const dividerThickness = 1.0;

  /// Total height of each arrangement, divider included.
  static const trayExtent = trayHeight + 8;

  static const _desktopSlot = Size(64, 48), _compactSlot = Size(56, 38);
  static const _selectionLineRegion = 8.0;

  /// The label role for each arrangement: 14/500 in the tray, 12/500 in the
  /// bottom bar. Both come from the text theme.
  static TextStyle _labelStyle(BuildContext context, {required bool compact}) =>
      compact ? context.qlText.labelMedium! : context.qlText.labelLarge!;

  /// True when every destination can show the chosen label form in full at
  /// the requested text size. Measured, not inferred from device names.
  static bool _labelsFit(
    BuildContext context,
    double cellWidth, {
    required bool compact,
    required bool shortLabels,
  }) {
    final scaler = MediaQuery.textScalerOf(context);
    final style = _labelStyle(context, compact: compact);
    // Short labels are already the compressed form, so they are allowed a
    // tighter gutter before the list fallback takes over.
    final gutter = shortLabels ? 4 : 8;
    for (final destination in items) {
      final painter = TextPainter(
        text: TextSpan(
          text: shortLabels ? destination.compactLabel : destination.label,
          style: style,
        ),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final labelRoom = compact
          ? barHeight - 16 - _compactSlot.height - 6
          : trayHeight - 24 - _desktopSlot.height - 6;
      final fits =
          painter.width <= cellWidth - gutter && painter.height <= labelRoom;
      painter.dispose();
      if (!fits) return false;
    }
    return true;
  }

  static Size _measureLabel(
    BuildContext context,
    String label,
    TextStyle style,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final size = painter.size;
    painter.dispose();
    return size;
  }

  /// Whether there is anything to navigate between. With no destinations
  /// the navigation draws nothing and the header keeps no room for it.
  static bool get present => items.isNotEmpty;

  static double headerLabelHeight(BuildContext context) => _measureLabel(
    context,
    present ? items.first.label : 'Games',
    _labelStyle(context, compact: true),
  ).height;

  /// The settled header uses only the room needed for every complete label.
  static double preferredHeaderWidth(BuildContext context) {
    if (!present) return 0;
    final geometry = QuantlayNavigationLayout.of(context);
    return items
            .map(
              (d) => math.max(
                geometry.targetExtent,
                _measureLabel(
                      context,
                      d.label,
                      _labelStyle(context, compact: true),
                    ).width +
                    24,
              ),
            )
            .reduce(math.max) *
        items.length;
  }

  @override
  Widget build(BuildContext context) => !present
      ? const SizedBox.shrink()
      : Semantics(
    container: true,
    explicitChildNodes: true,
    label: 'Primary navigation',
    child: LayoutBuilder(
      builder: (context, constraints) =>
          placement == QuantlayNavigationPlacement.bar
          ? _bar(context, constraints.maxWidth)
          : _horizontal(context, constraints),
    ),
  );

  Widget _horizontal(BuildContext context, BoxConstraints bounds) {
    final geometry = QuantlayNavigationLayout.of(context);
    final viewport = MediaQuery.sizeOf(context).width;
    final header = placement == QuantlayNavigationPlacement.header;
    final width = math.max(
      0.0,
      math.min(
        header ? preferredHeaderWidth(context) : trayMaxWidth,
        header ? bounds.maxWidth : bounds.maxWidth - 32,
      ),
    );
    final style = _labelStyle(context, compact: header);
    final labels = [
      for (final item in items) _measureLabel(context, item.label, style),
    ];
    final labelHeight = labels.map((label) => label.height).reduce(math.max);
    final height = header
        ? math.min(math.max(64.0, labelHeight + 16), bounds.maxHeight)
        : trayExtent - 32;
    final allLabels =
        viewport >= geometry.allLabelsFrom &&
        labels.every((label) => label.width + 8 <= width / items.length);
    final extent = viewport < geometry.smallMarksBelow
        ? geometry.smallMarkExtent
        : allLabels && !header
        ? geometry.trayMarkExtent
        : geometry.markExtent;
    final slot = Size(extent + geometry.labelGap * 2, extent);
    final current = _slot;
    final minimums = [
      for (var i = 0; i < items.length; i++)
        math.max(
          geometry.targetExtent,
          (allLabels || i == current) ? labels[i].width + 8 : 0.0,
        ),
    ];
    final minimumWidth = minimums.reduce((a, b) => a + b);
    final fits =
        minimumWidth <= width &&
        extent + geometry.labelGap + labelHeight <= height;
    final widths = allLabels
        ? List<double>.filled(items.length, width / items.length)
        : [
            for (final minimum in minimums)
              minimum + math.max(0, width - minimumWidth) / items.length,
          ];
    Widget row = fits
        ? _row(
            context,
            slot: slot,
            scale: 1,
            extent: extent,
            compact: header,
            shortLabels: false,
            widths: widths,
            activeLabelOnly: !allLabels,
            labelHeight: labelHeight,
          )
        : _sections(context);
    // Inactive labels leave only after the tail has gone. The line's equal
    // cells are never used for a row that gives the current word extra room.
    row = NavigationField(
      selected: current,
      enabled: fits && allLabels && viewport >= geometry.tailFrom,
      child: row,
    );
    return Center(
      child: Material(
        type: MaterialType.transparency,
        child: SizedBox(
          width: width,
          height: header ? height : trayExtent,
          child: Padding(
            padding: header
                ? EdgeInsets.zero
                : const EdgeInsets.only(top: 12, bottom: 20),
            child: row,
          ),
        ),
      ),
    );
  }

  Widget _bar(BuildContext context, double available) {
    final fits = _labelsFit(
      context,
      available / items.length,
      compact: true,
      shortLabels: true,
    );
    return Material(
      type: MaterialType.transparency,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: dividerThickness),
          SafeArea(
            top: false,
            child: SizedBox(
              height: barHeight,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: fits
                    ? _row(
                        context,
                        slot: _compactSlot,
                        scale: .75,
                        compact: true,
                        shortLabels: true,
                      )
                    : _sections(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context, {
    required Size slot,
    required double scale,
    required bool compact,
    required bool shortLabels,
    double? extent,
    List<double>? widths,
    bool activeLabelOnly = false,
    double? labelHeight,
  }) => Row(
    children: [
      for (final (index, destination) in items.indexed)
        if (widths == null)
          Expanded(
            child: _Destination(
              key: ValueKey('nav-${destination.section}'),
              destination: destination,
              selected: index == _slot,
              onTap: () => onSelect(destination.section),
              slot: slot,
              scale: scale,
              extent: extent,
              compact: compact,
              shortLabels: shortLabels,
            ),
          )
        else
          SizedBox(
            width: widths[index],
            child: _Destination(
              key: ValueKey('nav-${destination.section}'),
              destination: destination,
              selected: index == _slot,
              onTap: () => onSelect(destination.section),
              slot: slot,
              scale: scale,
              extent: extent,
              compact: compact,
              shortLabels: shortLabels,
              showLabel: !activeLabelOnly || index == _slot,
              labelHeight: labelHeight,
            ),
          ),
    ],
  );

  Widget _sections(BuildContext context) => Center(
    child: QuantlayNavigationDropdown(
      selected: selected,
      onSelect: onSelect,
      onOpened: onMenuOpened,
      onSupport: onSupport,
    ),
  );
}

/// An exceptional fallback, still named by the current destination. Every
/// row uses the same mark as the open navigation; Escape and focus handling
/// come from Material's anchored menu.
class QuantlayNavigationDropdown extends StatefulWidget {
  const QuantlayNavigationDropdown({
    super.key,
    required this.selected,
    required this.onSelect,
    this.onOpened,
    this.onSupport,
  });
  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback? onOpened, onSupport;

  @override
  State<QuantlayNavigationDropdown> createState() =>
      _QuantlayNavigationDropdownState();
}

class _QuantlayNavigationDropdownState
    extends State<QuantlayNavigationDropdown> {
  final triggerFocus = FocusNode(debugLabel: 'Current navigation destination');
  final firstItemFocus = FocusNode(debugLabel: 'First navigation destination');
  final menu = MenuController();

  @override
  void dispose() {
    triggerFocus.dispose();
    firstItemFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final current = quantlayDestinationFor(selected);
    final geometry = QuantlayNavigationLayout.of(context);
    return MenuAnchor(
      controller: menu,
      childFocusNode: triggerFocus,
      onOpen: () {
        widget.onOpened?.call();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && menu.isOpen) firstItemFocus.requestFocus();
        });
      },
      // It floats: the menu theme's shadow, never a hairline.
      style: const MenuStyle(),
      menuChildren: [
        for (final (i, destination) in quantlayDestinations.indexed)
          Semantics(
            selected: selected == destination.section,
            child: MenuItemButton(
              key: ValueKey('nav-section-${destination.section}'),
              focusNode: i == 0 ? firstItemFocus : null,
              leadingIcon: ShapeMark(
                destination: destination,
                selected: selected == destination.section,
                extent: geometry.smallMarkExtent,
                showSelectionLine: false,
              ),
              trailingIcon: selected == destination.section
                  ? const Icon(Icons.check)
                  : null,
              onPressed: () => widget.onSelect(destination.section),
              child: Text(
                destination.label,
                style: context.qlType.body.copyWith(
                  color: selected == destination.section
                      ? context.qlNav.selectedLabel
                      : context.qlNav.inactive,
                ),
              ),
            ),
          ),
        if (widget.onSupport != null)
          MenuItemButton(
            onPressed: widget.onSupport,
            child: const Text('Support the work'),
          ),
      ],
      builder: (context, controller, _) => Semantics(
        expanded: controller.isOpen,
        child: TextButton(
          key: const ValueKey('nav-sections'),
          focusNode: triggerFocus,
          style: QuantlayComponentThemes.navigationSections(context).copyWith(
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 8),
            ),
          ),
          onPressed: () =>
              controller.isOpen ? controller.close() : controller.open(),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (current != null) ...[
                ShapeMark(
                  destination: current,
                  selected: true,
                  extent: geometry.smallMarkExtent,
                  showSelectionLine: false,
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(current?.label ?? 'Navigation', maxLines: 1),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.expand_more, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

/// One destination: its silhouette, the reserved selection-marker position,
/// and its label. The whole area is the target, including the label.
class _Destination extends StatefulWidget {
  const _Destination({
    super.key,
    required this.destination,
    required this.selected,
    required this.onTap,
    required this.slot,
    required this.scale,
    required this.compact,
    required this.shortLabels,
    this.extent,
    this.showLabel = true,
    this.labelHeight,
  });
  final QuantlayDestination destination;
  final bool selected;
  final VoidCallback onTap;
  final Size slot;
  final double scale;
  final bool compact, shortLabels, showLabel;
  final double? extent, labelHeight;
  @override
  State<_Destination> createState() => _DestinationState();
}

class _DestinationState extends State<_Destination> {
  final states = WidgetStatesController();
  @override
  void initState() {
    super.initState();
    states.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    states.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nav = context.qlNav;
    final hovered = states.value.contains(WidgetState.hovered);
    final focused = states.value.contains(WidgetState.focused);
    final pressed = states.value.contains(WidgetState.pressed);
    final motion = context.qlMotion;
    return Semantics(
      container: true,
      button: true,
      selected: widget.selected,
      label: widget.destination.label,
      onTap: widget.onTap,
      child: ExcludeSemantics(
        child: Tooltip(
          message: widget.destination.label,
          excludeFromSemantics: true,
          child: InkWell(
            statesController: states,
            onTap: widget.onTap,
            // The highlight is the destination's own silhouette, drawn behind
            // the mark, so hovering a capsule lights a capsule. A box around
            // the icon and its label would be a different shape from the one
            // the reader is pointing at.
            hoverColor: Colors.transparent,
            focusColor: Colors.transparent,
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
            borderRadius: BorderRadius.circular(context.qlShapes.lgInc),
            child: Container(
              constraints: BoxConstraints(
                minWidth: QuantlayNavigationLayout.of(context).targetExtent,
                minHeight: QuantlayNavigationLayout.of(context).targetExtent,
              ),
              // A foreground outline: focus is visible without taking layout
              // space, so labels never shift when focus moves.
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(context.qlShapes.lgInc),
                border: Border.all(
                  color: focused ? nav.focus : Colors.transparent,
                  width: 2,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ShapeMark(
                    destination: widget.destination,
                    selected: widget.selected,
                    slot: widget.slot,
                    extent: widget.extent,
                    showSelectionLine: false,
                    scale: widget.scale,
                    pressed: pressed,
                    hovered: hovered || pressed,
                    motion: motion,
                  ),
                  SizedBox(
                    height: QuantlayNavigationLayout.of(context).labelGap,
                  ),
                  SizedBox(
                    height: widget.labelHeight,
                    child: !widget.showLabel
                        ? null
                        : Text(
                            widget.shortLabels
                                ? widget.destination.compactLabel
                                : widget.destination.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                QuantlayNavigation._labelStyle(
                                  context,
                                  compact: widget.compact,
                                ).copyWith(
                                  // One clay thing in the row: the destination the
                                  // reader is on. A pointer over another one darkens
                                  // its label rather than claiming the state.
                                  color: widget.selected
                                      ? nav.selectedLabel
                                      : hovered
                                      ? context.qlScheme.onSurface
                                      : nav.inactive,
                                ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A destination's silhouette in a fixed slot, with the selection line
/// reserved below it so nothing shifts when selection moves.
class ShapeMark extends StatelessWidget {
  const ShapeMark({
    super.key,
    required this.destination,
    required this.selected,
    this.slot,
    this.extent,
    this.scale = 1,
    this.pressed = false,
    this.hovered = false,
    this.motion = Duration.zero,
    this.showSelectionLine = true,
  });
  final QuantlayDestination destination;
  final bool selected;

  /// Lights the destination's own silhouette behind the mark. It lives here
  /// so every arrangement that draws a mark highlights the same way: the
  /// tray, the compact header row, and the overflow list.
  final bool hovered;

  /// Fixed visual slot. Ignored when [extent] is given.
  final Size? slot;

  /// Draws the silhouette inside a square of this size, for list rows.
  final double? extent;
  final double scale;
  final bool pressed;
  final Duration motion;
  final bool showSelectionLine;

  @override
  Widget build(BuildContext context) {
    final nav = context.qlNav;
    final factor = extent != null
        ? extent! / math.max(destination.width, destination.height)
        : scale;
    final width = destination.width * factor;
    final height = destination.height * factor;
    // A shadow in the destination's own shape: clearly larger than the mark,
    // filled in the hover tone and feathered outward by a shaped blur, so it
    // reads as a soft halo the silhouette sits in rather than a chip behind
    // it. One factor on both sides keeps the halo the same shape as the mark;
    // inflating width and height by different amounts would turn a square
    // into a rectangle.
    const highlightScale = 1.75;
    final highlight = IgnorePointer(
      child: AnimatedContainer(
        width: width * highlightScale,
        height: height * highlightScale,
        duration: motion,
        curve: Curves.easeOutCubic,
        decoration: ShapeDecoration(
          shape: quantlayShapeBorder(destination.shape, scale: highlightScale),
          color: hovered ? nav.hover : Colors.transparent,
          shadows: hovered
              ? [BoxShadow(color: nav.hover, blurRadius: 10, spreadRadius: 1)]
              : const [],
        ),
      ),
    );
    final silhouette = AnimatedScale(
      // A brief compression on press; the hit area and text do not move.
      scale: motion != Duration.zero && pressed ? .96 : 1,
      duration: motion == Duration.zero
          ? Duration.zero
          : const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      // The destination takes its active state in the frame of the touch:
      // feedback belongs to the input, never to the page arriving. One
      // signal for one state: the current mark keeps its silhouette and
      // takes clay in its stroke, as its label does. Nothing fills it; a
      // filled mark is the one shape in the row a reader cannot name, and
      // the marks are where the live-game counts are meant to live.
      child: Container(
        key: const ValueKey('shape-mark-silhouette'),
        width: width,
        height: height,
        decoration: ShapeDecoration(
          color: Colors.transparent,
          shape: quantlayShapeBorder(
            destination.shape,
            side: BorderSide(
              color: selected ? nav.selectedLabel : nav.inactive,
              width: 2,
            ),
          ),
        ),
      ),
    );
    // In a navigation row the mark draws its destination's share of the
    // row's line behind itself, so the line passes through the marks'
    // centres whatever the row's layout. Lists and bars draw no line.
    final field = slot == null ? null : NavigationLineScope.maybeOf(context);
    final row = field?.enabled == true ? field : null;
    final index = quantlayDestinations.indexOf(destination);
    final current =
        row == null ||
            row.selected < 0 ||
            row.selected >= quantlayDestinations.length
        ? null
        : quantlayDestinations[row.selected];
    // Positioned, so the highlight can sit outside the silhouette without
    // taking layout room: a label never moves when a pointer arrives.
    Widget lit(Widget mark) => Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        if (row != null && current != null && index >= 0)
          Positioned.fill(
            child: CustomPaint(
              painter: NavigationLineSegment(
                index: index,
                selected: row.selected,
                cell: row.cell,
                shape: destination.shape,
                markSize: Size(width, height),
                activeHalfWidth: current.width * factor / 2,
                color: nav.selectedLabel,
                rtl: Directionality.of(context) == TextDirection.rtl,
              ),
            ),
          ),
        Positioned(child: highlight),
        mark,
      ],
    );
    if (slot == null) {
      return SizedBox(
        width: extent ?? width,
        height: extent ?? height,
        child: Center(child: lit(silhouette)),
      );
    }
    final lineRegion = showSelectionLine
        ? QuantlayNavigation._selectionLineRegion
        : 0.0;
    return SizedBox(
      width: slot!.width,
      height: slot!.height,
      child: Column(
        children: [
          Expanded(child: Center(child: lit(silhouette))),
          if (showSelectionLine)
            SizedBox(
              height: lineRegion,
              child: Center(
                child: Opacity(
                  opacity: selected ? 1 : 0,
                  child: Container(
                    width: 16,
                    height: 2,
                    color: nav.selectedLabel,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
