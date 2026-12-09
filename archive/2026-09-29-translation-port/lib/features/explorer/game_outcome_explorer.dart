import '../../platform/device.dart';
import '../../layout/compact_layout.dart';
import '../walkthrough/reading_guide.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../widgets/action.dart';
import '../../widgets/meaningful_shapes.dart';
import '../../widgets/sticky_header.dart';
import '../../widgets/surface.dart';
import '../../layout/game_fan_layout.dart';
import '../markets/game_market_carousel.dart';
import 'path_window.dart';
import 'path_window_layer.dart';
import 'game_shape_comparison.dart';
import '../../layout/visible_chart.dart';
import '../../theme.dart';
import 'explorer_bundle.dart';
import 'explorer_controller.dart';
import 'game_outcome_model.dart';
import 'game_view.dart';
import 'game_view_builder.dart';
import '../markets/market_contract.dart';
import '../markets/settled_question.dart';
import '../markets/summary_market_read.dart';
import '../state/state_words.dart';
import '../what_if/conditioned_view.dart' show ViewSnapshot;
import 'trajectory_spec.dart';
import 'trajectory_surface.dart';
import 'path_draw.dart';
import '../live/live_game_read.dart';
import '../published_week/game_card_read.dart';
import '../published_week/game_path_activity.dart';
import '../published_week/path_delivery_readout.dart';
import '../published_week/game_path_delivery.dart' show PathState;
import 'recorded_path_field.dart';
import 'recorded_path_population.dart';
import 'saved_outcome_geometry.dart';

part 'game_outcome_layout.dart';
part 'game_outcome_projection.dart';

/// Three zones on one score axis: ask, follow the saved paths, read their finishes.
class GameOutcomeExplorer extends StatefulWidget {
  const GameOutcomeExplorer({
    super.key,
    required this.controller,
    required this.onOpenPath,
    this.marketAnchor,
    this.active = true,
    this.fanOnly = false,
    this.showAnswer = true,
    this.onAsk,
    this.liveRead,
  });
  final ExplorerController controller;
  final LiveGameRead? liveRead;
  final VoidCallback onOpenPath;

  /// The hero card's question to the analyst, in the reader's words.
  final ValueChanged<String>? onAsk;

  /// Wraps the market list, so the page can key it for scrolling.
  final Widget Function(Widget child)? marketAnchor;
  final bool active;

  /// Compact: the page composes the shape and the market list as its own
  /// blocks beneath the fan, so this renders the fan alone.
  final bool fanOnly;
  final bool showAnswer;
  @override
  State<GameOutcomeExplorer> createState() => _GameOutcomeExplorerState();
}

class _GameOutcomeExplorerState extends State<GameOutcomeExplorer> {
  String? snapshot;
  final chartFocus = FocusNode(debugLabel: 'Saved game paths');
  @override
  void dispose() {
    chartFocus.dispose();
    super.dispose();
  }

  bool creating = false;
  GameView? draft, draftPreview;
  GameViewChoices? viewChoices;
  ExplorerController get c => widget.controller;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(covariant GameOutcomeExplorer oldWidget) {
    super.didUpdateWidget(oldWidget);
    load();
  }

  void load() {
    if (snapshot == c.bundle?.snapshotKey) return;
    snapshot = c.bundle?.snapshotKey;
    draft = draftPreview = null;
    viewChoices = null;
    creating = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) c.market.load();
    });
  }

  bool marketAvailable(GameView v) {
    final d = v.first.definition.during(v.period);
    if (v.second != null ||
        v.population != null ||
        v.period != MarketPeriod.fullGame ||
        !{'SPREAD', 'MONEYLINE'}.contains(d.species)) {
      return false;
    }
    final catalog = c.market.catalog;
    if (catalog == null || !c.market.catalogAvailable) return false;
    final offers = catalog.offers
        .where((o) => o.definition.identity == d.identity)
        .map((o) => o.id)
        .toSet();
    return catalog.quotes.any(
      (q) => offers.contains(q.offerId) && q.status == MarketQuoteStatus.active,
    );
  }

  Future<void> openCreate([GameView? editing]) async {
    if ((editing ?? c.activeView)?.windows.isNotEmpty == true) {
      await saveRangeView(editing);
      return;
    }
    final state = c.bundle!.snapshotKey;
    await c.market.load();
    if (!mounted ||
        c.bundle?.snapshotKey != state ||
        c.market.population == null) {
      return;
    }
    viewChoices ??= GameViewChoices(c.market.population!);
    final selected = GameRailQuestion.forGame(c.bundle!)
        .where((q) => q.definition != null && q.selected(c))
        .firstOrNull;
    final initial =
        editing ??
        draft ??
        c.activeView?.copy(
          id: 'view-${DateTime.now().microsecondsSinceEpoch}',
          name: '',
        ) ??
        GameView(
          id: 'view-${DateTime.now().microsecondsSinceEpoch}',
          snapshot: ViewSnapshot.fromMember(c.bundle!.member),
          first: selected == null
              ? viewChoices!.questions.first
              : GameViewQuestion(selected.label, selected.definition!),
        );
    setState(() {
      draft = initial;
    });
    if (MediaQuery.sizeOf(context).width /
            MediaQuery.textScalerOf(context).scale(1) <
        680) {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        elevation: 0,
        backgroundColor: QuantlayChartTheme.of(context).paper,
        builder: (sheetContext) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: SizedBox(
            height:
                MediaQuery.sizeOf(sheetContext).height * .88 -
                MediaQuery.viewInsetsOf(sheetContext).bottom,
            child: editor(
              onClose: () => Navigator.pop(sheetContext),
              sheet: true,
              onSaved: () => Navigator.pop(sheetContext),
              onPreviewed: () => Navigator.pop(sheetContext),
            ),
          ),
        ),
      );
    } else {
      setState(() => creating = true);
    }
  }

  Widget editor({
    VoidCallback? onClose,
    bool sheet = false,
    VoidCallback? onSaved,
    VoidCallback? onPreviewed,
  }) => GameViewBuilder(
    key: ValueKey(draft!.id),
    initial: draft!,
    choices: viewChoices!,
    saved: c.views.forGame(c.bundle!),
    marketAvailable: marketAvailable,
    sheet: sheet,
    onClose:
        onClose ??
        () => setState(() {
          creating = false;
          draftPreview = null;
          draft = null;
        }),
    onPreview: (v) {
      setState(() {
        draft = v;
        draftPreview = v;
      });
      onPreviewed?.call();
    },
    onSave: (v, replaceId) {
      if (!c.views.put(v, replaceId: replaceId)) return;
      c.useView(v);
      setState(() {
        creating = false;
        draftPreview = null;
        draft = null;
      });
      onSaved?.call();
    },
  );

  Future<void> viewAction(GameView view, String action) async {
    if (action == 'edit') {
      await openCreate(view);
      return;
    }
    if (action == 'remove') {
      c.views.remove(view);
      if (c.activeView?.id == view.id) c.clearFilters();
      setState(() {});
      return;
    }
    await Clipboard.setData(
      ClipboardData(text: view.link(Uri.base).toString()),
    );
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('View link copied')));
    }
  }

  List<PathWindow> get windows => c.activeView?.windows ?? const [];
  bool applyingWindow = false;
  bool? dragEnabled;
  Future<void> applyWindows(List<PathWindow> next) async {
    if (next.isEmpty) {
      c.clearFilters();
      return;
    }
    if (next.length > PathWindow.limit) return;
    final view = GameView.fromWindows(c.bundle!, next);
    setState(() {
      applyingWindow = true;
      draftPreview = null;
    });
    try {
      await c.useView(view);
    } finally {
      if (mounted) {
        setState(() {
          applyingWindow = false;
        });
      }
    }
  }

  Future<void> editWindow([int? index]) async {
    final b = c.bundle;
    final domain = GameOutcomeData.of(c).domain;
    final next = await editPathWindow(
      context,
      domain,
      index == null ? null : windows[index],
    );
    if (!mounted || c.bundle != b || next == null) return;
    final ranges = [...windows];
    if (index == null) {
      if (ranges.length >= PathWindow.limit) return;
      ranges.add(next);
    } else if (index < ranges.length) {
      ranges[index] = next;
    } else {
      return;
    }
    await applyWindows(ranges);
  }

  Future<void> saveRangeView([GameView? source]) async {
    final view = source ?? c.activeView;
    if (view == null || view.windows.isEmpty) return;
    final name = TextEditingController(text: view.name ?? '');
    final saving = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save this view'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              Text(view.sentence, style: context.qlType.body),
              Text(
                'The checkpoint ranges and this saved run reopen together.',
                style: context.qlType.caption,
              ),
              TextField(
                controller: name,
                autofocus: true,
                maxLength: 80,
                decoration: const InputDecoration(
                  labelText: 'View name (optional)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          QAction(
            role: QActionRole.save,
            onPressed: () => Navigator.pop(context, name.text),
            label: 'Save view',
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 400), name.dispose);
    if (!mounted || saving == null || !view.snapshot.matches(c.bundle!)) return;
    final named = view.copy(name: saving);
    if (!c.views.put(named)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Six views are saved for this game. Remove one from the question rail first.',
          ),
        ),
      );
      return;
    }
    await c.useView(named);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (c.bundle == null) {
      return _PublishedGameOutcome(controller: c, liveRead: widget.liveRead);
    }
    final live = widget.liveRead?.forQuestion(c.question);
    final b = c.bundle!,
        chart = QuantlayChartTheme.of(context),
        type = context.qlType;
    if (c.market.population != null) {
      viewChoices ??= GameViewChoices(c.market.population!);
    }
    final hovered = draftPreview == null || viewChoices == null
        ? null
        : GameRailQuestion(
            'draft-preview',
            draftPreview!.label,
            view: draftPreview,
            result: viewChoices!.result(draftPreview!),
          );
    final data = GameOutcomeData.of(c, preview: hovered);
    final spec = TrajectorySpec(
      bundle: b,
      metric: ExplorerMetric.margin,
      indices: data.shown,
      palette: QuantlayRenderPalette.chart(context),
      all: data.all,
      fullDomain: data.domain,
      population: c.market.population?.paths,
      eligible: data.selectedPaths.map((p) => p.ordinal).toSet(),
      onCheckpoint: (_) {},
      selected: c.selectedOrdinal,
      selectedPath: c.selected,
      pinned: c.pinnedOrdinal,
      pinnedPath: c.pinnedOrdinal == null ? null : c.pathFor(c.pinnedOrdinal!),
      active: widget.active,
    );
    return LayoutBuilder(
      builder: (context, box) {
        final layout = GameFanLayout.of(context, box.maxWidth);
        final scale = layout.scale;
        final wide = layout.wide;
        final fitted = layout.fitted;
        // Under a finger a pan on the fan scrolls the page; the range brush
    // waits until it is switched on from the selection controls.
    final drag =
        !QCompact.of(context) && (dragEnabled ?? (wide && !QDevice.touch));
        final bottomHeight = layout.lowerHeight;
        final plotHeight = layout.plot.height;
        final compact = QCompact.of(context);
        final plotInner = PathWindowLayer(
          domain: data.domain,
          windows: windows,
          onChanged: applyWindows,
          enabled:
              drag &&
              c.market.population != null &&
              hovered == null &&
              !applyingWindow,
          child: _OutcomePlot(
            spec: spec,
            data: data,
            liveRead: live,
            wide: false,
            compact: compact,
            compare:
                (hovered?.view ?? c.activeView)?.compare ??
                GameViewCompare.none,
            onPick: (i) {
              if (draftPreview != null) return;
              c.select(i, snapshotKey: b.snapshotKey);
              chartFocus.requestFocus();
              widget.onOpenPath();
            },
          ),
        );
        // Desktop: the shape's padding seats the margin labels near its top
        // edge and the paths take the rest of the old headroom.
        final shapePad = QuantlayShapeLibrary.of(context).padding;
        final framedPlotHeight = compact
            ? plotHeight
            : plotHeight + QuantlayChartTheme.fanMetaHeight * scale - shapePad;
        final plotBody = SizedBox(
          key: const ValueKey('game-outcome-plot'),
          height: framedPlotHeight,
          child: plotInner,
        );
        // Compact: the paths sit in an inset panel of the next surface step,
        // the axis labels beneath it. Desktop: the whole chart area, margin
        // labels and axis included, sits on the shape library's rounded
        // rectangle, a background only.
        final plot = compact
            ? Container(
                key: const ValueKey('compact-fan-panel'),
                decoration: BoxDecoration(
                  color: QuantlaySurfaces.of(context).band,
                  borderRadius: BorderRadius.circular(
                    QuantlaySurfaces.cardRadius,
                  ),
                ),
                padding: const EdgeInsets.all(8),
                child: plotBody,
              )
            : plotBody;

        final chartBlock = <Widget>[
          Focus(
            focusNode: chartFocus,
            onKeyEvent: (_, event) {
              if (event is! KeyDownEvent || draftPreview != null) {
                return KeyEventResult.ignored;
              }
              if ({
                LogicalKeyboardKey.arrowLeft,
                LogicalKeyboardKey.arrowRight,
              }.contains(event.logicalKey)) {
                c.nextPath(
                  event.logicalKey == LogicalKeyboardKey.arrowLeft ? -1 : 1,
                );
                return KeyEventResult.handled;
              }
              if (event.logicalKey == LogicalKeyboardKey.enter &&
                  c.fullCount > 0) {
                widget.onOpenPath();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: plot,
          ),
          Padding(
            padding: EdgeInsets.only(
              left: QCompact.of(context) ? 0 : QuantlayChartTheme.axisInset,
            ),
            child: LayoutBuilder(
              builder: (context, bounds) => QCompact.of(context)
                  ? _compactAxisBand(context, bounds.maxWidth, scale)
                  : SizedBox(
                      height: QuantlayChartTheme.fanAxisHeight * scale,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          // FINAL sits at the end of regulation, where every
                          // game that ended there stops; OT is named only when
                          // a shown path went that far.
                          for (final i in [0, 1, 2, 4])
                            Positioned(
                              left:
                                  (trajectoryStations[i == 4 ? 4 : i + 1] +
                                          11.6) /
                                      23.2 *
                                      bounds.maxWidth -
                                  22,
                              bottom: shapePad,
                              width: 44,
                              child: Text(
                                PathWindow.labels[i].toUpperCase(),
                                textAlign: TextAlign.center,
                                style: type.metadata,
                              ),
                            ),
                          if (b.paths.any((p) => p.overtime))
                            Positioned(
                              left:
                                  (trajectoryStations[5] + 11.6) /
                                      23.2 *
                                      bounds.maxWidth -
                                  12,
                              bottom: shapePad,
                              width: 24,
                              child: Text(
                                'OT',
                                textAlign: TextAlign.center,
                                style: type.metadata,
                              ),
                            ),
                        ],
                      ),
                    ),
            ),
          ),
        ];
        final fan = _gameOutcomeFan(
          context,
          layout: layout,
          game: b,
          pathCount: b.paths.length,
          populationCount: b.populationCount,
          chartBlock: chartBlock,
          shape: Semantics(
            image: true,
            label: 'The shape of the final margins: every saved game, and the selection inside it.',
            child: CustomPaint(
              key: const ValueKey('game-shape-end'),
              painter: _ShapeEndPainter(
                full: data.fullDensity,
                selected: data.all ? null : data.selectedDensity,
                range: data.massRange,
                domain: data.domain,
                threshold: data.threshold,
                stone: QuantlayRenderPalette.chart(context).pathDefault,
                teal: QuantlayRenderPalette.chart(context).pathSelected,
                rule: chart.rule,
                claim: chart.accent,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        );
        // The theme's layered card: the kicker and the card on the band
        // step, the evidence on a recessed well inside it.
        final surfaces = QuantlaySurfaces.of(context);
        final selectionMenu = PopupMenuButton<String>(
          tooltip: 'Selection controls',
          icon: const Icon(Icons.more_horiz, size: 20),
          onSelected: (value) {
            if (value == 'range') {
              editWindow();
            } else if (value == 'clear') {
              c.clearFilters();
            } else if (value == 'create') {
              openCreate();
            } else if (value == 'drag') {
              setState(() => dragEnabled = !drag);
            } else if (value.startsWith('edit-')) {
              editWindow(int.parse(value.substring(5)));
            } else if (value.startsWith('saved-')) {
              c.useView(c.views.forGame(b)[int.parse(value.substring(6))]);
            }
          },
          itemBuilder: (_) => [
            if (windows.length < PathWindow.limit)
              const PopupMenuItem(
                value: 'range',
                child: Text('Enter a checkpoint range'),
              ),
            for (final (i, w) in windows.indexed)
              PopupMenuItem(
                value: 'edit-$i',
                child: Text('Edit ${PathWindow.labels[w.checkpoint]} range'),
              ),
            if (!QCompact.of(context))
              PopupMenuItem(
                value: 'drag',
                child: Text(
                  drag ? 'Turn off drag selection' : 'Turn on drag selection',
                ),
              ),
            const PopupMenuItem(
              value: 'create',
              child: Text('Create or save view · ⌘K'),
            ),
            if (c.hasFilter)
              const PopupMenuItem(
                value: 'clear',
                child: Text('Clear selection'),
              ),
            for (final (i, v) in c.views.forGame(b).indexed)
              PopupMenuItem(value: 'saved-$i', child: Text(v.label)),
          ],
        );
        final selection = QSurface(
          role: QSurfaceRole.band,
          padding: EdgeInsets.zero,
          // The kicker row is the card's heading: it pins beneath the scene
          // strip and collapses by the theme's mechanics while the card is
          // in view, as every card heading does.
          child: QPinnedHeading(
            role: QSurfaceRole.band,
            gap: QSpace.snug,
            heading: Row(
              children: [
                Expanded(child: Text('YOUR SELECTION', style: type.kicker)),
                selectionMenu,
              ],
            ),
            child: LayoutBuilder(
              builder: (context, bounds) => Column(
                key: const ValueKey('game-outcome-footer'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  Flexible(
                    fit: bounds.hasBoundedHeight
                        ? FlexFit.tight
                        : FlexFit.loose,
                    child: DecoratedBox(
                      key: const ValueKey('game-outcome-inset'),
                      decoration: BoxDecoration(
                        color: surfaces.well,
                        borderRadius: BorderRadius.circular(
                          surfaces.radius(QSurfaceRole.well),
                        ),
                      ),
                      child: SingleChildScrollView(
                        padding: EdgeInsets.all(
                          context.qlSpacing.horizontal(QSpace.base),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 8,
                          children: [
                            Text(
                              hovered?.label ??
                                  (c.hasFilter
                                      ? c.questionLabel
                                      : 'Drag across the fan to select a range of games.'),
                              style: fitted ? type.finding : type.headline,
                            ),
                            Text(
                              'QUESTION ON SCREEN · ${(c.hasFilter ? c.questionLabel : b.questionLabel(c.question)).toUpperCase()}',
                              style: type.kicker,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            // The readout the market card taught: the count out of
                            // a hundred, running to where it lands, the saved count
                            // as its receipt.
                            if (wide ||
                                widget.showAnswer ||
                                draftPreview != null)
                              Builder(
                                builder: (context) {
                                  final count =
                                      hovered?.count(c) ?? c.fullCount;
                                  final per100 = b.populationCount == 0
                                      ? 0
                                      : (count / b.populationCount * 100)
                                            .round();
                                  final motion = context.qlExpression.motionOf(
                                    context,
                                    QExpression.gap,
                                  );
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    spacing: 4,
                                    children: [
                                      Text(
                                        'AT THIS QUESTION · ${(c.hasFilter ? c.questionLabel : b.questionLabel(c.question)).toUpperCase()}',
                                        style: type.kicker,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.baseline,
                                        textBaseline: TextBaseline.alphabetic,
                                        spacing: 8,
                                        children: [
                                          TweenAnimationBuilder<int>(
                                            tween: IntTween(
                                              begin: per100,
                                              end: per100,
                                            ),
                                            duration: motion.duration,
                                            curve: motion.curve,
                                            builder: (context, shown, _) =>
                                                Text(
                                                  '$shown',
                                                  style:
                                                      (fitted
                                                              ? type.dataMedium
                                                              : type.dataLarge)
                                                          .copyWith(
                                                            color: chart.answer,
                                                          ),
                                                  semanticsLabel: '$per100',
                                                ),
                                          ),
                                          Text('of 100', style: type.metadata),
                                          Flexible(
                                            child: Text(
                                              '${grouped(count)} of ${grouped(b.populationCount)} saved games',
                                              style: type.metadata,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  );
                                },
                              ),
                            if (wide)
                              LinearProgressIndicator(
                                value: c.fullCount / b.populationCount,
                                minHeight: 4,
                                color: chart.accent,
                                backgroundColor: chart.rule,
                              ),
                            Text(
                              applyingWindow
                                  ? 'Counting the selected games…'
                                  : windows.isNotEmpty
                                  ? 'Snapped to ${windows.map((w) => PathWindow.labels[w.checkpoint]).join(' and ')}. Both score bounds are included.'
                                  : 'Drag a window; its handles snap to quarters. A second window adds “and”.',
                              style: type.caption,
                            ),
                            // The verbs after the number, as the market card's
                            // are. Dragging is a mode, so it is a toggle: a
                            // chip at its own width, selected while it is on.
                            Row(
                              spacing: 8,
                              children: [
                                Flexible(
                                  child: FilterChip(
                                    selected: drag,
                                    onSelected: (_) =>
                                        setState(() => dragEnabled = !drag),
                                    label: const Text('Drag a window'),
                                  ),
                                ),
                                if (widget.onAsk != null)
                                  Expanded(
                                    child: QAction(
                                      role: QActionRole.ask,
                                      icon: Icons.chat_bubble_outline,
                                      onPressed: () => widget.onAsk!(
                                        'What do the ${grouped(c.fullCount)} saved games matching ${c.hasFilter ? c.questionLabel : 'this selection'} say about ${b.away} at ${b.home}?',
                                      ),
                                      label: 'Ask about this',
                                    ),
                                  ),
                              ],
                            ),
                            Semantics(
                              button: true,
                              child: InkWell(
                                onTap: () => openCreate(draftPreview),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Text(
                                    draftPreview != null
                                        ? 'Review & add · ⌘K'
                                        : windows.isEmpty
                                        ? 'Create a view · ⌘K'
                                        : 'Save this view · ⌘K',
                                    style: type.caption.copyWith(
                                      decoration: TextDecoration.underline,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        // The rebalanced page: the selection is one line at the top of the
        // rail, the name, its count and the overflow dots; the list runs the
        // rail's full height beneath it. The card is gone, the count stays:
        // it is the answer the page is asking for and the list depends on it.
        final selectionCount = hovered?.count(c) ?? c.fullCount;
        // Once the game is over the line reads its question settled, as the
        // list does, where the count stood; when no drawn path ends near the
        // result, a second line says why the chart lights none. A draft's
        // preview keeps its count.
        final ended = MarketFinal.read(context, b.member.gameId);
        final asked = hovered == null ? c.selectedDefinition : null;
        final settled = ended == null || asked == null
            ? null
            : settleQuestion(c, asked, ended);
        final pathNear =
            settled == null ||
            !settled.decided ||
            settledPath(asked!, ended!, drawnPaths(c)) != null;
        final selectionRow = Row(
          key: const ValueKey('game-selection-line'),
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          spacing: 8,
          children: [
            Flexible(
              flex: settled == null ? 1 : 3,
              child: Text(
                hovered?.label ??
                    (c.hasFilter
                        ? c.questionLabel
                        : b.questionLabel(c.question)),
                style: QuantlayTypography.editorial(
                  context.qlText.headlineSmall!,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (settled != null)
              Flexible(
                flex: 2,
                child: SettledRead(
                  settlement: settled,
                  style: type.dataMedium,
                  pathNear: pathNear,
                ),
              )
            else ...[
              Builder(
                builder: (context) {
                  final motion = context.qlExpression.motionOf(
                    context,
                    QExpression.gap,
                  );
                  return TweenAnimationBuilder<int>(
                    tween: IntTween(
                      begin: selectionCount,
                      end: selectionCount,
                    ),
                    duration: motion.duration,
                    curve: motion.curve,
                    builder: (context, shown, _) => Text(
                      applyingWindow ? '…' : grouped(shown),
                      style: type.dataMedium.copyWith(color: chart.accent),
                      semanticsLabel:
                          '${grouped(selectionCount)} of ${grouped(b.populationCount)} saved games',
                    ),
                  );
                },
              ),
              Text('of ${grouped(b.populationCount)}', style: type.caption),
            ],
            const Spacer(),
            selectionMenu,
          ],
        );
        final selectionLine = pathNear
            ? selectionRow
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  selectionRow,
                  Text(
                    SettlementWords.noPathNear,
                    key: const ValueKey('game-selection-no-path'),
                    style: type.caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              );
        final market = GameMarketCarousel(
          controller: c,
          height: wide ? bottomHeight : null,
        );
        final comparison = GameShapeComparison(
          data: data,
          height: QCompact.of(context)
              ? 200
              : wide
              ? bottomHeight
              : null,
        );
        final marketPanel = widget.marketAnchor?.call(market) ?? market;
        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
                openCreate(),
            const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
                openCreate(),
          },
          child: _gameOutcomeLayout(
            context,
            layout: layout,
            fan: fan,
            selectionLine: selectionLine,
            selection: selection,
            comparison: comparison,
            marketPanel: marketPanel,
            boundedMarket: (height) {
              final list = GameMarketCarousel(controller: c, height: height);
              return widget.marketAnchor?.call(list) ?? list;
            },
            liveRead: live,
            liveQuestionSupported:
                !c.market.hasApplied && c.activeView == null && windows.isEmpty,
            fanOnly: widget.fanOnly,
            leading: [
              if (creating && draft != null && viewChoices != null) editor(),
            ],
            trailing: [
              if (c.market.error != null)
                TextButton(
                  onPressed: c.market.load,
                  child: const Text(LoadWords.distributionRetry),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Compact: the four checkpoint labels sit centred on equal columns of the
/// 28 band. When a label would not fit its column, only the first and last
/// remain.
Widget _compactAxisBand(BuildContext context, double width, double scale) {
  final style = context.qlType.metadata;
  const stations = [0, 1, 2, 4];
  double widest = 0;
  for (final i in stations) {
    final painter = TextPainter(
      text: TextSpan(text: PathWindow.labels[i].toUpperCase(), style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    widest = math.max(widest, painter.width);
    painter.dispose();
  }
  final shown = width / stations.length >= widest + 8
      ? stations
      : [stations.first, stations.last];
  return SizedBox(
    key: const ValueKey('compact-fan-axis'),
    height: QuantlayChartTheme.fanAxisHeight * scale,
    child: Row(
      children: [
        for (final i in shown)
          Expanded(
            child: Align(
              alignment: i == shown.first
                  ? Alignment.centerLeft
                  : i == shown.last
                  ? Alignment.centerRight
                  : Alignment.center,
              child: Text(
                PathWindow.labels[i].toUpperCase(),
                textAlign: TextAlign.center,
                maxLines: 1,
                softWrap: false,
                style: style,
              ),
            ),
          ),
      ],
    ),
  );
}

class _OutcomePlot extends StatelessWidget {
  const _OutcomePlot({
    required this.spec,
    required this.data,
    required this.wide,
    required this.onPick,
    this.liveRead,
    this.compare = GameViewCompare.none,
    this.compact = false,
  });
  final TrajectorySpec spec;
  final LiveGameRead? liveRead;
  final GameOutcomeData data;
  final bool wide;

  /// Compact: the paths fill the panel, the two extremes sit inside its
  /// corners, the side labels do not render, and the origin is the accent.
  final bool compact;
  final GameViewCompare compare;
  final ValueChanged<int> onPick;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final chart = QuantlayChartTheme.of(context);
      final marginalWidth = wide
          ? QuantlayChartTheme.marginalWidthFor(box.maxWidth)
          : 0.0;
      final right = wide ? marginalWidth + QuantlayChartTheme.columnGap : 0.0;
      final inset = compact ? 0.0 : QuantlayChartTheme.axisInset;
      final (low, high) = data.domain;
      double y(num value) => (high - value) / (high - low) * box.maxHeight;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          if (compact) ...[
            Positioned(
              left: 8,
              top: 6,
              child: Text(
                '${high > 0 ? '+' : ''}${high.round()}',
                style: context.qlType.metadata,
              ),
            ),
            Positioned(
              left: 8,
              bottom: 6,
              child: Text(
                '${low > 0 ? '+' : ''}${low.round()}',
                style: context.qlType.metadata,
              ),
            ),
          ] else
            for (final value in [high, if (low < 0 && high > 0) 0, low])
              Positioned(
                left: 0,
                top: (y(value) - 6).clamp(0.0, box.maxHeight - 14),
                child: Text(
                  '${value > 0 ? '+' : ''}${value.round()}',
                  style: context.qlType.metadata,
                ),
              ),
          Positioned(
            left: inset,
            right: right,
            top: 0,
            bottom: 0,
            child: Semantics(
              key: const ValueKey('game-outcome-paths'),
              label:
                  '${data.shown.length} highlighted paths. ${data.bundle.homeCode} ahead above zero; ${data.bundle.awayCode} ahead below.',
              image: true,
              child: VisibleChart(
                builder: (_) => PathDraw(
                  snapshot: spec.bundle.snapshotKey,
                  count: spec.bundle.paths.length,
                  selection: Object.hash(
                    spec.all,
                    Object.hashAll(spec.indices),
                  ),
                  builder: (_, reveal, recolor) => liveRead == null
                      ? TrajectorySurface(
                          key: ValueKey(spec.bundle.snapshotKey),
                          spec: spec.withMotion(reveal, recolor),
                          onPick: onPick,
                          onHover: data.controller.hoverPath,
                        )
                      : TrajectoryInteraction(
                          spec: spec,
                          onPick: onPick,
                          onHover: (probe) =>
                              data.controller.hoverPath(probe?.ordinal),
                          child: CustomPaint(
                            painter: _GameReadPathPainter(
                              paths: spec.bundle.paths,
                              domain: spec.domain,
                              selected: spec.indices.toSet(),
                              all: spec.all,
                              palette: spec.palette,
                              live: liveRead,
                              reveal: reveal,
                            ),
                            child: const SizedBox.expand(),
                          ),
                        ),
                ),
              ),
            ),
          ),
          if (compare != GameViewCompare.none &&
              data.controller.market.population != null)
            Positioned(
              left: inset,
              right: right,
              top: 0,
              bottom: 0,
              child: IgnorePointer(
                child: Semantics(
                  image: true,
                  label: compare == GameViewCompare.baseline
                      ? 'Typical path: this view compared with the complete saved baseline. Counts unchanged.'
                      : 'Selected market line. Counts unchanged.',
                  child: CustomPaint(
                    key: const ValueKey('game-view-comparison'),
                    painter: _ViewComparisonPainter(
                      data,
                      compare,
                      chart.accent,
                      compare == GameViewCompare.market
                          ? context.qlColors.market
                          : chart.pinned,
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: inset,
            right: right,
            top: 0,
            bottom: 0,
            child: IgnorePointer(
              child: CustomPaint(
                painter: _OutcomeGuides(
                  spec.recorded,
                  spec.domain,
                  chart.rule,
                  compact ? chart.accent : context.qlScheme.onSurface,
                ),
              ),
            ),
          ),
          if (!compact) ...[
            Positioned(
              left: QuantlayChartTheme.axisInset + 12,
              top: 0,
              child: Text(
                '${data.bundle.home.toUpperCase()} AHEAD',
                style: context.qlType.kicker,
              ),
            ),
            Positioned(
              left: QuantlayChartTheme.axisInset + 12,
              bottom: 0,
              child: Text(
                '${data.bundle.away.toUpperCase()} AHEAD',
                style: context.qlType.kicker,
              ),
            ),
          ],
          if (data.threshold case final double threshold)
            _outcomeThresholdLabel(context, game: data.bundle,
              threshold: threshold, y: y(threshold), height: box.maxHeight,
              right: right),
          if (data.threshold case final double threshold)
            Positioned(
              left: inset,
              right: 0,
              top: 0,
              bottom: 0,
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _ThresholdPainter(y(threshold), chart.accent),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _ViewComparisonPainter extends CustomPainter {
  const _ViewComparisonPainter(
    this.data,
    this.compare,
    this.ink,
    this.reference,
  );
  final GameOutcomeData data;
  final GameViewCompare compare;
  final Color ink, reference;
  @override
  void paint(Canvas canvas, Size size) {
    final population = data.controller.market.population;
    if (population == null) return;
    double y(num v) =>
        (data.domain.$2 - v) / (data.domain.$2 - data.domain.$1) * size.height;
    // The station medians come with the reading and the population; the
    // painter draws them and sorts nothing.
    void typical(List<double> values, Color color, {bool dashed = false}) {
      if (values.isEmpty) return;
      final path = Path();
      for (var i = 0; i < values.length; i++) {
        final x = (trajectoryStations[i] + 11.6) / 23.2 * size.width;
        if (i == 0) {
          path.moveTo(x, y(values[i]));
        } else {
          path.lineTo(x, y(values[i]));
        }
      }
      final pen = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      if (!dashed) {
        canvas.drawPath(path, pen);
        return;
      }
      for (final metric in path.computeMetrics()) {
        for (var at = 0.0; at < metric.length; at += 10) {
          canvas.drawPath(
            metric.extractPath(at, math.min(at + 6, metric.length)),
            pen,
          );
        }
      }
    }

    typical(data.selectedMedians, ink);
    if (compare == GameViewCompare.baseline) {
      typical(
        GameOutcomeData.baselineMedians(population),
        reference,
        dashed: true,
      );
    } else if (data.threshold case final double line) {
      canvas.drawLine(
        Offset(0, y(line)),
        Offset(size.width, y(line)),
        Paint()
          ..color = reference
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ViewComparisonPainter old) =>
      old.data != data ||
      old.compare != compare ||
      old.ink != ink ||
      old.reference != reference;
}

class _ThresholdPainter extends CustomPainter {
  const _ThresholdPainter(this.y, this.color);
  final double y;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    if (y < 0 || y > size.height) return;
    final pen = Paint()
      ..color = color.withValues(alpha: .7)
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 8) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + 4, size.width), y),
        pen,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ThresholdPainter old) =>
      old.y != y || old.color != color;
}

/// The deployed chart label, shared by uniform and partial saved sources.
Widget _outcomeThresholdLabel(BuildContext context, {
  required GameIdentity game, required double threshold,
  required double y, required double height, double right = 0,
}) => Positioned(
  right: right + 12,
  top: (y - 16).clamp(12.0, height - 28),
  child: Text(
    threshold == 0 ? 'TIE'
        : '${threshold < 0 ? game.awayCode : game.homeCode} BY ${threshold.abs().toStringAsFixed(threshold == threshold.roundToDouble() ? 0 : 1)}',
    style: context.qlType.label.copyWith(color: QuantlayChartTheme.of(context).accent),
  ),
);

class _OutcomeGuides extends CustomPainter {
  const _OutcomeGuides(this.recorded, this.domain, this.color, this.ink);
  final RecordedPathPopulation recorded;
  final (double, double) domain;
  final Color color, ink;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = color
      ..strokeWidth = 1;
    canvas.save();
    canvas.clipPath(RecordedPathLane(recorded,
      Rect.fromLTRB(.6 / 23.2 * size.width, 0, 22.6 / 23.2 * size.width, size.height),
      domain, stations: trajectoryStations,
    ).hull);
    for (final station in trajectoryStations.skip(1).take(3)) {
      final x = (station + 11.6) / 23.2 * size.width;
      for (var y = 0.0; y < size.height; y += 8) {
        canvas.drawLine(
          Offset(x, y),
          Offset(x, math.min(y + 3, size.height)),
          pen,
        );
      }
    }
    canvas.restore();
    if (domain.$1 <= 0 && domain.$2 >= 0) {
      final y = domain.$2 / (domain.$2 - domain.$1) * size.height;
      canvas.drawCircle(
        Offset(.6 / 23.2 * size.width, y),
        4,
        Paint()..color = ink,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _OutcomeGuides old) =>
      recorded != old.recorded || domain != old.domain || color != old.color || ink != old.ink;
}

/// The shape at the fan's end: the final margins of every saved game as
/// bars along the fan's own margin axis (stone), the selection's inside
/// them (teal), the claim's line carried across. One figure, drawn once.
class _ShapeEndPainter extends CustomPainter {
  const _ShapeEndPainter({
    required this.full,
    required this.selected,
    required this.range,
    required this.domain,
    required this.threshold,
    required this.stone,
    required this.teal,
    required this.rule,
    required this.claim,
  });
  final List<double> full;
  final List<double>? selected;
  final (double, double) range, domain;
  final double? threshold;
  final Color stone, teal, rule, claim;
  @override
  void paint(Canvas canvas, Size size) {
    final (low, high) = range;
    final (dLow, dHigh) = domain;
    final span = math.max(1e-9, dHigh - dLow);
    double y(num v) => (dHigh - v) / span * size.height;
    canvas.drawLine(
      Offset(.5, 0),
      Offset(.5, size.height),
      Paint()
        ..color = rule
        ..strokeWidth = 1,
    );
    final bins = full.length;
    if (bins == 0) return;
    var peak = full.fold(0.0, math.max);
    if (selected != null) peak = math.max(peak, selected!.fold(0.0, math.max));
    if (peak <= 0) return;
    final binSpan = (high - low) / bins;
    final barHeight = math.max(1.0, binSpan / span * size.height - 1);
    final left = 6.0, width = math.max(0.0, size.width - 10);
    final stonePaint = Paint()..color = stone.withValues(alpha: .45);
    final tealPaint = Paint()..color = teal;
    for (var i = 0; i < bins; i++) {
      final centre = low + (i + .5) * binSpan;
      final top = y(centre) - barHeight / 2;
      if (full[i] > 0) {
        canvas.drawRect(
          Rect.fromLTWH(left, top, width * full[i] / peak, barHeight),
          stonePaint,
        );
      }
      if (selected != null && selected![i] > 0) {
        canvas.drawRect(
          Rect.fromLTWH(left, top, width * selected![i] / peak, barHeight),
          tealPaint,
        );
      }
    }
    if (threshold != null) {
      final ty = y(threshold!);
      final dash = Paint()
        ..color = claim
        ..strokeWidth = 1;
      for (var x = 0.0; x < size.width; x += 8) {
        canvas.drawLine(
          Offset(x, ty),
          Offset(math.min(x + 4, size.width), ty),
          dash,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ShapeEndPainter old) =>
      old.full != full ||
      old.selected != selected ||
      old.range != range ||
      old.domain != domain ||
      old.threshold != threshold ||
      old.stone != stone ||
      old.teal != teal ||
      old.rule != rule ||
      old.claim != claim;
}
