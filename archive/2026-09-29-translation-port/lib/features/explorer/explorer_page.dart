import '../../widgets/game_result_line.dart';
import '../../widgets/section_index.dart';
import 'compact_game_scene.dart';
import 'compact_density_card.dart';
import '../../platform/device.dart';
import 'summary_curve_panel.dart';
import '../../layout/compact_layout.dart';
import '../navigation/section_router.dart';
import '../loading/arrival_gate.dart';
import '../loading/loading_surface.dart';
import '../../widgets/surface.dart';
import 'inner_games_bar.dart';
import '../players/player_directory_data.dart';
import '../players/player_directory_list.dart';
import 'finding_threshold_ladder.dart';
import '../markets/game_market_carousel.dart';
import '../state/market_words.dart';
import '../state/population_words.dart';
import '../workspace/aligned_workspace_row.dart';
import 'game_context_header.dart';
import '../../widgets/chart_card.dart';
import '../../widgets/sticky_header.dart';
import 'game_outcome_explorer.dart';
import '../../layout/page_format.dart';
import '../../layout/spacing.dart';
import '../builds/build_sheet_transition.dart';
import '../builds/build_controller.dart';
import '../builds/build_scope.dart';
import '../builds/build_sheet.dart';
import '../builds/build_readout.dart';
import '../builds/research_build.dart';
import '../../layout/adaptation.dart';
import '../matchup_signature/matchup_signature.dart';
import '../matchup_signature/matchup_brief.dart';
import '../review/review_page.dart' deferred as review_part;
import '../review/review_repository.dart';
import '../guild/guild_page.dart' deferred as guild_part;
import '../guild/guild_controller.dart';
import '../what_if/what_if_controller.dart';
import '../what_if/what_if_page.dart' deferred as what_if_part;

import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import '../../theme.dart';
import '../../widgets/quantlay_footer.dart';
import '../../widgets/quantlay_header.dart';
import '../live/live_feed_widgets.dart';
import '../live/live_feed.dart';
import '../homepage/featured_game_header.dart' show CompactGameSceneBand;
import '../homepage/slate_schedule.dart';
import '../live/live_game_mock.dart';
import '../markets/market_contract.dart';
import '../markets/market_question_families.dart' show forgetMarketQuestions;
import '../markets/market_filter_controls.dart';
import '../markets/mobile_question_panel.dart';
import '../markets/market_readout.dart';
import '../markets/game_market_rail.dart';
import '../workspace/game_brief.dart';
import '../briefing/briefing_item.dart';
import '../workspace/analyst_controller.dart';
import '../workspace/analyst_panel.dart';
import '../workspace/game_chat_sheet.dart';
import '../workspace/game_support_row.dart';
import '../players/player_controller.dart';
import '../players/player_brief.dart';
import '../workspace/workspace_data.dart';
import '../workspace/attack_evidence.dart';
import '../workspace/attack_brief.dart';
import '../workspace/attack_matchup_panel.dart';
import '../workspace/workspace_panels.dart';
import 'explorer_bundle.dart';
import 'explorer_controller.dart';
import 'explorer_card.dart';
import 'explorer_motion.dart';
import 'path_detail.dart';
import 'snapshot_info.dart';

/// The Games page's line above its title, as every page carries one: what
/// the page holds, then what makes it Quantlay's.
const gamesEyebrow = 'Saved matchups · Simulated before kickoff';

/// Top-level blocks: one 20 gap on compact, the inherited rhythm elsewhere.
/// Each block paints into its own layer, so a scroll or one block's motion
/// never re-records the others' painters.
class _Blocks extends StatelessWidget {
  const _Blocks({required this.gap, required this.children, this.index});
  final QSpace gap;
  final List<Widget> children;

  /// The page index's name for each block, in order: a named block is a
  /// section of the page's edge index; a null leaves the naming to the
  /// blocks inside it.
  final List<String?>? index;
  @override
  Widget build(BuildContext context) {
    final blocks = [
      for (final (i, child) in children.indexed)
        RepaintBoundary(
          child: index != null && i < index!.length && index![i] != null
              ? QIndexedSection(label: index![i]!, child: child)
              : child,
        ),
    ];
    return QCompact.of(context)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: QCompact.blockGap,
            children: blocks,
          )
        : QColumn(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            gap: gap,
            children: blocks,
          );
  }
}

class ExplorerPage extends StatefulWidget {
  const ExplorerPage({
    super.key,
    required this.controller,
    this.story,
    this.onDestination,
    this.animateHeader = false,
    this.analyst,
    this.whatIf,
  });
  final ExplorerController controller;
  final WorkspaceAnalyst? analyst;
  final WhatIfController? whatIf;
  final BriefingItem? story;
  final ValueChanged<int>? onDestination;
  final bool animateHeader;
  @override
  State<ExplorerPage> createState() => _ExplorerPageState();
}

class _ExplorerPageState extends State<ExplorerPage> {
  int explorerView = 0;
  String? explorerIdentity;
  late final signatures = MatchupSignatureRepository(
    assets: widget.controller.repository.assets,
  );
  void turnExplorer(int page) {
    if (page == explorerView) return;
    setState(() => explorerView = page);
  }

  void openMatchup(MatchupEvidence evidence) {
    prepareBrief();
    brief.showMatchup(evidence);
  }

  late final members = widget.controller.repository.catalog();

  /// Which secondary block is open on compact: one at a time, kept for the
  /// same game, forgotten when the game or the page changes.
  final sections = QCompactSections();


  /// True while this page's own sheet, brief, player modal or full build
  /// editor covers the page; the shell keeps its bars away meanwhile.
  final covering = ValueNotifier<bool>(false);

  /// Past 40 of scroll the compact title becomes a 44 bar under the chrome.
  /// The title and the pinned header follow this without a page rebuild.
  final titleCollapsed = ValueNotifier<bool>(false);
  void titleScrolled() {
    final next = scroll.hasClients && scroll.offset > 40;
    if (next != titleCollapsed.value && mounted) titleCollapsed.value = next;
    final away = scroll.hasClients && sceneScrolledAway();
    if (away != sceneAway.value && mounted) sceneAway.value = away;
  }

  /// The phone's scene band, measured to know when it has gone.
  final sceneKey = GlobalKey(debugLabel: 'compact game scene');

  /// True once the phone's scene band has scrolled under the collapsed
  /// title: its strip then pins beneath the title, as the desktop header's
  /// does.
  final sceneAway = ValueNotifier<bool>(false);
  bool sceneScrolledAway() {
    final box = sceneKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return false;
    final top = viewport.getOffsetToReveal(box, 0).offset;
    return scroll.offset >=
        top + box.size.height - QCompactCollapsedTitle.height;
  }

  /// The guide every page shares: how Quantlay works.
  void openGuideSheet() => showQuantlayGuideSheet(context);

  Widget gamesBand() => InnerGamesBar(
    repository: widget.controller.repository,
    selectedGameId: widget.controller.requestedGameId,
    onSelect: (m) {
      final shared = GameNavigationScope.maybeOf(context);
      if (shared != null) {
        shared.onOpen(m);
      } else {
        widget.controller.load(m.gameId, expectedDigest: m.digest);
      }
    },
  );
  late final analyst = widget.analyst ?? WorkspaceAnalyst(widget.controller);
  ResearchBuildController? research;
  ResearchBuildController? ownedResearch;
  final buildsFocus = FocusScopeNode(debugLabel: 'Your builds');
  FocusNode? buildsOpener;
  LocalHistoryEntry? buildsEntry;
  bool returningFromBuildChat = false;
  void buildsChanged() {
    if (disposing || !mounted) return;
    if (research?.open != true && buildsEntry != null) {
      final entry = buildsEntry;
      buildsEntry = null;
      entry?.remove();
    }
    if (analyst.selectedBuild?.owner != research?.owner) {
      analyst.clearBuild();
      analyst.history.removeWhere(
        (a) =>
            a.researchBuild != null &&
            a.researchBuild!.owner != research?.owner,
      );
      analyst.pinned.removeWhere(
        (a) =>
            a.researchBuild != null &&
            a.researchBuild!.owner != research?.owner,
      );
    }
    setState(() {});
  }

  void closeBuilds({bool restore = true}) {
    research?.close();
    buildsEntry?.remove();
    buildsEntry = null;
    if (restore && buildsOpener?.context != null) buildsOpener!.requestFocus();
  }

  void showBuilds() {
    if (widget.controller.bundle == null) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
        content: Text('Builds need a complete saved game. This game has a partial forecast.'),
      ));
      return;
    }
    if (research == null) return;
    closeBrief();
    returningFromBuildChat = false;
    closeAnalyst();
    if (research!.open) {
      closeBuilds();
      return;
    }
    buildsOpener = FocusManager.instance.primaryFocus;
    research!.show();
    buildsEntry = LocalHistoryEntry(
      onRemove: () {
        buildsEntry = null;
        if (!disposing) research?.close();
      },
    );
    ModalRoute.of(context)?.addLocalHistoryEntry(buildsEntry!);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && research?.open == true) buildsFocus.requestFocus();
    });
  }

  void buildReadout(String id, String? compareId) async {
    final r = research;
    if (r == null) return;
    closeBuilds(restore: false);
    await Navigator.push<void>(
      context,
      quantlayRoute<void>(
        context,
        pattern: QuantlayTransition.detail,
        builder: (_) =>
            BuildReadoutPage(controller: r, buildId: id, compareId: compareId),
      ),
    );
    if (mounted && r.find(id) != null) {
      r.select(id);
      showBuilds();
    }
  }

  void askBuild(ResearchBuild b) {
    analyst.selectBuild(b);
    closeBuilds(restore: false);
    showAnalyst();
    returningFromBuildChat = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) focus.requestFocus();
    });
  }

  Future<void> addToBuild(
    List<MarketClause> clauses, {
    List<MarketClause> given = const [],
    bool chooseDestination = false,
  }) async {
    final r = research, bundle = widget.controller.bundle;
    if (r == null || bundle == null || clauses.isEmpty) return;
    closeBrief();
    if (chooseDestination || r.active == null || r.active!.archived) {
      final choice = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Add to a build'),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, 'new'),
              child: const Text('Create a new build'),
            ),
            for (final b in r.visible)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, b.id),
                child: Text(b.name),
              ),
          ],
        ),
      );
      if (!mounted || choice == null) return;
      if (choice == 'new') {
        r.create(name: bundle.title);
      } else {
        r.select(choice);
      }
    }
    final beforeAdd = r.active!;
    BuildReceipt? receipt;
    for (final role in BuildClauseRole.values) {
      for (final clause in role == BuildClauseRole.outcome ? clauses : given) {
        final b = r.active;
        if (b == null) return;
        receipt = r.mutate(
          BuildMutation(
            buildId: b.id,
            owner: b.owner,
            expectedRevision: b.revision,
            idempotencyKey: r.newId('add'),
            operation: BuildOperation.add,
            clause: BuildClause.fromMarket(
              r.newId('outcome'),
              BuildSnapshot.fromBundle(bundle),
              clause,
              role: role,
            ),
          ),
        );
      }
    }
    if (!mounted || receipt == null) return;
    final undo = BuildReceipt(
      r.newId('add-group'),
      beforeAdd,
      r.active!,
      receipt.message,
      changed: r.active!.revision != beforeAdd.revision,
    );
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 96),
        content: QWrap(
          gap: QSpace.snug,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(receipt.message),
            TextButton(
              onPressed: () async {
                if (!r.undo(undo)) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'The build changed. Choose a destination for the next outcome.',
                      ),
                    ),
                  );
                  return;
                }
                await addToBuild(
                  clauses,
                  given: given,
                  chooseDestination: true,
                );
              },
              child: const Text('Choose another build'),
            ),
          ],
        ),
        action: undo.changed
            ? SnackBarAction(label: 'Undo', onPressed: () => r.undo(undo))
            : null,
      ),
    );
    if (!r.open) showBuilds();
  }

  bool get canBuildCurrentView {
    final q = widget.controller.market.applied;
    return q == null ||
        (q.join == MarketJoin.all &&
            (q.population?.join ?? MarketJoin.all) == MarketJoin.all);
  }

  Future<void> addCurrentViewToBuild() => addToBuild(
    currentBuildOutcomes(),
    given: widget.controller.market.applied?.population?.clauses ?? const [],
  );

  List<MarketClause> currentBuildOutcomes() {
    final c = widget.controller;
    if (c.market.hasApplied) return c.market.applied!.clauses;
    final d = c.bundle == null
        ? null
        : MarketDefinition.forQuestion(c.bundle!, c.question);
    if (d == null) return const [];
    return [MarketClause(id: 'question', definition: d)];
  }

  final scroll = ScrollController(),
      focus = FocusNode(debugLabel: 'Game analyst composer');
  final chartKey = GlobalKey(), marketKey = GlobalKey();
  final questionPanelKey = GlobalKey(), scrollViewportKey = GlobalKey();
  final analystKey = GlobalKey<AnalystPanelState>();
  final filtersKey = GlobalKey<MarketFilterControlsState>();
  final bodyKey = GlobalKey();
  final brief = GameBriefController();
  final briefFocus = FocusScopeNode(debugLabel: 'Game brief');
  FocusNode? briefOpener;
  LocalHistoryEntry? briefEntry;
  List<MarketCatalog> feedCatalogs = const [];
  String? catalogSnapshot;

  /// Whether the market wanted its prices when the page last looked: on a
  /// phone it turns once a market list's rows come into view.
  late bool pricesWanted = widget.controller.market.pricesWanted;

  /// The feed the page reads its catalogs from, for the page's last look.
  LiveFeedRepository? liveFeed;

  /// The revision last accepted, so a polled envelope that changed nothing
  /// about the catalog does not re-accept it.
  String? acceptedCatalogRevision;

  void syncCatalog() {
    final m = widget.controller.market;
    final id = m.catalogIdentity?.member.gameId;
    final inline = feedCatalogs.where((c) => c.gameId == id).firstOrNull;
    if (inline != null) {
      if (inline.revision != acceptedCatalogRevision) {
        acceptedCatalogRevision = inline.revision;
        m.acceptCatalog(inline);
      }
      return;
    }
    final feed = mounted ? QuantlayLiveScope.maybeOf(context) : null;
    // A phone keeps the catalog of the game whose prices are in view and no
    // other: a game the page has moved on from is let go.
    if (QDevice.phoneMemory) feed?.keepCatalogOf(m.pricesWanted ? id : null);
    if (id == null || feed == null || !feed.hasCatalog(id)) {
      acceptedCatalogRevision = null;
      m.catalogUnavailable();
      return;
    }
    // A phone reads the pulled odds only once a market list's rows are in
    // view and need their prices: the page's first screens, and a page kept
    // offstage, never decode a catalog.
    if (!m.pricesWanted) return;
    final held = m.pendingCatalog ?? m.catalog;
    if (QDevice.phoneMemory && held != null) {
      // The revision the feed names is the one held: it stands, available
      // again if the feed had withdrawn it, and nothing is read twice.
      if (held.revision == feed.catalogRevision(id)) {
        if (!m.catalogAvailable) {
          acceptedCatalogRevision = held.revision;
          m.acceptCatalog(held);
        }
        return;
      }
      // A phone holds one catalog: an older revision is let go before the
      // newer one is read, never kept beside it.
      acceptedCatalogRevision = null;
      m.releaseCatalog();
    }
    // The pulled odds are served on request, by revision: fetch this game's
    // once and accept it if the game is still the one on the page.
    feed.catalogFor(id).then((catalog) {
      if (!mounted ||
          catalog == null ||
          widget.controller.cardIdentity?.member.gameId != id ||
          catalog.revision == acceptedCatalogRevision) {
        return;
      }
      acceptedCatalogRevision = catalog.revision;
      widget.controller.market.acceptCatalog(catalog);
    });
  }

  void sessionChanged() {
    final identity = widget.controller.bundle?.snapshotKey;
    if (identity != explorerIdentity) {
      explorerIdentity = identity;
      explorerView = 0;
    }
    if (brief.snapshotKey != widget.controller.cardIdentity?.snapshotKey) {
      briefEntry?.remove();
      briefEntry = null;
      brief.bind(widget.controller.cardIdentity?.snapshotKey);
    }
    if (widget.controller.market.catalogIdentity?.snapshotKey !=
        widget.controller.cardIdentity?.snapshotKey) {
      widget.controller.market.bind(widget.controller.bundle,
        catalogFor: widget.controller.cardIdentity);
    }
    if (catalogSnapshot != widget.controller.cardIdentity?.snapshotKey) {
      catalogSnapshot = widget.controller.cardIdentity?.snapshotKey;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) syncCatalog();
      });
    }
    // A phone's market list came into view: its prices are read now.
    final wanted = widget.controller.market.pricesWanted;
    if (wanted != pricesWanted) {
      pricesWanted = wanted;
      if (wanted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) syncCatalog();
        });
      }
    }
    if (brief.open &&
        brief.mode == GameBriefMode.path &&
        widget.controller.selected == null) {
      closeBrief(fromScroll: true);
    }
  }

  bool promotingBrief = false;
  Future<void> chooseSavedGame() async {
    final catalog = await members;
    if (!mounted) return;
    final selected = await showModalBottomSheet<ExplorerMember>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SizedBox(
        height: (MediaQuery.sizeOf(context).height * .85).clamp(180.0, 650.0),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Saved games',
                      style: context.qlText.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close saved games',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: catalog.length,
                itemBuilder: (context, index) {
                  final game = catalog[index];
                  return ListTile(
                    title: Text('${game.away} at ${game.home}'),
                    subtitle: Text('Week ${game.week} · ${game.season}'),
                    selected:
                        game.gameId == widget.controller.bundle?.member.gameId,
                    onTap: () => Navigator.pop(context, game),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    if (selected != null && mounted) {
      final shared = GameNavigationScope.maybeOf(context);
      if (shared != null) {
        shared.onOpen(selected);
      } else {
        widget.controller.load(
          selected.gameId,
          expectedDigest: selected.digest,
        );
      }
    }
  }

  bool playerModalOpen = false;
  BuildContext? playerModalContext;
  void briefChanged() {
    // Every brief opens as the site's one side sheet: the full-height route
    // at the trailing edge, as every other side sheet does.
    if (brief.open && !playerModalOpen && !promotingBrief && mounted) {
      promotingBrief = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        promotingBrief = false;
        if (mounted && brief.open && !playerModalOpen) presentBriefModal();
      });
    }
    if (!brief.open && playerModalOpen && playerModalContext != null) {
      final modal = playerModalContext!;
      playerModalContext = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (modal.mounted) {
          final route = ModalRoute.of(modal);
          if (route?.isCurrent == true) {
            Navigator.of(modal).pop();
          } else if (route != null) {
            Navigator.of(modal).removeRoute(route);
          }
        }
      });
    }
    if (mounted && !disposing) setState(() {});
  }

  void closeBrief({bool fromScroll = false}) {
    if (!brief.open) return;
    final restoreFocus = !fromScroll || briefFocus.hasFocus;
    brief.close();
    briefEntry?.remove();
    briefEntry = null;
    final opener = briefOpener?.context != null
        ? briefOpener
        : filtersKey.currentState?.opener;
    if (restoreFocus && opener?.context != null) {
      opener!.requestFocus();
    }
  }

  void prepareBrief() {
    returningFromBuildChat = false;
    closeBuilds(restore: false);
    closeAnalyst();
    userScrolling = false;
    outsideScroll = 0;
    scrollBurst?.cancel();
    if (playerModalOpen) return;
    if (!brief.open) {
      briefOpener = FocusManager.instance.primaryFocus;
    }
    if (briefEntry == null) {
      briefEntry = LocalHistoryEntry(
        onRemove: () {
          briefEntry = null;
          if (!disposing) brief.close();
        },
      );
      ModalRoute.of(context)?.addLocalHistoryEntry(briefEntry!);
    }
  }

  Future<void> showMarket() async {
    final c = widget.controller, key = c.bundle?.snapshotKey;
    prepareBrief();
    brief.showMarket();
    await c.market.load();
    if (!mounted || key != c.bundle?.snapshotKey) return;
    final quick = c.market.hasApplied
        ? null
        : MarketDefinition.forQuestion(c.bundle!, c.question);
    if (quick != null && c.market.population != null) {
      final savedDraft = c.market.dirty ? c.market.draft : null;
      c.market.replaceDraft([
        MarketClause(id: c.market.newRowId, definition: quick),
      ]);
      await c.market.applyAsync();
      if (!mounted || key != c.bundle?.snapshotKey) return;
      if (savedDraft != null) c.market.replaceDraft(savedDraft.clauses);
    }
  }

  void editMarket() {
    closeBrief();
    turnExplorer(0);
    filtersKey.currentState?.edit();
    reveal(
      QuantlayPresentation.of(context).compact ? questionPanelKey : chartKey,
    );
  }

  void selectMarketPath(int ordinal) {
    turnExplorer(0);
    widget.controller.select(ordinal);
    widget.controller.checkpoint(5);
    path();
    reveal(chartKey);
  }

  void outsideWheel(PointerSignalEvent event) {
    if (playerModalOpen ||
        QuantlayPresentation.of(context).focusedDetail ||
        !brief.open ||
        event is! PointerScrollEvent ||
        event.scrollDelta.dy.abs() < 24 ||
        event.scrollDelta.dy.abs() <= event.scrollDelta.dx.abs() ||
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed) {
      return;
    }
    closeBrief(fromScroll: true);
  }

  bool expanded = false, covered = false;
  bool userScrolling = false, disposing = false;
  double outsideScroll = 0;
  LocalHistoryEntry? chatEntry;
  Timer? scrollBurst;
  List<BriefingItem> reports = const [];
  @override
  void initState() {
    super.initState();
    scroll.addListener(titleScrolled);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.controller.ensureGapSlate();
    });
    explorerIdentity = widget.controller.bundle?.snapshotKey;
    brief.bind(widget.controller.cardIdentity?.snapshotKey);
    widget.controller.addListener(sessionChanged);
    brief.addListener(briefChanged);
    BriefingRepository(assets: widget.controller.repository.assets)
        .load()
        .then((items) {
          if (mounted) setState(() => reports = items);
        })
        .catchError((Object _) {});
  }

  QuantlayShellHooksController? shellHooks;

  @override
  void didUpdateWidget(covariant ExplorerPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A new controller takes the session listener with it; the old one
    // never keeps calling a page that no longer reads it.
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(sessionChanged);
      widget.controller.addListener(sessionChanged);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextResearch =
        ResearchBuildScope.maybeOf(context) ??
        (ownedResearch ??= ResearchBuildController(
          repository: widget.controller.repository,
        )..bindOwner('guest', initial: true));
    if (research != nextResearch) {
      research?.removeListener(buildsChanged);
      research = nextResearch;
      research!.addListener(buildsChanged);
    }
    if (brief.open && !playerModalOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) briefChanged();
      });
    }
    final feed = liveFeed = QuantlayLiveScope.maybeOf(context);
    feedCatalogs = feed?.marketCatalogs ?? const [];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) syncCatalog();
    });
    // Compact: the shell's Ask tab opens this page's conversation and its
    // selection chip acts here; leaving the page hands both back and forgets
    // which block was open.
    final hooks = shellHooks = QuantlayShellChat.maybeOf(context);
    final active = TickerMode.valuesOf(context).enabled;
    if (!active) sections.reset(null);
    if (hooks != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final mine = hooks.value?.covering == covering;
        if (active && !mine) {
          hooks.value = QuantlayShellHooks(
            ask: showAnalyst,
            viewSelection: showMarket,
            editSelection: editMarket,
            covering: covering,
          );
        } else if (!active && mine) {
          hooks.value = null;
        }
      });
    }
  }

  @override
  void dispose() {
    disposing = true;
    // A phone that leaves the page having moved off the game whose prices
    // it read lets go of that game's catalog and the rows built on it.
    if (QDevice.phoneMemory && !widget.controller.market.pricesWanted) {
      liveFeed?.keepCatalogOf(null);
      forgetMarketQuestions(widget.controller);
    }
    final hooks = shellHooks;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      hooks?.clearFor(covering);
      covering.dispose();
    });
    sections.dispose();
    research?.removeListener(buildsChanged);
    buildsEntry?.remove();
    ownedResearch?.dispose();
    buildsFocus.dispose();
    widget.controller.removeListener(sessionChanged);
    brief.removeListener(briefChanged);
    briefEntry?.remove();
    brief.dispose();
    briefFocus.dispose();
    scrollBurst?.cancel();
    chatEntry?.remove();
    if (widget.analyst == null) analyst.dispose();
    scroll.removeListener(titleScrolled);
    titleCollapsed.dispose();
    sceneAway.dispose();
    scroll.dispose();
    focus.dispose();
    super.dispose();
  }

  void reveal(GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && key.currentContext != null) {
        Scrollable.ensureVisible(
          key.currentContext!,
          alignment: .06,
          duration: context.qlMotion,
        );
      }
    });
  }

  void showAnalyst() {
    if (expanded) return;
    closeBuilds(restore: false);
    closeBrief();
    userScrolling = false;
    scrollBurst?.cancel();
    outsideScroll = 0;
    chatEntry = LocalHistoryEntry(
      onRemove: () {
        chatEntry = null;
        if (!disposing && mounted) {
          focus.unfocus();
          setState(() => expanded = false);
          restoreBuildAfterChat();
          // Closing the chat closes the dock.
          QCompactDockPresence.chromeOf(context)?.close();
        }
      },
    );
    ModalRoute.of(context)?.addLocalHistoryEntry(chatEntry!);
    setState(() => expanded = true);
  }

  /// From the result in view into the chat, with the question the guide
  /// understands for it. It goes into the draft; nothing runs until sent.
  void askAboutResult() {
    final b = widget.controller.bundle;
    if (b == null) return;
    final q = widget.controller.question;
    analyst.insertSuggestion(
      q == ExplorerQuestion.all
          ? 'Explain this matchup'
          : 'Show ${b.questionLabel(q)}',
    );
    showAnalyst();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && expanded) focus.requestFocus();
    });
  }

  void closeAnalyst() {
    if (!expanded) return;
    focus.unfocus();
    chatEntry?.remove();
    if (expanded) setState(() => expanded = false);
    restoreBuildAfterChat();
  }

  void restoreBuildAfterChat() {
    if (!returningFromBuildChat) return;
    returningFromBuildChat = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          !disposing &&
          !expanded &&
          !brief.open &&
          research?.open != true) {
        showBuilds();
      }
    });
  }

  // Listen only to the game's vertical viewport. Chat and horizontal carousels
  // are separate scroll surfaces. Programmatic movement and viewport/keyboard
  // reflow do not signal that the user has returned to reading the game.
  bool gameScrolled(ScrollNotification notification) {
    if (QuantlayPresentation.of(context).focusedDetail) return false;
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    if (notification is ScrollStartNotification) {
      if (notification.dragDetails != null) outsideScroll = 0;
      userScrolling =
          notification.dragDetails != null ||
          (scroll.hasClients &&
              scroll.position.userScrollDirection != ScrollDirection.idle);
      // A population that lands mid-scroll waits for the scroll to end.
      if (notification.dragDetails != null) {
        widget.controller.market.hold = true;
      }
    } else if (notification is UserScrollNotification) {
      userScrolling = notification.direction != ScrollDirection.idle;
      if (!userScrolling) widget.controller.market.hold = false;
    } else if (notification is ScrollUpdateNotification &&
        (expanded || (brief.open && !playerModalOpen)) &&
        userScrolling) {
      // Trackpads emit many tiny wheel events, each with its own start/end.
      // Count one continuous burst, rather than requiring a single large tick.
      scrollBurst?.cancel();
      scrollBurst = Timer(
        const Duration(milliseconds: 250),
        () => outsideScroll = 0,
      );
      outsideScroll += (notification.scrollDelta ?? 0).abs();
      if (outsideScroll >= 24) {
        if (brief.open) {
          closeBrief(fromScroll: true);
        } else {
          closeAnalyst();
        }
      }
    } else if (notification is ScrollEndNotification) {
      userScrolling = false;
      widget.controller.market.hold = false;
    }
    return false;
  }

  /// A question about the game from its hero card goes to the analyst.
  void askGame(String draft) {
    analyst.insertSuggestion(draft);
    showAnalyst();
  }

  Future<void> history() => showWorkspaceHistory(
    context,
    analyst,
    (answer) {
      analyst.recall(answer);
      showAnalyst();
      analystKey.currentState?.revealAnswer(answer);
    },
    onBuilds: () {
      if (research?.open != true) showBuilds();
    },
    buildCount: research?.builds.length ?? 0,
  );

  /// A player market opens the player, not a market page.
  void openPlayerEntity(String entity) {
    final facts = analyst.facts;
    if (facts == null) return;
    final entry = playerLines(
      facts,
      widget.controller,
    ).where((e) => e.player.id == entity).firstOrNull;
    if (entry != null) playerDetails(entry.player);
  }

  Future<void> allPlayers() async {
    if (analyst.facts == null) return;
    closeBuilds(restore: false);
    closeAnalyst();
    final wasOpen = brief.open;
    if (!playerModalOpen) {
      briefEntry?.remove();
      briefEntry = null;
    }
    brief.showPlayers();
    if (!wasOpen) briefOpener = FocusManager.instance.primaryFocus;
    await presentBriefModal();
  }

  Future<void> playerDetails(
    WorkspacePlayer player, {
    MarketClause? offer,
  }) async {
    final facts = analyst.facts;
    if (facts == null ||
        facts.bundle.snapshotKey != widget.controller.cardIdentity?.snapshotKey) {
      return;
    }
    closeBuilds(restore: false);
    closeAnalyst();
    userScrolling = false;
    outsideScroll = 0;
    scrollBurst?.cancel();
    final wasOpen = brief.open;
    final full = widget.controller.bundle;
    final cached = brief.players['${player.id}:${player.teamCode}'];
    final state =
        cached ??
        PlayerAnalysisController(
          facts: facts,
          player: player,
          marketFeed: widget.controller.market,
          researchQuery: widget.controller.researchQuery,
          assets: widget.controller.repository.assets,
          playerHistory: widget.controller.playerHistory,
          reloadPopulation: full == null ? null : () =>
              widget.controller.market.repository.load(full),
          populationFuture: full == null ? null : widget.controller.market.population != null
              ? Future.value(widget.controller.market.population!)
              : widget.controller.market.repository.load(full),
        );
    if (!playerModalOpen) {
      briefEntry?.remove();
      briefEntry = null;
      if (wasOpen) brief.open = true;
    }
    brief.showPlayer(state);
    final currentResearch = widget.controller.researchQuery;
    final listed = playerLines(
      facts,
      widget.controller,
    ).where((r) => r.player.id == player.id).firstOrNull?.reading.definition;
    state.openFromResearch(
      currentResearch,
      offer:
          offer ??
          (cached == null && listed != null
              ? MarketClause(id: 'player-directory', definition: listed)
              : null),
    );
    if (!wasOpen) briefOpener = FocusManager.instance.primaryFocus;
    await presentBriefModal();
  }

  Future<void> presentBriefModal() async {
    if (playerModalOpen || !brief.open) return;
    final entry = briefEntry;
    briefEntry = null;
    entry?.remove();
    brief.open = true;
    setState(() {
      playerModalOpen = true;
      covered = true;
    });
    await Navigator.of(context, rootNavigator: true).push<void>(
      QuantlaySheetRoute<void>(
        context: context,
        pageBuilder: (modal, animation, _) {
          playerModalContext = modal;
          return ListenableBuilder(
            listenable: Listenable.merge([brief, widget.controller.market]),
            builder: (context, _) => PopScope(
              canPop:
                  !brief.open ||
                  !brief.canGoBack &&
                      brief.player?.editing != true &&
                      brief.player?.selectedBin == null,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop && !brief.playerEscape()) {
                  if (brief.canGoBack) {
                    brief.back();
                  } else {
                    closeBrief();
                  }
                }
              },
              child: GameBriefPresence(
                key: ValueKey(brief.snapshotKey),
                open: brief.open,
                routeAnimation: animation.drive(
                  CurveTween(curve: QuantlayMotion.curve),
                ),
                builder: (progress) => sharedBrief(context, progress),
              ),
            ),
          );
        },
      ),
    );
    playerModalContext = null;
    if (mounted) {
      setState(() {
        playerModalOpen = false;
        covered = false;
      });
      brief.close();
      if (ModalRoute.of(context)?.isCurrent == true &&
          briefOpener?.context != null) {
        briefOpener!.requestFocus();
      }
    }
  }

  Future<void> playerPaths() async {
    final p = brief.player, r = p?.result;
    if (p == null || r == null) return;
    final c = widget.controller;
    c.market.population = r.population;
    final query = r.pathQuery;
    if (query == null) return;
    c.market.replaceQuery(query);
    if (!await c.market.applyAsync() || !mounted) return;
    p.rememberPathHandoff(query);
    if (r.matchingIds.isNotEmpty) {
      selectMarketPath(r.matchingIds.first);
    }
  }

  Future<void> playerWhatIf() async {
    final evidence = brief.player?.evidence;
    if (evidence == null) return;
    closeBrief();
    final shared = widget.whatIf;
    final whatIf =
        shared ?? WhatIfController(repository: widget.controller.repository);
    if (shared != null) widget.onDestination?.call(2);
    await whatIf.init();
    if (!mounted) {
      if (shared == null) whatIf.dispose();
      return;
    }
    whatIf.chooseTeam(evidence.player.teamCode);
    final member = whatIf.catalog
        .where(
          (m) =>
              m.gameId == evidence.facts.bundle.member.gameId &&
              m.digest == evidence.facts.bundle.member.digest,
        )
        .firstOrNull;
    if (member != null) whatIf.chooseMatchup(member);
    whatIf.compose(
      'Explore a change for ${evidence.player.name} in ${evidence.facts.bundle.title}.',
    );
    if (shared != null) return;
    await what_if_part.loadLibrary();
    if (!mounted) {
      whatIf.dispose();
      return;
    }
    Navigator.push<void>(
      context,
      quantlayRoute<void>(
        context,
        builder: (_) =>
            what_if_part.WhatIfPage(controller: whatIf, initialChat: true),
      ),
    ).whenComplete(whatIf.dispose);
  }

  Future<void> restore(WorkspaceAnswer a) async {
    if (widget.controller.bundle?.snapshotKey != a.bundle.snapshotKey) {
      await widget.controller.load(
        a.bundle.member.gameId,
        expectedDigest: a.bundle.member.digest,
      );
    }
    if (mounted && analyst.canApply(a)) {
      analyst.recall(a);
      analystKey.currentState?.revealAnswer(a);
      if (a.kind == AnswerKind.outcome) analyst.show(a);
    }
  }

  Widget analystPanel(bool fullHeight, VoidCallback onResize) => AnalystPanel(
    key: analystKey,
    analyst: analyst,
    focus: focus,
    active: expanded,
    fullHeight: fullHeight,
    docked: true,
    onResize: onResize,
    onClose: closeAnalyst,
    onHistory: history,
    onBuild: () {
      returningFromBuildChat = false;
      closeAnalyst();
      showBuilds();
    },
    onRestore: restore,
    onPlayer: (player) => playerDetails(player),
    onShowChart: () {
      closeAnalyst();
      reveal(chartKey);
    },
    onMarket: () {
      closeAnalyst();
      reveal(marketKey);
    },
  );

  Future<void> path() async {
    final c = widget.controller;
    if (c.selected == null) c.nextPath();
    if (c.selected == null) return;
    c.recordOpenedPath(c.selectedOrdinal!);
    c.closeCheckpoint();
    prepareBrief();
    brief.showPath(c.selectedOrdinal!);
  }

  Future<void> openAttack(AttackEvidence evidence) async {
    prepareBrief();
    brief.showAttack(evidence);
  }

  /// A question for the conversation, prepared and unsent. A draft someone
  /// is already editing is kept; the conversation opens either way.
  void draft(String text) {
    if (analyst.draft.text.trim().isEmpty) analyst.draft.text = text;
    showAnalyst();
  }

  PreferredSizeWidget contextHeader(
    ExplorerBundle b,
    ExplorerController c,
    bool phone,
  ) {
    final label =
        '${b.awayCode} at ${b.homeCode} · ${b.timeLabel}\n${explorerView == 0 ? c.questionLabel : 'Matchup comparison'} · ${b.dateLabel}';
    final style = context.qlText.labelMedium!;
    final painter =
        TextPainter(
          text: TextSpan(text: label, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(
          maxWidth: MediaQuery.sizeOf(context).width - 48 - (phone ? 48 : 132),
        );
    final height = painter.height + 16;
    painter.dispose();
    void switchGame() => scroll.animateTo(
      0,
      duration: context.qlMotion,
      curve: Curves.easeOutCubic,
    );
    return PreferredSize(
      preferredSize: Size.fromHeight(height < 64 ? 64 : height),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
        child: Row(
          children: [
            Expanded(child: Text(label, style: style)),
            if (phone)
              IconButton(
                tooltip: 'Switch game',
                onPressed: switchGame,
                icon: const Icon(Icons.swap_horiz),
              )
            else
              SizedBox(
                width: 132,
                child: TextButton(
                  onPressed: switchGame,
                  child: const Text('Switch game'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget sharedBrief(BuildContext context, Animation<double> animation) {
    final c = widget.controller, b = c.cardIdentity!;
    return GameBriefSheet(
      animation: animation,
      controller: brief,
      // The sheet keeps its own scrim.
      showScrim: true,
      title: switch (brief.mode) {
        GameBriefMode.player => brief.player?.player.name ?? 'Player',
        GameBriefMode.players || GameBriefMode.questions => '${b.awayCode} at ${b.homeCode}',
        GameBriefMode.matchup => brief.matchup?.label ?? 'Matchup',
        GameBriefMode.market => c.questionLabel,
        GameBriefMode.attack =>
          '${brief.attack?.team.name ?? ''} with the ball',
        GameBriefMode.path => 'One possible game',
      },
      focusNode: briefFocus,
      onClose: closeBrief,
      onEdit: editMarket,
      onMarket: showMarket,
      child: brief.mode == GameBriefMode.players
          ? PlayerDirectoryList(
              analyst: analyst,
              brief: brief,
              onSelect: playerDetails,
            )
          : brief.mode == GameBriefMode.player
          ? PlayerBrief(
              key: ValueKey(
                'player:${brief.player!.player.id}:${brief.player!.player.teamCode}',
              ),
              controller: brief.player!,
              market: c.market,
              onPaths: playerPaths,
              onBuild: brief.player?.canBuild != true
                  ? null
                  : () {
                      final p = brief.player;
                      if (p?.event != null) {
                        addToBuild([p!.event!], given: p.buildConditions);
                      }
                    },
              onWhatIf: c.bundle == null ? null : playerWhatIf,
              onAsk: c.bundle == null ? null : () {
                final evidence = brief.player!.evidence;
                closeBrief();
                if (analyst.selectPlayerEvidence(evidence)) showAnalyst();
              },
            )
          : brief.mode == GameBriefMode.market
          ? MarketReadout(
              explorer: c,
              brief: brief,
              onEdit: editMarket,
              onBuild: canBuildCurrentView ? addCurrentViewToBuild : null,
              onPath: selectMarketPath,
              onPlayer: (clause) {
                final people = [
                  ...?analyst.facts?.home.players,
                  ...?analyst.facts?.away.players,
                ];
                final identity =
                    c.market.population?.identities[clause.definition.entity];
                final person =
                    people
                        .where((p) => p.id == clause.definition.entity)
                        .firstOrNull ??
                    (identity is Map
                        ? WorkspacePlayer.fromSimulation(
                            clause.definition.entity,
                            identity,
                          )
                        : null);
                if (person != null) playerDetails(person, offer: clause);
              },
            )
          : brief.mode == GameBriefMode.path
          ? SingleChildScrollView(
              key: const ValueKey('brief-path-scroll'),
              padding: context.qlSpacing.cardPadding,
              // While the sheet is open it follows the path under the
              // pointer on the fan, and returns to the opened path as the
              // pointer leaves or when the hovered path is not loaded.
              child: ValueListenableBuilder<int?>(
                valueListenable: c.hoveredPath,
                builder: (context, hovered, _) {
                  final ordinal = hovered != null && c.pathFor(hovered) != null
                      ? hovered
                      : brief.pathOrdinal!;
                  return PathDetail(
                    bundle: c.bundle!,
                    ordinal: ordinal,
                    path: c.pathFor(ordinal),
                    embedded: true,
                    onClose: closeBrief,
                  );
                },
              ),
            )
          : brief.mode == GameBriefMode.matchup
          ? MatchupBrief(
              evidence: brief.matchup!,
              onAsk: () {
                final evidence = brief.matchup!;
                closeBrief();
                if (analyst.selectMatchup(evidence)) {
                  showAnalyst();
                }
              },
            )
          : AttackBriefPage(
              key: ValueKey('brief:${brief.attack?.team.code}'),
              evidence: brief.attack!,
              question: c.question,
              embedded: true,
              onEvidenceChanged: brief.updateAttack,
              onAsk: c.bundle == null ? null : (evidence) {
                closeBrief();
                if (analyst.selectAttack(evidence)) {
                  showAnalyst();
                }
              },
              onExplore: () {
                closeBrief();
                reveal(chartKey);
              },
            ),
    );
  }

  @override
  Widget build(BuildContext context) => CoordinatedExplorer(
    controller: widget.controller,
    detailOpen: covered,
    child: ListenableBuilder(
      listenable: Listenable.merge([widget.controller, analyst]),
      builder: (context, _) {
        final c = widget.controller, b = c.bundle;
        final presentation = QuantlayPresentation.of(context);
        final phone = presentation.compact || QCompact.of(context);
        final format = QuantlayPageFormat.of(context);
        final buildOpen = research?.open == true;
        final fullBuildEditor =
            buildOpen &&
            (MediaQuery.sizeOf(context).width < 1200 ||
                presentation.shortWindow ||
                MediaQuery.textScalerOf(context).scale(1) > 1.3);
        final buildWidth = buildOpen && !fullBuildEditor ? 420.0 : 0.0;
        final covered =
            expanded || brief.open || playerModalOpen || fullBuildEditor;
        if (covering.value != covered) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) covering.value = covered;
          });
        }
        buildsFocus.traversalEdgeBehavior = fullBuildEditor
            ? TraversalEdgeBehavior.closedLoop
            : TraversalEdgeBehavior.parentScope;
        // The tools float over the page; a raised keyboard takes their place.
        final showTools =
            b != null &&
            !fullBuildEditor &&
            MediaQuery.viewInsetsOf(context).bottom == 0;
        final toolsExtent = showTools ? GameToolsBar.extent(context) : 0.0;
        return Scaffold(
            extendBody: true,
            appBar: PersistentShellScope.contains(context)
                ? null
                : fullBuildEditor
                ? null
                : PreferredSize(
                    // On a phone with no dock the marks take a row of their
                    // own under the toolbar; the bar is as tall as the
                    // header it holds.
                    preferredSize: Size.fromHeight(
                      QCompact.of(context)
                          ? QuantlayHeader.compactExtent(
                              context,
                              MediaQuery.sizeOf(context).width -
                                  2 * QCompact.margin,
                            )
                          : presentation.toolbarHeight +
                                1 +
                                QuantlayHeader.feedExtent(context),
                    ),
                    child: Stack(
                      children: [
                        SafeArea(
                          bottom: false,
                          child: QPageFrame(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                QuantlayHeader(
                                  expanded: false,
                                  selected: 1,
                                  feed: LatestStrip(
                                    bundle: b,
                                    question: c.question,
                                    carousel: true,
                                  ),
                                  animate: widget.animateHeader,
                                  onSelect: (value) {
                                    if (value != 1) {
                                      closeBrief();
                                      closeAnalyst();
                                    }
                                    if (value == 2) {
                                      if (widget.onDestination != null) {
                                        widget.onDestination!(value);
                                      } else {
                                        final whatIf = WhatIfController(
                                          repository: c.repository,
                                        );
                                        unawaited(
                                          what_if_part.loadLibrary().then((_) {
                                            if (!context.mounted) {
                                              whatIf.dispose();
                                              return;
                                            }
                                            Navigator.push<void>(
                                              context,
                                              quantlayRoute<void>(
                                                context,
                                                builder: (_) => what_if_part
                                                    .WhatIfPage(
                                                      controller: whatIf,
                                                    ),
                                              ),
                                            ).whenComplete(whatIf.dispose);
                                          }),
                                        );
                                      }
                                    } else if (value == 1) {
                                      scroll.animateTo(
                                        0,
                                        duration: context.qlMotion,
                                        curve: Curves.easeOutCubic,
                                      );
                                    } else if (widget.onDestination != null) {
                                      widget.onDestination!(value);
                                    } else if (value == 0) {
                                      Navigator.maybePop(context);
                                    } else if (value == 3) {
                                      unawaited(
                                        review_part.loadLibrary().then((_) {
                                          if (!context.mounted) return;
                                          Navigator.push<void>(
                                            context,
                                            quantlayRoute<void>(
                                              context,
                                              builder: (_) =>
                                                  review_part.ReviewPage(
                                                    repository:
                                                        ReviewRepository(
                                                          explorer:
                                                              c.repository,
                                                        ),
                                                    initialGameId:
                                                        b?.member.gameId,
                                                  ),
                                            ),
                                          );
                                        }),
                                      );
                                    } else if (value == 4) {
                                      final guild = GuildController();
                                      unawaited(
                                        guild_part.loadLibrary().then((_) {
                                          if (!context.mounted) {
                                            guild.dispose();
                                            return;
                                          }
                                          Navigator.push<void>(
                                            context,
                                            quantlayRoute<void>(
                                              context,
                                              builder: (_) => guild_part
                                                  .GuildPage(controller: guild),
                                            ),
                                          ).whenComplete(guild.dispose);
                                        }),
                                      );
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                        // An open conversation dims the header with the page:
                        // one wash, edge to edge, the same the player sheet lays
                        // over the screen. It never takes a pointer, so the
                        // navigation stays available under it.
                        if (b != null)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: AnimatedOpacity(
                                duration: context.qlMotion,
                                curve: Curves.easeOutCubic,
                                opacity: expanded ? 1 : 0,
                                child: ColoredBox(
                                  key: const ValueKey('chat-scrim-header'),
                                  color: context.qlChat.scrim,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
            body: LayoutBuilder(
              builder: (context, viewport) => Stack(
                key: bodyKey,
                children: [
                  AnimatedPositioned(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : QuantlayMotion.enterDuration,
                    curve: QuantlayMotion.standardCurve,
                    top: 0,
                    bottom: 0,
                    right: 0,
                    left: buildWidth,
                    child: ExcludeFocus(
                      excluding: fullBuildEditor,
                      child: ExcludeSemantics(
                        excluding: fullBuildEditor,
                        child: Column(
                          children: [
                            if (!PersistentShellScope.contains(context) &&
                                !fullBuildEditor &&
                                (!phone || !presentation.shortWindow))
                              gamesBand(),
                            Expanded(
                              child: LayoutBuilder(
                                builder: (context, viewport) => QViewportBudget(
                                  height:
                                      viewport.maxHeight -
                                      QuantlayScrollTheme.of(context).extent(
                                        QScrollKind.page,
                                        compact: context.qlSpacing.compact,
                                      ) -
                                      (showTools
                                          ? GameToolsBar.visibleExtent(context)
                                          : 0) -
                                      context.qlSpacing.vertical(QSpace.roomy),
                                  child: Listener(
                                    onPointerSignal: outsideWheel,
                                    child: NotificationListener<ScrollNotification>(
                                      key: scrollViewportKey,
                                      onNotification: gameScrolled,
                                      child: SafeArea(
                                        // On the phone the page runs under
                                        // the floating dock to the screen's
                                        // foot; its tail keeps the inset.
                                        bottom: !QCompact.of(context),
                                        child: QPinInset(
                                          // The shell lays the collapsed title over the page once it has
                                          // scrolled; card headings pin beneath it, and on a phone beneath
                                          // the game strip under it too, one line whether it shows or not.
                                          inset:
                                              QCompactCollapsedTitle.height +
                                              (QCompact.of(context)
                                                  ? CompactGameSceneBand.condensedExtent(context)
                                                  : 0),
                                          child: QCompactScrollViewport(
                                            child: CustomScrollView(
                                              key: const ValueKey(
                                                'workspace-scroll',
                                              ),
                                              controller: scroll,
                                              slivers: [
                                                if (!fullBuildEditor &&
                                                    QCompact.of(context))
                                                  SliverToBoxAdapter(
                                                    child: QPageFrame(
                                                      child: Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .stretch,
                                                        children: [
                                                          QCompactPageHeader(
                                                            title: 'Games',
                                                            eyebrow:
                                                                gamesEyebrow,
                                                            onHelp:
                                                                openGuideSheet,
                                                            // In the masthead's own score role; the
                                                            // collapsed bar keeps its smaller one.
                                                            below: QGameResultLine.maybe(
                                                              context,
                                                              c.cardIdentity,
                                                            ),
                                                          ),
                                                          QCompactSceneHero(
                                                            scene:
                                                                CompactGameScene(
                                                                  key: sceneKey,
                                                                  controller: c,
                                                                ),
                                                            // Every saved game, in the words the
                                                            // week's hero gives it at every width.
                                                            headline: PopulationWords.everyWay,
                                                            number: b != null
                                                                ? grouped(
                                                                    b.populationCount,
                                                                  )
                                                                : c.partialSummary ==
                                                                      null
                                                                ? null
                                                                : grouped(
                                                                    c.partialSummary!.populationCount,
                                                                  ),
                                                            meta: b != null
                                                                ? PopulationWords.savedRun(b.member.digest)
                                                                : c.partialSummary ==
                                                                      null
                                                                ? null
                                                                : PopulationWords.savedRun(c.partialSummary!.digest),
                                                            // Until the saved games arrive their row is
                                                            // the still line, never a dash.
                                                            pending: LoadingLine(
                                                              label: 'saved games',
                                                              style: QCompact.number(context),
                                                            ),
                                                            // The hero's action opens every question, as
                                                            // the table's own View all does, once there is
                                                            // a question to open.
                                                            action: MarketWords.viewAllQuestions,
                                                            onPressed: gameMarketSheetReady(c)
                                                                ? () => showGameMarketSheet(
                                                                    context,
                                                                    controller: c,
                                                                    onPlayer:
                                                                        openPlayerEntity,
                                                                  )
                                                                : null,
                                                          ),
                                                          const SizedBox(
                                                            height: QCompact
                                                                .blockGap,
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                if (!fullBuildEditor &&
                                                    !QCompact.of(context))
                                                  SliverToBoxAdapter(
                                                    // The same gap above the
                                                    // masthead as every page's.
                                                    child: QPageFrame(
                                                      top: context.qlSpacing
                                                          .vertical(QSpace.base),
                                                      child: QPageMasthead(
                                                        key: const ValueKey(
                                                          'game-masthead',
                                                        ),
                                                        title: 'Games',
                                                        eyebrow: gamesEyebrow,
                                                        // The game's own
                                                        // result, settled per
                                                        // game, never by week.
                                                        controls:
                                                            QGameResultLine.maybe(
                                                              context,
                                                              c.cardIdentity,
                                                            ),
                                                      ),
                                                    ),
                                                  ),
                                                SliverPadding(
                                                  // The page ends clear of the floating tools rather
                                                  // than at them.
                                                  padding: EdgeInsets.fromLTRB(
                                                    0,
                                                    0,
                                                    0,
                                                    QCompact.of(context)
                                                        ? 0
                                                        : context.qlSpacing
                                                                  .vertical(
                                                                    QSpace
                                                                        .roomy,
                                                                  ) +
                                                              toolsExtent +
                                                              (phone ? 80 : 0),
                                                  ),
                                                  sliver: QSliverViewportBudget(
                                                    leadingExtent:
                                                        GameContextHeader.openingExtent(
                                                          context,
                                                          viewport.maxWidth -
                                                              2 * format.inset,
                                                        ),
                                                    child: Center(
                                                      child: QPageFrame(
                                                        child: Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    _Blocks(
                                                          gap: QSpace.base,
                                                          children: [
                                                            // The game arrives once, whole: its loading card keeps
                                                            // the slot, with the scene header on desktop, until the
                                                            // saved game has landed and the page holds still, then
                                                            // fades out over it.
                                                            QArrivalGate(
                                                              identity:
                                                                  'game-page:${c.requestedGameId}',
                                                              // A partial game never becomes a full saved bundle: it arrives
                                                              // with its summary and draws what that holds.
                                                              ready:
                                                                  b != null ||
                                                                  c.partialSummary !=
                                                                      null,
                                                              placeholder:
                                                                  QCompact.of(
                                                                    context,
                                                                  )
                                                                  ? _GamesShell(
                                                                      controller:
                                                                          c,
                                                                    )
                                                                  : GameContextHeader(
                                                                      controller:
                                                                          c,
                                                                      child: _GamesShell(
                                                                        controller:
                                                                            c,
                                                                      ),
                                                                    ),
                                                              child: b == null
                                                                  ? (c.partialSummary ==
                                                                            null
                                                                        ? const SizedBox.shrink()
                                                                        : (QCompact.of(context)
      ? _GamesShell(controller: c, partial: true, analyst: analyst, onAttack: openAttack, onPlayer: playerDetails, onAllPlayers: allPlayers, onAsk: draft)
      : GameContextHeader(
          controller: c,
          child: _GamesShell(controller: c, partial: true, analyst: analyst, onAttack: openAttack, onPlayer: playerDetails, onAllPlayers: allPlayers, onAsk: draft),
        )))
                                                                  : LayoutBuilder(
                                                                      builder: (context, constraints) {
                                                                        final wide = format.hasSidebar(
                                                                          constraints
                                                                              .maxWidth,
                                                                        );
                                                                        final chartHelp = QWrap(
                                                                          crossAxisAlignment:
                                                                              WrapCrossAlignment.center,
                                                                          gap: QSpace
                                                                              .tight,
                                                                          lineGap:
                                                                              QSpace.hair,
                                                                          children: [
                                                                            IconButton(
                                                                              tooltip: 'Snapshot details',
                                                                              icon: const Icon(
                                                                                Icons.receipt_long_outlined,
                                                                              ),
                                                                              onPressed: () => showSnapshotInfo(
                                                                                context,
                                                                                b,
                                                                              ),
                                                                            ),
                                                                          ],
                                                                        );
                                                                        final chart = KeyedSubtree(
                                                                          key:
                                                                              chartKey,
                                                                          child: ValueListenableBuilder<WeekPageState?>(
                                                                            valueListenable: weekStateOverride,
                                                                            builder: (context, state, _) {
                                                                              final live = liveGameReadForState(c.cardIdentity, ExplorerQuestion.homeBySeven, state, QuantlayLiveScope.maybeOf(context));
                                                                              // From 820 to 1100, and wherever a phone's memory shares the
                                                                              // screen, the fan waits behind the time-question mark as on a
                                                                              // phone: the density leads with its line dragged, the questions
                                                                              // follow in one column. Layout asks the width; the fan asks both.
                                                                              if (!QCompact.of(context) && !QDevice.fanInline(context)) {
                                                                                return QColumn(
                                                                                  key: const ValueKey('game-stacked-hero'),
                                                                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                                                                  gap: QSpace.roomy,
                                                                                  children: [
                                                                                    CompactDensityCard(
                                                                                      controller: c,
                                                                                      // It continues the scene header above it.
                                                                                      joinsScene: true,
                                                                                      live: liveGameReadForState(c.cardIdentity, c.question, state, QuantlayLiveScope.maybeOf(context)),
                                                                                      onMarketRow: (r) => showGameMarketSheet(context, controller: c, initial: r, onPlayer: openPlayerEntity),
                                                                                    ),
                                                                                    KeyedSubtree(
                                                                                      key: marketKey,
                                                                                      child: QChartCard(
                                                                                        key: const ValueKey('game-stacked-markets'),
                                                                                        child: GameMarketCarousel(controller: c, height: 480 * MediaQuery.textScalerOf(context).scale(1)),
                                                                                      ),
                                                                                    ),
                                                                                  ],
                                                                                );
                                                                              }
                                                                              return QChartCard(
                                                                              key: const ValueKey(
                                                                                'game-explorer-hero',
                                                                              ),
                                                                              joinsScene: !QCompact.of(
                                                                                context,
                                                                              ),
                                                                              // Compact shares the theme's card padding with the rows beneath.
                                                                              contentPadding: null,
                                                                              fitViewport: !phone,
                                                                              footer: chartHelp,
                                                                              child: GameOutcomeExplorer(
                                                                                controller: c,
                                                                                liveRead: live,
                                                                                onAsk: askGame,
                                                                                marketAnchor: (market) => KeyedSubtree(key: marketKey, child: market),
                                                                                onOpenPath: path,
                                                                                showAnswer: !phone,
                                                                                active: !covered && !(phone && expanded),
                                                                                fanOnly: QCompact.of(context),
                                                                              ),
                                                                            );
                                                                            },
                                                                          ),
                                                                        );
                                                                        final filters = MarketFilterControls(
                                                                          key:
                                                                              filtersKey,
                                                                          explorer:
                                                                              c,
                                                                          onResults:
                                                                              showMarket,
                                                                          onBuild:
                                                                              canBuildCurrentView
                                                                              ? addCurrentViewToBuild
                                                                              : null,
                                                                          onContentChanged: () => setState(
                                                                            () {},
                                                                          ),
                                                                        );
                                                                        final details = KeyedSubtree(
                                                                          key:
                                                                              phone
                                                                              ? null
                                                                              : questionPanelKey,
                                                                          child: QChartCard(
                                                                            joinsScene:
                                                                                true,
                                                                            child:
                                                                                filters,
                                                                          ),
                                                                        );
                                                                        // Market & model in the finding's place: the question on
                                                                        // screen priced against the book, its curve in place; on
                                                                        // desktop it also carries the question's own controls.
                                                                        void
                                                                        askWhy(
                                                                          String
                                                                          draft,
                                                                        ) {
                                                                          analyst.insertSuggestion(
                                                                            draft,
                                                                          );
                                                                          showAnalyst();
                                                                        }

                                                                        // The theme's layered card: the label and the question's
                                                                        // verbs on the band, the instrument on a paper inset.
                                                                        final findingColumn =
                                                                            phone
                                                                            ? WorkspacePanel(
                                                                                key: const ValueKey(
                                                                                  'market-model-panel',
                                                                                ),
                                                                                titleGap: QSpace.snug,
                                                                                title: Text(
                                                                                  'MARKET & MODEL',
                                                                                  style: context.qlType.kicker,
                                                                                ),
                                                                                child: MarketCurvePanel(controller: c, onAsk: askWhy, heading: false),
                                                                              )
                                                                            // The question's controls frame the card: the
                                                                            // three verbs as a pill on the band beside the
                                                                            // heading, which pins; the editor sits under the
                                                                            // number they change.
                                                                            : MarketFilterControls(
                                                                              key: filtersKey,
                                                                              explorer: c,
                                                                              onResults: showMarket,
                                                                              onBuild: canBuildCurrentView ? addCurrentViewToBuild : null,
                                                                              onContentChanged: () => setState(() {}),
                                                                              pill: true,
                                                                              frame: (context, actions, editor) => WorkspacePanel(
                                                                                key: const ValueKey(
                                                                                  'market-model-panel',
                                                                                ),
                                                                                titleGap: QSpace.snug,
                                                                                title: Row(
                                                                                  children: [
                                                                                    Expanded(child: Text('MARKET & MODEL', style: context.qlType.kicker)),
                                                                                    KeyedSubtree(key: questionPanelKey, child: actions),
                                                                                  ],
                                                                                ),
                                                                                child: MarketCurvePanel(controller: c, onAsk: askWhy, editor: editor, heading: false),
                                                                              ),
                                                                            );
                                                                        final players = PlayersPanel(
                                                                          key: ValueKey(
                                                                            'players:${b.snapshotKey}',
                                                                          ),
                                                                          analyst:
                                                                              analyst,
                                                                          onContentChanged: () => setState(
                                                                            () {},
                                                                          ),
                                                                          onSelect:
                                                                              playerDetails,
                                                                          onAllPlayers:
                                                                              allPlayers,
                                                                        );
                                                                        // Beneath the market card at the desktop's full width: the
                                                                        // phone's players, their rows taking the rest of the column.
                                                                        final columnPlayers = PlayersPanel(
                                                                          key: ValueKey('players:${b.snapshotKey}'),
                                                                          analyst: analyst,
                                                                          vertical: true,
                                                                          onContentChanged: () => setState(() {}),
                                                                          onSelect: playerDetails,
                                                                          onAllPlayers: allPlayers,
                                                                        );
                                                                        final attack = AttackMatchupPanel(
                                                                          key: ValueKey(
                                                                            'workspace-attack:${b.snapshotKey}',
                                                                          ),
                                                                          facts:
                                                                              analyst.facts,
                                                                          controller:
                                                                              c,
                                                                          onExplore:
                                                                              openAttack,
                                                                        );
                                                                        if (QCompact.of(
                                                                          context,
                                                                        )) {
                                                                          // No accordion. Down the argument: the scene, then the density,
                                                                          // full width. On a phone the density is the chart and the shape the
                                                                          // fan ends in, so it stands in for both; the fan opens from its time
                                                                          // rows, full screen, and nothing of it is built before one is asked.
                                                                          // Across the peers: the attack block pages by team. Into the long
                                                                          // lists: three markets and three players shown, the rest behind a
                                                                          // counted sheet. Venue and weather details live in the scene sheet.
                                                                          final density = KeyedSubtree(
                                                                            key: chartKey,
                                                                            child: ValueListenableBuilder<WeekPageState?>(
                                                                              valueListenable: weekStateOverride,
                                                                              builder: (context, state, _) {
                                                                                return CompactDensityCard(
                                                                                  controller: c,
                                                                                  live: liveGameReadForState(
                                                                                    b,
                                                                                    c.question,
                                                                                    state,
                                                                                    QuantlayLiveScope.maybeOf(context),
                                                                                  ),
                                                                                  onMarketRow: (r) => showGameMarketSheet(
                                                                                    context,
                                                                                    controller: c,
                                                                                    initial: r,
                                                                                    onPlayer: openPlayerEntity,
                                                                                  ),
                                                                                );
                                                                              },
                                                                            ),
                                                                          );
                                                                          return _Blocks(
                                                                            gap: QSpace.roomy,
                                                                            index: _GamesShell.sections,
                                                                            children: [
                                                                              Stack(
                                                                                children: [
                                                                                  density,
                                                                                  // Kept built offstage, never animating there.
                                                                                  Offstage(child: TickerMode(enabled: false, child: details)),
                                                                                ],
                                                                              ),
                                                                              // Market & model, in the finding's place: the question on
                                                                              // screen priced, the curve behind a tap.
                                                                              MarketModelCard(
                                                                                controller: c,
                                                                                onAsk: (draft) {
                                                                                  analyst.insertSuggestion(draft);
                                                                                  showAnalyst();
                                                                                },
                                                                              ),
                                                                              // The players, before the attack's evidence.
                                                                              QCompactLeaf(
                                                                                child: Material(
                                                                                  key: const ValueKey(
                                                                                    'compact-players-block',
                                                                                  ),
                                                                                  color: QuantlaySurfaces.of(context).sheet,
                                                                                  child: Padding(
                                                                                    padding: const EdgeInsets.symmetric(vertical: QCompact.gap),
                                                                                    child: players,
                                                                                  ),
                                                                                ),
                                                                              ),
                                                                              attack,
                                                                              KeyedSubtree(
                                                                                key: marketKey,
                                                                                child: GameMarketPreview(
                                                                                  controller: c,
                                                                                  onAll: () => showGameMarketSheet(context, controller: c, onPlayer: openPlayerEntity),
                                                                                  onRow: (r) => showGameMarketSheet(context, controller: c, initial: r, onPlayer: openPlayerEntity),
                                                                                ),
                                                                              ),
                                                                              // Since this forecast was saved: its own card, closing the page.
                                                                              KeyedSubtree(
                                                                                key: const ValueKey(
                                                                                  'compact-updates-block',
                                                                                ),
                                                                                child: GameSupportRow(
                                                                                  bundle: b,
                                                                                  onMarket: showMarket,
                                                                                  sampleWhenEmpty: kDebugMode,
                                                                                  wide: false,
                                                                                  onDraft: draft,
                                                                                  onInputs: () => showSnapshotInfo(context, b),
                                                                                ),
                                                                              ),
                                                                            ],
                                                                          );
                                                                        }
                                                                        // Side by side at the desktop's full width: the market card,
                                                                        // the players beneath it, beside the attack card. Narrower,
                                                                        // the blocks stack and the players join the updates.
                                                                        bool sideBySide(BoxConstraints bounds) =>
                                                                            QPageWidth.of(context) == QPageWidth.desktop &&
                                                                            bounds.maxWidth / MediaQuery.textScalerOf(context).scale(1) >=
                                                                                1000;
                                                                        final body = _Blocks(
                                                                          gap: QSpace.roomy,
                                                                          // The edge index, at every width: the blocks after the
                                                                          // count name their own sections.
                                                                          index: const ['The count', null, null],
                                                                          children: [
                                                                            Stack(
                                                                              children: [
                                                                                chart,
                                                                                if (phone) Offstage(child: TickerMode(enabled: false, child: details)),
                                                                              ],
                                                                            ),
                                                                            LayoutBuilder(
                                                                              builder: (context, bounds) {
                                                                                if (!sideBySide(bounds)) {
                                                                                  return _Blocks(
                                                                                    gap: QSpace.roomy,
                                                                                    index: const [
                                                                                      'Market & model',
                                                                                      'How the points arrive',
                                                                                    ],
                                                                                    children: [findingColumn, attack],
                                                                                  );
                                                                                }
                                                                                return QIndexedSection(
                                                                                  label: 'Market & model · Players · How the points arrive',
                                                                                  child: AlignedWorkspaceRow(
                                                                                    key: const ValueKey('finding-attack-row'),
                                                                                    spans: const [5, 7],
                                                                                    gap: 24,
                                                                                    children: [
                                                                                      // The market card keeps its own height; the
                                                                                      // players beneath it take the rest of the
                                                                                      // column, down to the attack card's ground.
                                                                                      FillColumn(
                                                                                        key: const ValueKey('finding-players-column'),
                                                                                        grow: 1,
                                                                                        gap: 24,
                                                                                        children: [findingColumn, columnPlayers],
                                                                                      ),
                                                                                      attack,
                                                                                    ],
                                                                                  ),
                                                                                );
                                                                              },
                                                                            ),
                                                                            LayoutBuilder(
                                                                              builder: (context, bounds) {
                                                                                final side = sideBySide(bounds);
                                                                                return QIndexedSection(
                                                                                  label: side
                                                                                      ? 'Since this forecast was saved'
                                                                                      : 'Players & updates',
                                                                                  child: GameSupportRow(
                                                                                    bundle: b,
                                                                                    onMarket: showMarket,
                                                                                    sampleWhenEmpty: kDebugMode,
                                                                                    wide: wide,
                                                                                    onDraft: draft,
                                                                                    onInputs: () => showSnapshotInfo(context, b),
                                                                                    primaryContent: side ? const [] : [players],
                                                                                    secondaryContent: [
                                                                                      GameMarketRail(controller: c),
                                                                                    ],
                                                                                  ),
                                                                                );
                                                                              },
                                                                            ),
                                                                          ],
                                                                        );
                                                                        // The scene header's section is the whole game: it compacts on the
                                                                        // way in and stays pinned beneath the title bar until the content ends.
                                                                        return QCompact.of(
                                                                              context,
                                                                            )
                                                                            ? body
                                                                            : GameContextHeader(
                                                                                controller: c,
                                                                                child: body,
                                                                              );
                                                                      },
                                                                    ),
                                                            ),
                                                          ],
                                                        ),
    // The same foot as every other page, after the blocks' own rhythm.
    const QuantlayFooter(),
  ],
),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                // What the floating dock
                                                // covers at the end.
                                                SliverToBoxAdapter(
                                                  child: SizedBox(
                                                    height:
                                                        QCompactScrollViewport.tail(
                                                          context,
                                                        ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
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
                  // Once the scene band has gone under the title, the game's
                  // place, kickoff and conditions pin beneath it, as the
                  // desktop header does. Under the title in paint order, so
                  // it slides out from beneath it.
                  if (QCompact.of(context) && !fullBuildEditor)
                    Positioned(
                      top: QCompactCollapsedTitle.height,
                      left: buildWidth,
                      right: 0,
                      child: ValueListenableBuilder<bool>(
                        valueListenable: sceneAway,
                        builder: (context, away, _) => CompactGameStrip(
                          controller: c,
                          visible: away,
                        ),
                      ),
                    ),
                  // The title collapses into the bar beneath the chrome on
                  // every size, as every page's title does.
                  if (!fullBuildEditor)
                    Positioned(
                      top: 0,
                      left: buildWidth,
                      right: 0,
                      child: ValueListenableBuilder<bool>(
                        valueListenable: titleCollapsed,
                        builder: (context, collapsed, _) =>
                            QCompactCollapsedTitle(
                              key: const ValueKey('compact-title-collapse'),
                              title: 'Games',
                              visible: collapsed,
                              onHelp: openGuideSheet,
                              // The game's result stays with the title as it
                              // collapses, at the bar's own size.
                              trailing: QGameResultLine.maybe(
                                context,
                                c.cardIdentity,
                                style: context.qlType.data,
                              ),
                            ),
                      ),
                    ),
                  // The open section's header condenses and pins beneath
                  // the chrome while its body is in view.
                  if (QCompact.of(context) && !fullBuildEditor)
                    ValueListenableBuilder<bool>(
                      valueListenable: titleCollapsed,
                      builder: (context, collapsed, _) =>
                          QCompactPinnedSectionHeader(
                            sections: sections,
                            controller: scroll,
                            left: buildWidth,
                            top: collapsed ? QCompactCollapsedTitle.height : 0,
                          ),
                    ),
                  if (c.cardIdentity != null)
                    Positioned.fill(
                      key: const ValueKey('retained-game-conversation'),
                      child: Offstage(
                        offstage:
                            fullBuildEditor || brief.open || playerModalOpen,
                        child: TickerMode(enabled: !(fullBuildEditor || brief.open || playerModalOpen), child: GameChatSheet(
                          open: expanded,
                          leading:
                              phone &&
                                  (!QCompact.of(context) || c.hasFilter) &&
                                  QuestionPanelAnswer(c).ready
                              ? KeyedSubtree(
                                  key: questionPanelKey,
                                  child: MobileQuestionAction(
                                    controller: c,
                                    onView: showMarket,
                                    onFilters: editMarket,
                                  ),
                                )
                              : null,
                          scope: [
                            if (analyst.selectedPlayer case final player?)
                              player.name,
                            '${c.cardIdentity!.awayCode} at ${c.cardIdentity!.homeCode}',
                          ].join(' · '),
                          busy: analyst.loading,
                          hasAnswer:
                              analyst.thread.isNotEmpty ||
                              analyst.answer != null ||
                              analyst.error != null,
                          trace: analyst.answer?.conclusion,
                          inputFocus: focus,
                          onOpen: showAnalyst,
                          onClose: closeAnalyst,
                          onNew: analyst.loading
                              ? null
                              : analyst.newConversation,
                          onBuilds: showBuilds,
                          onSaved: history,
                          onTrace: () {
                            showAnalyst();
                            if (analyst.answer case final answer?) {
                              analystKey.currentState?.revealAnswer(answer);
                            }
                          },
                          builder: (context, fullHeight, onResize) =>
                              analystPanel(fullHeight, onResize),
                        ),
                      )),
                    ),
                  if (b != null && research != null)
                    Positioned(
                      top: 0,
                      bottom: 0,
                      left: 0,
                      width: fullBuildEditor ? viewport.maxWidth : 420,
                      child: BuildSheetTransition(
                        open: buildOpen,
                        child: FocusScope(
                          node: buildsFocus,
                          child: ResearchBuildSheet(
                            key: const ValueKey('research-build-sheet'),
                            controller: research!,
                            current: b,
                            market: c.market,
                            fullScreen: fullBuildEditor,
                            onClose: closeBuilds,
                            onAsk: askBuild,
                            onReadout: buildReadout,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
      },
    ),
  );
}

/// A panel this game cannot fill: its name and the one reason, in the
/// panel's own frame and height, so the page keeps its layout. It reads the
/// complete saved forecast, not paths, so this is a resolved absence rather
/// than something converging: it neither shimmers nor offers a retry, and it
/// points to what the saved summary does support, shown in full above.
class _UnavailablePanel extends StatelessWidget {
  const _UnavailablePanel({required this.label, required this.height});
  final String label;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    key: ValueKey('unavailable:$label'),
    height: height,
    width: double.infinity,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(QuantlaySurfaces.cardRadius),
      child: ColoredBox(
        color: QuantlayRegisterTheme.of(context).paper,
        child: Padding(
          padding: context.qlSpacing.cardPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Text(label.toUpperCase(), style: context.qlType.kicker),
              Text(
                'This reads the game\'s complete saved forecast, which is not '
                'published for this game. Everything its saved summary '
                'supports is shown in full above.',
                style: context.qlType.body,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The Games page while its saved game arrives: the same blocks, in the same
/// frames, as the page that fills in over it. The scene header and the chart
/// card, then the market panel and the players beneath it beside the attack
/// sample (or stacked below the sidebar width, the players with the support
/// row).
class _GamesShell extends StatelessWidget {
  /// The phone's Games blocks as its edge index names them, in page order.
  static const sections = <String?>[
    'The count',
    'Market & model',
    'Players',
    'How the points arrive',
    MarketWords.title,
    'Since this forecast was saved',
  ];

  const _GamesShell({required this.controller, this.partial = false,
    this.analyst, this.onAttack, this.onPlayer, this.onAllPlayers, this.onAsk});
  final ExplorerController controller;
  final WorkspaceAnalyst? analyst;
  final ValueChanged<AttackEvidence>? onAttack;
  final ValueChanged<WorkspacePlayer>? onPlayer;
  final VoidCallback? onAllPlayers;
  final ValueChanged<String>? onAsk;

  /// The game is published only as a saved summary: the same frames,
  /// resolved rather than waiting. The chart card draws the summary's fan
  /// and question controls; each panel that reads the complete saved
  /// forecast says so in its own place, at full strength, nothing moving.
  final bool partial;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<WeekPageState?>(
    valueListenable: weekStateOverride,
    builder: (context, state, _) => LayoutBuilder(
      builder: (context, bounds) {
        final compact = QCompact.of(context);
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final wide = !compact && bounds.maxWidth / scale >= 1000;
        Widget panel(String label, double height, SkeletonLayout layout) =>
            partial
            ? _UnavailablePanel(label: label, height: height)
            : LoadingSurface(
                label: label,
                height: height,
                layout: layout,
                animate: false,
                waitingForRequest: true,
              );
        // A sealed summary carries every final score the run resolved, so
        // its curve draws from them: the count at each threshold, never an
        // absence in the chart's place.
        final summary =
            partial && controller.partialSummary?.finalScoreMass != null;
        final market = !summary
            ? panel('Market and model', compact ? 420 : 560, SkeletonLayout.curve)
            // The heading treatment every card has, as on a full forecast:
            // the kicker on the band, pinning while the card is read.
            : compact
            ? WorkspacePanel(
                key: const ValueKey('market-model-panel'),
                titleGap: QSpace.snug,
                title: Text('MARKET & MODEL', style: context.qlType.kicker),
                child: SummaryCurvePanel(controller: controller, compact: true, onAsk: onAsk),
              )
            : WorkspacePanel(
                key: const ValueKey('market-model-panel'),
                titleGap: QSpace.snug,
                title: Text('MARKET & MODEL', style: context.qlType.kicker),
                child: QSurface(
                  role: QSurfaceRole.sheet,
                  padding: context.qlSpacing.sheetPadding,
                  child: SummaryCurvePanel(controller: controller, onAsk: onAsk),
                ),
              );
        final attack = partial && analyst?.facts != null && onAttack != null
            ? AttackMatchupPanel(
                key: ValueKey('workspace-attack:${controller.cardIdentity?.snapshotKey}'),
                facts: analyst!.facts, controller: controller, onExplore: onAttack!,
              )
            // Its facts are on their way: in flight, not absent.
            : partial && analyst != null
            ? LoadingSurface(
                label: 'Attack sample',
                height: compact ? 260 : 560,
                layout: SkeletonLayout.chart,
              )
            : panel(
          'Attack sample',
          compact ? 260 : 560,
          SkeletonLayout.chart,
        );
        final players = partial && analyst?.facts != null && onPlayer != null
            ? PlayersPanel(
                key: ValueKey('players:${controller.cardIdentity?.snapshotKey}'),
                analyst: analyst!, onSelect: onPlayer!, onAllPlayers: onAllPlayers,
                vertical: wide,
              )
            : partial && analyst != null
            ? LoadingSurface(
                label: 'Players',
                height: compact ? 300 : 320,
                layout: SkeletonLayout.players,
              )
            : panel(
          'Players',
          compact ? 300 : 320,
          SkeletonLayout.players,
        );
        // A sealed summary's updates are the same stream every game has:
        // the reports about its teams since it was sealed, never an absence.
        final updates = partial && controller.partialSummary != null
            ? ForecastUpdatesStream(
                bundle: controller.partialSummary!,
                sinceSave: true,
                onDraft: onAsk ?? (_) {},
                onInputs: null,
              )
            : panel('Since this forecast was saved', 120, SkeletonLayout.rows);
        // The state determines the page: a game that is on shows the live
        // read where the chart card would be, so the shell shows it too.
        final feed = QuantlayLiveScope.maybeOf(context);
        final id = controller.requestedGameId;
        final read = partial
            ? liveGameReadForState(controller.cardIdentity, ExplorerQuestion.homeBySeven, state, feed)
            : null;
        final score = feed == null || feed.preview
            ? null
            : feed.scores.where((s) => s.gameId == id).firstOrNull;
        final live = !partial && (state == WeekPageState.inPlay ||
            (state == null && score != null && feed!.scoreIsLive(score)));
        return _Blocks(
          gap: QSpace.roomy,
          index: compact
              ? _GamesShell.sections
              : [
                  'The count',
                  if (wide)
                    'Market & model · Players · How the points arrive'
                  else ...[
                    'Market & model',
                    'How the points arrive',
                  ],
                  if (wide)
                    'Since this forecast was saved'
                  else if (partial)
                    'Players & updates'
                  else ...[
                    'Since this forecast was saved',
                    'Players',
                  ],
                ],
          children: [
            // A phone draws a sealed summary's density, not a fan: its saved
            // shares and its shape come from the summary's final scores.
            if (partial && (compact || !QDevice.fanInline(context)))
              CompactDensityCard(
                controller: controller,
                live: read,
                // Beneath the desktop shell's scene header it continues it.
                joinsScene: !compact,
              )
            else if (partial)
              QChartCard(
                key: const ValueKey('game-explorer-hero'),
                joinsScene: !compact,
                fitViewport: !compact,
                child: GameOutcomeExplorer(
                  controller: controller,
                  liveRead: read,
                  onOpenPath: () {},
                ),
              )
            else if (live && !compact)
              QSurface(
                role: QSurfaceRole.band,
                padding: EdgeInsets.zero,
                child: panel('Live read', compact ? 640 : 720, SkeletonLayout.live),
              )
            else if (compact)
              // The phone's chart is the density card; it arrives into
              // its own frame.
              CompactDensityCard.placeholder(context, controller)
            else
              ExplorerLoadState(controller: controller),
            if (compact) ...[
              market,
              players,
              attack,
              if (partial)
                GameMarketPreview(
                  controller: controller,
                  onAll: () => showGameMarketSheet(context, controller: controller),
                  onRow: (r) => showGameMarketSheet(context, controller: controller, initial: r),
                )
              else
                // The questions' own place, by the name the block and the
                // desktop card carry.
                panel(MarketWords.title, 200, SkeletonLayout.rows),
              updates,
            ] else ...[
              if (wide)
                AlignedWorkspaceRow(
                  spans: const [5, 7],
                  gap: 24,
                  children: [
                    // The market card keeps its height; the players take
                    // the rest of the column, as on the page it becomes.
                    FillColumn(grow: 1, gap: 24, children: [market, players]),
                    attack,
                  ],
                )
              else ...[
                market,
                attack,
              ],
              if (partial)
                GameSupportColumns(
                  wide: wide,
                  primaryContent: [if (!wide) players],
                  secondaryContent: [GameMarketRail(controller: controller)],
                  stream: updates,
                )
              else ...[updates, if (!wide) players],
            ],
          ],
        );
      },
    ),
  );
}
