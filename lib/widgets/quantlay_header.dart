import '../features/guild/guild_reading_pages.dart';
import '../features/explorer/inner_games_bar.dart';
import '../features/navigation/section_router.dart';
import '../layout/adaptation.dart';
import '../layout/compact_layout.dart';

import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'scene_sky.dart' show QOnSky;
import 'brand_mark.dart';
import 'navigation.dart';
import 'wordmark.dart';
import '../features/account/account_entry.dart';
import '../platform/quantlay_config.dart';

/// The same brand/menu group at both route endpoints. Only the flight uses
/// interpolated bounds; settled controls keep real text and full hit targets.
class QuantlayHeader extends StatefulWidget {
  const QuantlayHeader({
    super.key,
    required this.expanded,
    required this.selected,
    required this.onSelect,
    this.contextLine = '',
    this.animate = false,
    this.progress,
    this.feed,
    this.onMenuOpened,
    this.onSupport,
    this.showSupport = true,
    this.compactMark = false,
  });
  /// Whether the compact header's marks sit in its toolbar: no dock carries
  /// them and the toolbar has room. [width] is the header's own width.
  static bool marksInline(BuildContext context, double width) {
    final geometry = QuantlayNavigationLayout.of(context);
    return QuantlayNavigation.present &&
        !QCompactDockPresence.present(context) &&
        width >= geometry.smallMarksBelow &&
        QuantlayNavigation.headerLabelHeight(context) +
                geometry.markExtent +
                geometry.labelGap <=
            QCompact.toolbar;
  }

  /// The compact header's height: its toolbar, and beneath it the marks'
  /// own row where no dock carries them and the toolbar has no room.
  static double compactExtent(BuildContext context, double width) =>
      QCompact.toolbar +
      (!QuantlayNavigation.present ||
              QCompactDockPresence.present(context) ||
              marksInline(context, width)
          ? 0
          // The navigation's header row: its labels and their room.
          : math.max(64.0, QuantlayNavigation.headerLabelHeight(context) + 16));

  static double feedExtent(BuildContext context) =>
      QuantlayPresentation.of(context).showHeaderFeed
      ? math.max(60, MediaQuery.textScalerOf(context).scale(20) + 36)
      : 0;
  final VoidCallback? onMenuOpened, onSupport;
  final bool expanded, animate, showSupport, compactMark;
  final double? progress;
  final Widget? feed;
  final int selected;
  final ValueChanged<int> onSelect;
  final String contextLine;
  @override
  State<QuantlayHeader> createState() => _QuantlayHeaderState();
}

class _QuantlayHeaderState extends State<QuantlayHeader> {
  Widget? get displayedFeed =>
      QuantlayPresentation.of(context).showHeaderFeed ? widget.feed : null;
  final headerKey = GlobalKey();
  double? expandedHeight;
  Future<void> openSupport() async {
    if (widget.onSupport != null) {
      widget.onSupport!();
      return;
    }
    final games = GameNavigationScope.maybeOf(context);
    final next = await Navigator.of(context).push<int>(
      quantlayRoute<int>(
        context,
        pattern: QuantlayTransition.detail,
        builder: (routeContext) => games == null
            ? const GuildFundingPage()
            : GameNavigationScope(
                controller: games.notifier!,
                onOpen: (game) {
                  Navigator.pop(routeContext);
                  games.onOpen(game);
                },
                child: const GuildFundingPage(),
              ),
      ),
    );
    if (mounted && next != null) widget.onSelect(next);
  }

  @override
  Widget build(BuildContext context) => HeroMode(
    enabled: widget.animate && !MediaQuery.disableAnimationsOf(context),
    child: Hero(
      tag: 'quantlay-masthead-menu',
      transitionOnUserGestures: true,
      flightShuttleBuilder: (flightContext, animation, direction, from, to) {
        return _HeaderFlight(
          progress: 1,
          selected: widget.selected,
          feed: displayedFeed,
        );
      },
      // Riding a scene's sky, the sky is its ground ([QOnSky]).
      child: Material(
        color: QOnSky.of(context)
            ? Colors.transparent
            : QuantlaySurfaces.of(context).chrome,
        child: LayoutBuilder(
          builder: (context, bounds) {
            if (QCompact.of(context)) {
              // With the dock on the page, the dock is the one navigation at
              // this width: the masthead keeps the brand, the theme and the
              // account, and the week rail moves up beneath it. A page with
              // no dock (a pushed route) keeps its marks.
              final docked = QCompactDockPresence.present(context);
              final inlineNavigation = QuantlayHeader.marksInline(
                context,
                bounds.maxWidth,
              );
              final navigation = QuantlayNavigation(
                selected: widget.selected,
                onSelect: widget.onSelect,
                placement: QuantlayNavigationPlacement.header,
                onMenuOpened: widget.onMenuOpened,
                onSupport: widget.showSupport ? openSupport : null,
              );
              final brand = Align(
                alignment: Alignment.centerLeft,
                child: Semantics(
                  button: true,
                  label: 'Quantlay, home',
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: () => widget.onSelect(SectionNavigation.landing),
                    child: SizedBox(
                      height: QCompact.touch,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        widthFactor: 1,
                        // The mark and the wordmark trade places in the
                        // motion the collapsed title slides in, never a cut;
                        // under reduced motion they swap at once.
                        child: AnimatedSwitcher(
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : context.qlMotion,
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          layoutBuilder: (current, previous) => Stack(
                            alignment: Alignment.centerLeft,
                            children: [...previous, ?current],
                          ),
                          child: widget.compactMark
                              ? const QuantlayCompactMark(
                                  key: ValueKey('header-compact-mark'),
                                )
                              : QuantlayWordmark(
                                  key: const ValueKey('header-wordmark'),
                                  width: math.min(160, bounds.maxWidth - 180),
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
              // No border at its foot: the top chrome's own ground sets the
              // bar apart from the page (owner 2026-10-16: "remove the
              // border").
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: QCompact.margin / 2,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      height: QCompact.toolbar,
                      child: Row(
                        children: [
                          if (inlineNavigation) ...[
                            SizedBox(width: 160, child: brand),
                            const SizedBox(width: QCompact.gap),
                            Expanded(child: navigation),
                          ] else
                            Expanded(child: brand),
                          // The week's search, a mark like its neighbours
                          // at the same step, while there is a week to
                          // search: it opens the week's finder sheet (owner
                          // 2026-09-29: "revert this back to the sheet it
                          // was, that was more fluid").
                          ValueListenableBuilder<VoidCallback?>(
                            valueListenable: QCompactFinder.open,
                            builder: (context, find, _) => find == null
                                ? const SizedBox.shrink()
                                : Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const SizedBox(width: QCompact.gap),
                                      SizedBox.square(
                                        dimension: QCompact.touch,
                                        child: IconButton(
                                          key: const ValueKey(
                                            'header-search',
                                          ),
                                          tooltip: 'Find a team or a player',
                                          style:
                                              QuantlayComponentThemes.navigationIcon(
                                                context,
                                              ),
                                          onPressed: find,
                                          icon: const Icon(Icons.search),
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                          // No gap between these two, as the wide header
                          // keeps none between the same pair (line ~402):
                          // each is already a 48 touch target with its own
                          // ripple inset, so the marks read close without
                          // crowding their hit areas. The last mark stays
                          // at the row's true end: nothing after it pulls
                          // it off the edge.
                          const SizedBox.square(
                            dimension: QCompact.touch,
                            child: QuantlayThemeMenu(),
                          ),
                          if (!QuantlayConfig.heldBack)
                            const SizedBox.square(
                              dimension: QCompact.touch,
                              child: AccountEntry(labelled: false),
                            ),
                        ],
                      ),
                    ),
                    // No dock, no inline room: the marks take their own
                    // row.
                    if (!docked && !inlineNavigation) navigation,
                  ],
                ),
              );
            }
            if (widget.progress != null &&
                widget.progress! > 0 &&
                widget.progress! < 1) {
              return SizedBox(
                height: lerpDouble(
                  expandedHeight ?? _expandedExtent(context),
                  displayedFeed == null
                      ? 72
                      : 73 + QuantlayHeader.feedExtent(context),
                  widget.progress!,
                ),
                child: _HeaderFlight(
                  progress: widget.progress!,
                  selected: widget.selected,
                  feed: displayedFeed,
                ),
              );
            }
            if (widget.expanded &&
                (widget.progress ?? 0) == 0 &&
                !QuantlayPresentation.of(context).compressedHeader) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                final box = headerKey.currentContext?.findRenderObject();
                if (box is RenderBox && box.hasSize) {
                  expandedHeight = box.size.height;
                }
              });
              return Padding(
                key: headerKey,
                padding: const EdgeInsets.only(top: 24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _Brand(
                      width: math.min(560, bounds.maxWidth),
                      compact: false,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'NFL game simulator',
                      style: QuantlayTypography.subtitle(Theme.of(context)),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      widget.contextLine,
                      textAlign: TextAlign.center,
                      style: QuantlayTypography.context(Theme.of(context)),
                    ),
                    const SizedBox(height: 24),
                    QuantlayNavigation(
                      selected: widget.selected,
                      onSelect: widget.onSelect,
                      placement: bounds.maxWidth < 600
                          ? QuantlayNavigationPlacement.bar
                          : QuantlayNavigationPlacement.tray,
                    ),
                    if (displayedFeed != null)
                      Center(
                        child: ConstrainedBox(
                          // The feed reaches past the tray above it.
                          constraints: BoxConstraints(
                            maxWidth: QuantlayNavigation.feedWidth(
                              QuantlayNavigation.trayMaxWidth,
                              bounds.maxWidth,
                            ),
                          ),
                          child: displayedFeed,
                        ),
                      ),
                  ],
                ),
              );
            }
            final brandWidth = math.min(
              160.0,
              math.max(88.0, bounds.maxWidth - 160),
            );
            // Utilities shorten independently. Navigation retains its five
            // marks and measures its labels in the space left between them.
            final fits =
                bounds.maxWidth >=
                    brandWidth +
                        QuantlayNavigation.preferredHeaderWidth(context) +
                        (widget.showSupport ? 350 : 200) &&
                !QuantlayPresentation.of(context).compressedHeader;
            final geometry = QuantlayNavigationLayout.of(context);
            final labelHeight = QuantlayNavigation.headerLabelHeight(context);
            final toolbarHeight = QuantlayPresentation.of(context)
                .toolbarHeight;
            // At enlarged text sizes, give the named dropdown a full row;
            // its current destination must not be clipped between utilities.
            final separateNavigation =
                labelHeight + geometry.markExtent + geometry.labelGap >
                toolbarHeight;
            final navigation = QuantlayNavigation(
              selected: widget.selected,
              onSelect: widget.onSelect,
              placement: QuantlayNavigationPlacement.header,
              onMenuOpened: widget.onMenuOpened,
              onSupport: widget.showSupport ? openSupport : null,
            );
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  key: headerKey,
                  height: math.max(toolbarHeight, labelHeight + 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Semantics(
                        container: true,
                        button: true,
                        label: 'Quantlay, home',
                        excludeSemantics: true,
                        onTap: () => widget.onSelect(SectionNavigation.landing),
                        child: InkWell(
                          key: const ValueKey('brand-home'),
                          hoverColor: Colors.transparent,
                          onTap: () => widget.onSelect(SectionNavigation.landing),
                          child: SizedBox(
                            width: brandWidth,
                            height: 48,
                            child: Center(
                              child: _Brand(width: brandWidth, compact: true),
                            ),
                          ),
                        ),
                      ),
                      if (separateNavigation)
                        const Spacer()
                      else ...[
                        const SizedBox(width: 12),
                        Expanded(child: navigation),
                        const SizedBox(width: 12),
                      ],
                      Row(
                        key: const ValueKey('header-actions'),
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // The week's search, as the phone's top bar has
                          // it, now the week's strip is one strip at every
                          // width and carries no search field of its own.
                          ValueListenableBuilder<VoidCallback?>(
                            valueListenable: QCompactFinder.open,
                            builder: (context, find, _) => find == null
                                ? const SizedBox.shrink()
                                : SizedBox.square(
                                    dimension: QCompact.touch,
                                    child: IconButton(
                                      key: const ValueKey(
                                        'header-search-wide',
                                      ),
                                      tooltip: 'Find a team or a player',
                                      style:
                                          QuantlayComponentThemes.navigationIcon(
                                            context,
                                          ),
                                      onPressed: find,
                                      icon: const Icon(Icons.search),
                                    ),
                                  ),
                          ),
                          if (widget.showSupport)
                            TextButton(
                              key: const ValueKey('support-work-entry'),
                              style: QuantlayComponentThemes.navigationAction(
                                context,
                              ),
                              onPressed: openSupport,
                              child: Text(
                                fits ? 'Support the work' : 'Support',
                              ),
                            ),
                          // The appearance menu takes the header's slot; it
                          // no longer sits at the foot of the page.
                          const SizedBox.square(
                            dimension: 48,
                            child: QuantlayThemeMenu(),
                          ),
                          if (!QuantlayConfig.heldBack)
                            AccountEntry(labelled: fits),
                        ],
                      ),
                    ],
                  ),
                ),
                if (separateNavigation) navigation,
                if (displayedFeed == null && !fits) const Divider(height: 1),
                if (displayedFeed != null)
                  Padding(
                    padding: EdgeInsetsDirectional.only(
                      start: fits ? math.max(0, brandWidth - 96) : 0,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: fits
                              ? QuantlayNavigation.feedWidth(
                                  QuantlayNavigation.preferredHeaderWidth(
                                    context,
                                  ),
                                  bounds.maxWidth,
                                )
                              : bounds.maxWidth,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!fits) const Divider(height: 1),
                            displayedFeed!,
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _Brand extends StatelessWidget {
  const _Brand({required this.width, required this.compact});
  final double width;
  final bool compact;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: compact ? Alignment.centerLeft : Alignment.center,
      child: width < 120
          ? const QuantlayApertureMark(extent: 36)
          : QuantlayWordmark(width: width),
    ),
  );
}

double _expandedExtent(BuildContext context) =>
    math.max(310, 210 + MediaQuery.textScalerOf(context).scale(50));

class _HeaderFlight extends StatelessWidget {
  const _HeaderFlight({required this.progress, this.selected = 0, this.feed});
  final double progress;
  final int selected;
  final Widget? feed;
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: Material(
        color: QuantlaySurfaces.of(context).chrome,
        child: LayoutBuilder(
          builder: (context, box) {
            final p = progress;
            final feedHeight = feed == null
                ? 0.0
                : QuantlayHeader.feedExtent(context);
            final targetBrand = math.min(
              160.0,
              math.max(88.0, box.maxWidth - 160),
            );
            final brandWidth = lerpDouble(
              math.min(560, box.maxWidth),
              targetBrand,
              p,
            )!;
            final targetNav = math.min(
              QuantlayNavigation.preferredHeaderWidth(context),
              math.max(0, box.maxWidth - targetBrand - 120),
            );
            final navWidth = lerpDouble(
              math.min(760, box.maxWidth),
              targetNav,
              p,
            )!;
            // The header's marks at its end: the appearance menu, and the
            // account where the header offers it.
            final marks = QuantlayConfig.heldBack ? 1 : 2;
            final targetLeft =
                (box.maxWidth + targetBrand - 48.0 * marks - targetNav) / 2;
            return ClipRect(
              child: Stack(
                children: [
                  Positioned(
                    left: (box.maxWidth - brandWidth) / 2 * (1 - p),
                    top: lerpDouble(8, 12, p),
                    width: brandWidth,
                    height: lerpDouble(110, 48, p),
                    child: _Brand(width: brandWidth, compact: false),
                  ),
                  Positioned(
                    left: lerpDouble(
                      (box.maxWidth - navWidth) / 2,
                      targetLeft,
                      p,
                    ),
                    top: lerpDouble(
                      math.max(
                        0,
                        box.maxHeight -
                            feedHeight -
                            (QuantlayNavigation.present
                                ? QuantlayNavigation.trayExtent
                                : 0),
                      ),
                      7,
                      p,
                    ),
                    width: navWidth,
                    height: QuantlayNavigation.present
                        ? lerpDouble(QuantlayNavigation.trayExtent, 64, p)
                        : 0,
                    child: QuantlayNavigation(
                      selected: selected,
                      onSelect: (_) {},
                      placement: QuantlayNavigationPlacement.header,
                    ),
                  ),
                  if (feed != null)
                    Positioned(
                      bottom: 0,
                      left: lerpDouble(
                        (box.maxWidth - navWidth) / 2,
                        targetLeft,
                        p,
                      ),
                      width: navWidth,
                      child: feed!,
                    ),
                  Positioned(
                    right: 0,
                    top: 12,
                    child: ClipRect(
                      child: Opacity(
                      opacity: p,
                      child: Row(
                        children: [
                          const SizedBox(
                            width: 48,
                            height: 48,
                            child: Icon(Icons.contrast),
                          ),
                          if (!QuantlayConfig.heldBack)
                            const SizedBox(
                              width: 48,
                              height: 48,
                              child: Icon(Icons.person_outline),
                            ),
                        ],
                      ),
                    ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
}
