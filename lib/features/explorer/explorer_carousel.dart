import '../../layout/spacing.dart';
import '../../layout/adaptation.dart';

import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/lateral_view.dart';

/// A finite two-view reader. Both children stay mounted, but only the active
/// child participates in layout, semantics, focus, pointer input and ticking.
/// In particular this never clones a trajectory platform view for a transition.
class ExplorerCarousel extends StatefulWidget {
  const ExplorerCarousel({
    super.key,
    required this.page,
    required this.onPage,
    required this.paths,
    required this.matchup,
    required this.period,
    this.matchupLabel,
    this.viewTitles = titles,
    this.showReturnAction = true,
    this.showHeadings = true,
    this.showPeriod = true,
    this.navigationBelow = false,
  });
  final int page;
  final ValueChanged<int> onPage;
  final Widget paths, matchup;
  final String period;
  final String? matchupLabel;
  final List<String> viewTitles;
  final bool showReturnAction, showHeadings, showPeriod, navigationBelow;
  static const titles = [
    'Every way this game can go',
    'How this game shapes up',
  ];
  @override
  State<ExplorerCarousel> createState() => _ExplorerCarouselState();
}

class _ExplorerCarouselState extends State<ExplorerCarousel> {
  final previousFocus = FocusNode(debugLabel: 'Previous explorer view');
  final nextFocus = FocusNode(debugLabel: 'Next explorer view');
  double swipe = 0;
  @override
  void dispose() {
    previousFocus.dispose();
    nextFocus.dispose();
    super.dispose();
  }

  Widget nav(bool next) {
    final enabled = next ? widget.page == 0 : widget.page == 1;
    final focus = next ? nextFocus : previousFocus;
    focus.skipTraversal = !enabled;
    final label = next
        ? 'Next: ${widget.viewTitles[1]}'
        : 'Previous: ${widget.viewTitles[0]}';
    // Keep the clicked navigation focus target mounted even when it becomes an
    // unavailable end. Semantics reports disabled; the guarded callback is inert.
    return Semantics(
      button: true,
      enabled: enabled,
      focusable: enabled || focus.hasFocus,
      focused: focus.hasFocus,
      onFocus: enabled || focus.hasFocus ? focus.requestFocus : null,
      label: label,
      onTap: enabled ? () => widget.onPage(next ? 1 : 0) : null,
      child: ExcludeSemantics(
        child: TextButton.icon(
          key: ValueKey(next ? 'explorer-next' : 'explorer-previous'),
          focusNode: focus,
          onFocusChange: (_) => setState(() {}),
          onPressed: () => enabled ? widget.onPage(next ? 1 : 0) : null,
          icon: Icon(next ? Icons.arrow_forward : Icons.arrow_back),
          label: Text(next ? 'Next' : 'Previous'),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            minimumSize: const Size(48, 48),
            foregroundColor: enabled
                ? context.qlScheme.primary
                : context.qlScheme.onSurface.withValues(alpha: .38),
          ),
        ),
      ),
    );
  }

  Widget view(int page, Widget content) => QColumn(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    gap: QSpace.base,
    children: [
      if (widget.showHeadings)
        Semantics(
          container: true,
          header: true,
          liveRegion: true,
          child: Text(
            widget.viewTitles[page],
            style: context.qlType.displayMedium,
          ),
        ),
      if (widget.showHeadings &&
          page == 0 &&
          !QuantlayPresentation.of(context).compact)
        Text('Next · ${widget.viewTitles[1]}', style: context.qlText.bodySmall),
      content,
      if (page == 1 && widget.showReturnAction) ...[
        const SizedBox(height: 8),
        const Divider(height: 1),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => widget.onPage(0),
            icon: const Icon(Icons.arrow_back),
            label: Text(widget.viewTitles[0]),
          ),
        ),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) => QColumn(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    gap: QSpace.base,
    children: [
      if (!widget.navigationBelow) navigation(context),
      ClipRect(
        child: QuantlayLateralView(
          large: true,
          index: widget.page,
          children: [view(0, widget.paths), view(1, widget.matchup)],
        ),
      ),
      if (widget.navigationBelow) navigation(context),
    ],
  );

  Widget navigation(BuildContext context) => GestureDetector(
    key: const ValueKey('explorer-navigation-swipe'),
    behavior: HitTestBehavior.opaque,
    onHorizontalDragStart: (_) => swipe = 0,
    onHorizontalDragUpdate: (e) => swipe += e.delta.dx,
    onHorizontalDragEnd: (_) {
      if (swipe.abs() > 48) widget.onPage(swipe < 0 ? 1 : 0);
    },
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Wrap(
          alignment: widget.showPeriod
              ? WrapAlignment.spaceBetween
              : WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 20,
          runSpacing: 8,
          children: [
            if (widget.showPeriod)
              Text(
                widget.page == 1
                    ? widget.matchupLabel ?? widget.period
                    : widget.period,
                style: context.qlText.labelMedium,
              ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                nav(false),
                Text(
                  '${widget.page + 1} / 2',
                  style: context.qlText.labelLarge,
                ),
                nav(true),
              ],
            ),
          ],
        ),
      ],
    ),
  );
}
