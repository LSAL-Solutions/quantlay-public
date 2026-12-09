// Cut from lib/features/explorer/explorer_card.dart on 2026-09-24 (stale-code quarantine).
// Symbols: ExplorerLayout, ExplorerBody, ExplorerBodyState, _PathRevealClipper.
// Why stale: The old explorer body (and its layout enum and reveal clipper); no page builds ExplorerBody any more.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/features/explorer/explorer_card.dart lines 288-593 (ExplorerLayout, ExplorerBody, ExplorerBodyState, _PathRevealClipper) ----
/// How the explorer arranges its blocks.
enum ExplorerLayout {
  /// Stacked, which is what the lead card uses.
  column,

  /// Bordered panes, trajectory first in the top left, which is what the
  /// full explorer page uses at wide widths.
  grid,
}

class ExplorerBody extends StatefulWidget {
  const ExplorerBody({
    super.key,
    required this.controller,
    this.compact = false,
    this.active = true,
    this.afterTrajectory,
    this.afterCounts,
    this.inlineDetail = false,
    this.showOpenAction = true,
    this.detailContext,
    this.onDetailVisibility,
    this.layout = ExplorerLayout.column,
  });
  final ExplorerController controller;
  final bool compact, active;
  final Widget? afterTrajectory, afterCounts;
  final bool inlineDetail, showOpenAction;
  final Widget? detailContext;
  final ValueChanged<bool>? onDetailVisibility;
  final ExplorerLayout layout;
  @override
  State<ExplorerBody> createState() => ExplorerBodyState();
}

class ExplorerBodyState extends State<ExplorerBody> {
  @override
  void didUpdateWidget(covariant ExplorerBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (detailOpen &&
        widget.inlineDetail &&
        _detailQuestion != widget.controller.question) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && detailOpen) closeDetail();
      });
    }
  }

  @override
  void dispose() {
    _detailCompletion?.complete();
    _detailCompletion = null;
    super.dispose();
  }

  bool detailOpen = false;
  final detailKey = GlobalKey();
  Completer<void>? _detailCompletion;
  ExplorerBundle? _detailBundle;
  int? _detailOrdinal;
  ExplorerPath? _detailPath;
  ExplorerQuestion? _detailQuestion;
  Future<void> openPath() async {
    if (detailOpen) return _detailCompletion?.future;
    final c = widget.controller;
    if (c.bundle == null || c.fullCount == 0) return;
    if (c.selectedOrdinal == null) c.nextPath();
    final b = c.bundle!, ordinal = c.selectedOrdinal!;
    c.recordOpenedPath(ordinal);
    if (widget.inlineDetail) {
      _detailCompletion = Completer<void>();
      setState(() {
        detailOpen = true;
        _detailBundle = b;
        _detailOrdinal = ordinal;
        _detailPath = c.selected;
        _detailQuestion = c.question;
      });
      widget.onDetailVisibility?.call(true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || detailKey.currentContext == null) return;
        Scrollable.ensureVisible(
          detailKey.currentContext!,
          alignment: widget.compact ? 0 : .5,
          duration: context.qlMotion,
        );
      });
      return _detailCompletion!.future;
    }
    setState(() => detailOpen = true);
    await showPathDetail(context, b, ordinal, path: c.selected);
    if (mounted) setState(() => detailOpen = false);
  }

  void closeDetail() {
    setState(() {
      detailOpen = false;
      _detailBundle = null;
      _detailOrdinal = null;
    });
    widget.onDetailVisibility?.call(false);
    _detailCompletion?.complete();
    _detailCompletion = null;
  }

  /// One block of the grid: padding only, no outline. Spacing and the
  /// venue shapes carry the structure.
  Widget pane(Widget child, {double padding = 20}) =>
      Padding(padding: EdgeInsets.all(padding), child: child);

  /// The venue blocks, built from published geography rather than from the
  /// model: where the game is played, and the trip the visitor makes.
  Widget venuePanes(BuildContext context) {
    final b = widget.controller.bundle;
    final home = b == null ? null : Venues.of(b.home);
    final away = b == null ? null : Venues.of(b.away);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 16,
      children: [
        Expanded(
          child: pane(
            QuantlayWeather(
              venue: home,
              kickoff: b == null ? null : '${b.dateLabel} ${b.timeLabel}',
            ),
            padding: 16,
          ),
        ),
        Expanded(
          child: SizedBox(
            height: 190,
            child: pane(
              QuantlayGeoMap(
                // A fixture, like the porthole on the workspace: no zoom control.
                showZoomControl: false,
                id: 'venue-${b?.member.gameId ?? 'none'}',
                title: 'Stadium',
                description: home == null
                    ? 'No venue known for this game.'
                    : '${home.stadium}, ${home.city}',
                markers: [
                  if (home != null)
                    GeoMapMarker(
                      id: 'home',
                      lat: home.lat,
                      lng: home.lng,
                      label: b?.homeCode ?? 'Home',
                      description: '${home.stadium} · ${home.exposure}',
                      icon: GeoMapDot(color: context.qlColors.realized),
                    ),
                  if (away != null)
                    GeoMapMarker(
                      id: 'away',
                      lat: away.lat,
                      lng: away.lng,
                      label: b?.awayCode ?? 'Away',
                      description: '${away.city} · visiting',
                    ),
                ],
                routes: [
                  if (home != null && away != null)
                    GeoMapRoute(
                      id: 'trip',
                      points: [(away.lat, away.lng), (home.lat, home.lng)],
                      label: 'Visiting trip',
                      dashArray: const [6, 5],
                    ),
                ],
              ),
              padding: 16,
            ),
          ),
        ),
      ],
    );
  }

  /// The grid: the trajectory is the hero in the top left, the venue blocks
  /// and the reads it answers sit beside and beneath it, each in its own
  /// block.
  Widget grid(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 16,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          Expanded(
            flex: 2,
            child: pane(
              TrajectoryView(
                controller: widget.controller,
                compact: false,
                active: widget.active,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                venuePanes(context),
                pane(ExplorerQuestions(controller: widget.controller)),
                pane(ExplorerCounts(controller: widget.controller)),
              ],
            ),
          ),
        ],
      ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          Expanded(
            flex: 2,
            child: pane(OutcomeDistribution(controller: widget.controller)),
          ),
          Expanded(
            child: pane(
              PathControls(
                controller: widget.controller,
                onOpen: openPath,
                showOpenAction: widget.showOpenAction,
                enabled: true,
              ),
            ),
          ),
        ],
      ),
    ],
  );

  @override
  Widget build(BuildContext context) =>
      widget.layout == ExplorerLayout.grid && !widget.compact
      ? grid(context)
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 18,
          children: [
            if (widget.inlineDetail && detailOpen && _detailBundle != null)
              Container(
                key: detailKey,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: context.qlScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(
                    QuantlaySurfaces.cardRadius,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: [
                    if (widget.detailContext != null) widget.detailContext!,
                    PathDetail(
                      bundle: _detailBundle!,
                      ordinal: _detailOrdinal!,
                      path: _detailPath,
                      onClose: closeDetail,
                    ),
                  ],
                ),
              ),
            Visibility(
              visible: !(widget.inlineDetail && detailOpen),
              maintainState: true,
              child: ClipRect(
                clipper: _PathRevealClipper(
                  ExplorerMotion.maybeOf(context)?.reveal ?? 1,
                ),
                child: TrajectoryView(
                  controller: widget.controller,
                  compact: widget.compact,
                  active: widget.active && !detailOpen,
                ),
              ),
            ),
            if (widget.afterTrajectory != null) widget.afterTrajectory!,
            ExplorerQuestions(controller: widget.controller),
            OutcomeDistribution(controller: widget.controller),
            ExplorerCounts(controller: widget.controller),
            if (widget.afterCounts != null) widget.afterCounts!,
            PathControls(
              controller: widget.controller,
              onOpen: openPath,
              showOpenAction: widget.showOpenAction,
              enabled: !detailOpen,
            ),
          ],
        );
}

class _PathRevealClipper extends CustomClipper<Rect> {
  const _PathRevealClipper(this.progress);
  final double progress;
  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * progress, size.height);
  @override
  bool shouldReclip(_PathRevealClipper oldClipper) =>
      oldClipper.progress != progress;
}
