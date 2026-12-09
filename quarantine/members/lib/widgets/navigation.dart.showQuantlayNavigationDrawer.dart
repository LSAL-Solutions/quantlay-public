// Cut from lib/widgets/navigation.dart on 2026-09-24 (stale-code quarantine).
// Symbols: showQuantlayNavigationDrawer, QuantlayNavigationDrawer, _DrawerDestinations, _DrawerDestinationsState.
// Why stale: The navigation drawer sheet; nothing opens it.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/widgets/navigation.dart lines 465-721 (showQuantlayNavigationDrawer, QuantlayNavigationDrawer, _DrawerDestinations, _DrawerDestinationsState) ----
/// Full navigation list for callers that need a separate sheet.
/// The whole row stays live while the field beneath it follows hover or focus.
Future<int?> showQuantlayNavigationDrawer(
  BuildContext context, {
  required int selected,
  bool showSupport = false,
}) => showGeneralDialog<int>(
  context: context,
  barrierDismissible: true,
  barrierLabel: 'Close navigation',
  barrierColor: context.qlScheme.scrim.withValues(alpha: .46),
  // Reduced motion: the menu appears, without rising or fading.
  transitionDuration: MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : QuantlayMotion.duration,
  transitionBuilder: (context, animation, secondary, child) => child,
  pageBuilder: (context, animation, _) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.escape): () =>
          Navigator.pop(context),
    },
    child: SafeArea(
      minimum: const EdgeInsets.all(16),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: QuantlayEnterTransition(
            animation: animation,
            child: Material(
              color: context.qlScheme.surface,
              borderRadius: BorderRadius.circular(context.qlShapes.lg),
              clipBehavior: Clip.antiAlias,
              child: QuantlayNavigationDrawer(
                selected: selected,
                showSupport: showSupport,
                onSelect: (index) => Navigator.pop(context, index),
                onDismiss: () => Navigator.pop(context),
              ),
            ),
          ),
        ),
      ),
    ),
  ),
);

class QuantlayNavigationDrawer extends StatelessWidget {
  const QuantlayNavigationDrawer({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.onDismiss,
    this.showSupport = false,
  });
  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onDismiss;
  final bool showSupport;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: 'Primary navigation',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 8, 12),
          child: Row(
            children: [
              Semantics(
                button: true,
                excludeSemantics: true,
                label: 'Quantlay, back to the week',
                onTap: () => onSelect(0),
                child: InkWell(
                  onTap: () => onSelect(0),
                  hoverColor: Colors.transparent,
                  child: const SizedBox(
                    height: 48,
                    child: Center(child: QuantlayWordmark(width: 144)),
                  ),
                ),
              ),
              const Spacer(),
              IconButton(
                autofocus: true,
                tooltip: 'Close navigation',
                style: QuantlayComponentThemes.navigationIcon(context),
                onPressed: onDismiss,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _DrawerDestinations(selected: selected, onSelect: onSelect),
                if (showSupport) ...[
                  const Padding(
                    padding: EdgeInsets.fromLTRB(12, 12, 12, 0),
                    child: Divider(height: 1),
                  ),
                  ListTile(
                    key: const ValueKey('nav-drawer-support'),
                    minTileHeight: 56,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    textColor: context.qlNav.inactive,
                    title: Text(
                      'Support the work',
                      style: context.qlType.bodyLarge,
                    ),
                    onTap: () => onSelect(-1),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _DrawerDestinations extends StatefulWidget {
  const _DrawerDestinations({required this.selected, required this.onSelect});
  final int selected;
  final ValueChanged<int> onSelect;
  @override
  State<_DrawerDestinations> createState() => _DrawerDestinationsState();
}

class _DrawerDestinationsState extends State<_DrawerDestinations> {
  int? hovered, focused;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final styles = [
        for (var i = 0; i < quantlayDestinations.length; i++)
          (i == widget.selected
                  ? context.qlType.navigationSelected
                  : context.qlType.bodyLarge)
              .copyWith(
                color: i == widget.selected || i == hovered || i == focused
                    ? context.qlNav.selectedLabel
                    : context.qlNav.inactive,
              ),
      ];
      // Match ListTile's actual title room. Large type can wrap and scroll;
      // its clearing and the bend still follow the measured row, not an index.
      const titleStart = 60.0, titleEnd = 50.0;
      final extents = <double>[];
      final labels = <Rect>[];
      var top = 0.0;
      for (final (i, destination) in quantlayDestinations.indexed) {
        final text =
            TextPainter(
              text: TextSpan(text: destination.label, style: styles[i]),
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
            )..layout(
              maxWidth: math.max(1, bounds.maxWidth - titleStart - titleEnd),
            );
        final height = math.max(58.0, text.height + 32);
        extents.add(height);
        labels.add(
          Rect.fromLTWH(
            titleStart,
            top + (height - text.height) / 2,
            text.width,
            text.height,
          ),
        );
        top += height;
        text.dispose();
      }
      return ClipRRect(
        borderRadius: BorderRadius.circular(context.qlShapes.md),
        child: Material(
          color: context.qlScheme.surfaceContainerLow,
          child: NavigationDrawerField(
            selected: widget.selected,
            emphasized: hovered ?? focused,
            rowExtents: extents,
            labelBounds: labels,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, destination) in quantlayDestinations.indexed)
                  MouseRegion(
                    onEnter: (_) => setState(() => hovered = i),
                    onExit: (_) {
                      if (hovered == i) setState(() => hovered = null);
                    },
                    child: Focus(
                      onFocusChange: (value) => setState(() {
                        if (value) {
                          focused = i;
                        } else if (focused == i) {
                          focused = null;
                        }
                      }),
                      child: SizedBox(
                        height: extents[i],
                        child: ListTile(
                          key: ValueKey('nav-section-$i'),
                          selected: widget.selected == i,
                          selectedColor: context.qlNav.selectedLabel,
                          textColor: context.qlNav.inactive,
                          iconColor: context.qlNav.inactive,
                          tileColor: Colors.transparent,
                          selectedTileColor: Colors.transparent,
                          hoverColor: Colors.transparent,
                          focusColor: Colors.transparent,
                          minTileHeight: extents[i],
                          titleAlignment: ListTileTitleAlignment.center,
                          minVerticalPadding: 16,
                          minLeadingWidth: 28,
                          horizontalTitleGap: 20,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                          ),
                          leading: ShapeMark(
                            destination: destination,
                            selected: widget.selected == i,
                            hovered: hovered == i || focused == i,
                            extent: 28,
                            showSelectionLine: false,
                            motion: context.qlMotion,
                          ),
                          title: Text(destination.label, style: styles[i]),
                          trailing: SizedBox.square(
                            dimension: 18,
                            child: widget.selected == i
                                ? const Icon(Icons.check, size: 18)
                                : null,
                          ),
                          onTap: () => widget.onSelect(i),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
