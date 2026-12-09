import 'features/picks/picks.dart';
import 'features/picks/picks_tracker.dart';
import 'features/week/week_page.dart';
import 'features/reading/past_games.dart' show showPastGames;
import 'features/reading/finder_props.dart';
import 'features/reading/game_reading.dart';
import 'layout/compact_layout.dart';
import 'features/model/model_page.dart' deferred as model_part;
import 'features/calculations/forecast_calculator.dart'
    show compactMemoryBudget;
import 'features/published_week/published_week.dart';


import 'features/guild/guild_reading_pages.dart' deferred as guild_reading_part;
import 'features/navigation/section_router.dart';
import 'features/landing/home_page.dart';
import 'features/loading/arrival_gate.dart';
import 'features/loading/deferred_part.dart';
import 'page_model.dart';
import 'features/loading/loading_surface.dart';
import 'features/explorer/inner_games_bar.dart';
import 'layout/page_format.dart';
import 'layout/spacing.dart';
import 'features/workspace/workspace_chat_dock.dart';
import 'features/chat/desk_link.dart';
import 'features/workspace/analyst_controller.dart';
import 'widgets/conversation_dock.dart';
import 'layout/adaptation.dart';
import 'dev/matchup_shape_preview.dart';
import 'dev/matchup_rail_preview.dart';
import 'dev/pigment_game_preview.dart';
import 'backend/backend_record.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Priority, SchedulerBinding;

import 'data.dart';
import 'features/game/game_reference.dart';
import 'features/explorer/explorer_bundle.dart';
import 'features/explorer/explorer_controller.dart';
import 'features/explorer/explorer_repository.dart';
import 'features/reading/game_page.dart' deferred as game_part;
import 'dev/visual_system.dart';
import 'dev/live_feed_preview.dart';
import 'dev/account_preview.dart';
// Deferred: the preview draws the game page's own parts, which load with
// the Games part and never with the shell.
import 'dev/live_game_preview.dart' deferred as live_game_preview;
import 'features/account/sign_in_page.dart' deferred as sign_in_part;
import 'features/account/account_page.dart' deferred as account_part;
import 'model/masthead_motion.dart';
import 'theme.dart';
import 'widgets/common.dart';
import 'widgets/scene_sky.dart' show PageBandNotifier, QPageBand, QSceneSky, SceneSky;
import 'widgets/scroll_field.dart' show QPagePhysics;
import 'widgets/quantlay_footer.dart';
import 'widgets/week_games_section.dart';
import 'widgets/week_cutover_strip.dart' show HeldWeek;
import 'platform/boot_trail.dart';
import 'features/live/live_feed.dart';
import 'features/venue/game_hero_header.dart' show ScheduledGameIdentity;
import 'features/venue/scene_turns.dart';
import 'features/demo/demo_controller.dart';
import 'features/demo/demo_entry.dart';
import 'features/demo/demo_panel.dart';
import 'features/demo/demo_script.dart';
import 'features/reading/reading_model.dart' show GameTab;
import 'platform/account_navigation.dart' show leaveFor;
import 'widgets/masthead.dart';
import 'widgets/quantlay_header.dart';
import 'widgets/sticky_header.dart';
import 'widgets/swipe_across.dart';
import 'widgets/destination_reader.dart';
import 'features/live/live_feed_widgets.dart';

class QuantlayPage extends StatefulWidget {
  const QuantlayPage({
    super.key,
    this.showDev = false,
    this.navigation,
    this.explorerRepository,
    this.publishedWeekRepository,
  });
  final SectionNavigation? navigation;
  final ExplorerRepository? explorerRepository;
  final PublishedWeekRepository? publishedWeekRepository;
  final bool showDev;
  @override
  State<QuantlayPage> createState() => _QuantlayPageState();
}

class _QuantlayPageState extends State<QuantlayPage> {
  /// True once the compact page has scrolled past 40: the header's mark,
  /// the collapsed title and the pinned header follow it without a shell
  /// rebuild.
  final compactMark = ValueNotifier<bool>(false);

  /// Ticks when the reader starts dragging the page (QCompactDockPresence).
  final pageMoves = ValueNotifier<int>(0);

  /// Wide: the floating composer steps out of the way while the reader
  /// scrolls down a page, and comes back on the way up and at either end
  /// (owner 2026-10-05: "fix this awkwardness down here").
  final composerAway = ValueNotifier<bool>(false);

  /// The guided demo (docs/demo/README.md): offered when the visitor
  /// arrived by its address, its card over every page while it runs.
  late final demo = DemoController(entry: DemoEntry.read(Uri.base))
    ..onStep = runDemoStep;

  /// The floating composer out of the way: while the reader scrolls down,
  /// and while the demo's card holds the foot (all but the Desk's step).
  late final composerTucked = ValueNotifier<bool>(false);
  void tuckComposer() => composerTucked.value =
      composerAway.value ||
      (demo.active && demo.step.place != DemoPlace.chat);

  final headerAnchor = GlobalKey();

  /// The Games page keeps its state (scroll, open sheets, filters) when the
  /// width crosses the phone breakpoint and the shell wraps it differently:
  /// a split-view drag reflows the page, it never reloads it.
  final gamesPage = GlobalKey();
  final scroll = ScrollController();
  final mastheadMotion = MastheadPlayback();

  /// The page's state and flows, apart from what draws them.
  late final model = QuantlayPageModel(
    navigation: widget.navigation,
    explorerRepository: widget.explorerRepository,
    publishedWeekRepository: widget.publishedWeekRepository,
  );
  ExplorerController get explorer => model.explorer;
  PublishedWeekController? get publishedWeek => model.publishedWeek;
  SectionNavigation get navigation => model.navigation;
  WorkspaceAnalyst get pageAnalyst => model.pageAnalyst;
  BackendRecord get record => model.record;
  int get destination => model.destination;
  String? get gamesGame => model.gamesGame;
  List<ExplorerMember> get season => model.season;
  set season(List<ExplorerMember> value) => model.season = value;
  List<ExplorerMember>? get catalogMembers => model.catalogMembers;
  bool feedAnswered(LiveFeedRepository? feed) => model.feedAnswered(feed);
  WeekEntry? presentEntry(LiveFeedRepository? feed) => model.presentEntry(feed);
  void modelChanged() {
    if (destination != arrived) {
      arrived = destination;
      arrive();
    }
    if (mounted) setState(() {});
    startDemoWhenReady();
  }

  /// The section the shell last drew, so that a move is seen once.
  late int arrived;

  /// A page arriving stands as a page at its top does, the chrome and its
  /// title whole, until it is laid out and the shell reads its own place
  /// (a return lands where the reader left): an arriving page at its top
  /// sends no scroll.
  void arrive() {
    chromeHidden.value = 0;
    titleHandoff.reset();
    sceneSky.value = null;
    WidgetsBinding.instance.addPostFrameCallback((_) => syncCompactMark());
  }

  /// Whether the arrival's own step (or a reload's) has been started.
  bool demoArrived = false;

  /// A tour that starts without the landing's button (an arrival naming a
  /// step, or a reload) starts once the published week and the feed have
  /// answered: its steps open the week's featured game, a game in play or
  /// the latest final, which a cold load does not know yet.
  void startDemoWhenReady() {
    if (demoArrived || !mounted || demo.entry == null) return;
    if (publishedWeek?.value == null ||
        !model.feedAnswered(QuantlayLiveScope.maybeOf(context))) {
      return;
    }
    demoArrived = true;
    unawaited(pickDemoGames());
    if (demo.active) return;
    if (demo.entry?.step != null) {
      demo.start();
    } else {
      demo.resume();
    }
  }

  /// The games the demo shows off (owner 2026-10-06: "make sure the demo
  /// does not land on something like this: always a game with a scene that
  /// paints a nice picture"): this week's game with a reading whose sky
  /// paints the most ([SceneTurns.picture]), and the latest final with a
  /// sky, for the live step when nothing is in play. Chosen once, as the
  /// week and the feed come in.
  String? demoPicture, demoFinal;
  Future<void>? demoPicking;

  Future<void> pickDemoGames() => demoPicking ??= () async {
    final feed = QuantlayLiveScope.maybeOf(context);
    final assets = explorer.repository.assets;
    final readable = await model.readings.published();
    Future<List<(ExplorerMember, int?)>> rank(
      Iterable<ExplorerMember> games,
    ) => Future.wait([
      for (final m in games)
        SceneTurns.horizon(ScheduledGameIdentity(m), assets, feed)
            .then((h) => (m, SceneTurns.picture(h)))
            .catchError((Object _) => (m, null as int?)),
    ]);
    // This week: the best picture; the featured game first among equals.
    final week = publishedWeek?.value;
    final featured = week?.featuredGameId;
    final ranked = [
      for (final r in await rank([
        for (final m in week?.members ?? const <ExplorerMember>[])
          if (readable.contains(m.gameId)) m,
      ]))
        if (r.$2 != null) r,
    ]..sort((a, b) {
        final by = a.$2!.compareTo(b.$2!);
        if (by != 0) return by;
        return (b.$1.gameId == featured ? 1 : 0) -
            (a.$1.gameId == featured ? 1 : 0);
      });
    demoPicture = ranked.firstOrNull?.$1.gameId;
    // The finals, latest first: the first with a sky.
    final finals = feed == null || feed.preview ? const <String>{} : feed.finals.keys.toSet();
    final ended = [
      for (final m in {
        for (final m in [...season, ...?model.catalogMembers]) m.gameId: m,
      }.values)
        if (finals.contains(m.gameId) &&
            readable.contains(m.gameId) &&
            m.kickoff != null)
          m,
    ]..sort((a, b) => b.kickoff!.compareTo(a.kickoff!));
    for (final (m, picture) in await rank(ended.take(6))) {
      if (picture != null) {
        demoFinal = m.gameId;
        break;
      }
    }
  }();

  /// The demo's game when none is chosen yet: the published week's
  /// featured game, else the one open.
  String? get demoGame {
    final featured = publishedWeek?.value?.featuredGameId;
    if (featured != null && featured.isNotEmpty) return featured;
    final open = explorer.requestedGameId;
    return open.isEmpty ? null : open;
  }

  /// A game in play now, for the demo's live step.
  String? get demoLiveGame {
    final feed = QuantlayLiveScope.maybeOf(context);
    if (feed == null || feed.preview) return null;
    return feed.live.values.where((g) => g.inPlay).firstOrNull?.gameId;
  }

  /// Takes the visitor where [step] speaks: a page, a game's tab, the Desk.
  /// A step that opens a game waits a moment for the showcase games.
  Future<void> runDemoStep(DemoStep step) async {
    demo.live = demoLiveGame != null;
    if (step.place != DemoPlace.landing && step.place != DemoPlace.week) {
      try {
        await pickDemoGames().timeout(const Duration(seconds: 4));
      } catch (_) {
        // The featured game stands in.
      }
      if (!mounted || !demo.active || demo.step != step) return;
    }
    final showcase = demoPicture ?? demoGame;
    void game(String? id, GameTab tab) {
      if (id == null) return;
      model.gameReading.openOn(id, tab);
      if (destination != 1 || explorer.requestedGameId != id) openGameId(id);
    }

    switch (step.place) {
      case DemoPlace.landing:
        if (destination != SectionNavigation.landing) {
          navigation.show(SectionNavigation.landing);
        }
      case DemoPlace.week:
        if (destination != 0) navigate(0);
      case DemoPlace.game:
        game(showcase, step.tab ?? GameTab.overview);
      case DemoPlace.live:
        // A game in play opens on its Live tab (the Overview's place while
        // it plays); with none, the latest final with a sky, on its settled
        // Overview, else the showcase game: never a grey roof.
        game(demoLiveGame ?? demoFinal ?? showcase, GameTab.overview);
      case DemoPlace.chat:
        // A wide page opens the composer with the question in it, never
        // sent; a phone's step points at its Ask pill.
        if (!QCompact.of(context)) {
          if (destination != 0 && destination != 1) {
            game(showcase, GameTab.overview);
          }
          ask(step.ask ?? '');
        }
      case DemoPlace.model:
        if (destination != 6) navigation.openModel(game: showcase);
    }
  }

  /// Opens a game of the week on the Games page by its id: a published game
  /// need not be a saved bundle.
  void openGameId(String id) {
    homeChat.currentState?.close();
    navigation.show(1, game: id);
  }

  /// The game's page with its What if… sheet open on the game's featured
  /// prop (Home's "Build your own"). What if is the game page's sheet now,
  /// not a page of its own.
  void runScript(String? gameId) {
    model.gameReading.askWhatIf(gameId: gameId);
    homeChat.currentState?.close();
    navigation.show(1, game: gameId);
  }

  final explorerKey = GlobalKey();
  final homeChat = GlobalKey<WorkspaceChatDockState>();

  /// How much of the phone's chrome the week's or a game's scroll has taken,
  /// and the chrome's full height ([QCompactChromeCollapse]).
  final chromeHidden = ValueNotifier<double>(0);
  final chromeExtent = ValueNotifier<double>(0);

  /// The week's large title handing off to the collapsed bar as the page
  /// scrolls under it.
  final titleHandoff = QCompactTitleHandoff();

  /// A game page's sky, carried up behind the chrome in the iOS app
  /// ([SceneSky]).
  final sceneSky = ValueNotifier<SceneSky?>(null);

  /// The week's band where no sky carries it ([QPageBand]): the web, and the
  /// iOS app with its glass off.
  final pageBand = PageBandNotifier();

  /// The games strip, kept whole wherever the chrome puts it (owner
  /// 2026-10-21: "nav state for team tile is inconsistent … when I scroll
  /// down it moves to beginning … and shrinks … when I click it goes to the
  /// page and the nav starts over"): the chrome sets it in glass over a
  /// scene's sky and on its tray otherwise, and the strip keeps where it was
  /// scrolled, the game it leads with and the tile the reader opened.
  final gamesBar = GlobalKey(debugLabel: 'shared-inner-game-bar');

  /// Compact shell: the page in view registers the sheet its Ask tab opens
  /// and the actions behind the selection chip; the catalog says whether this
  /// week has a featured game; the week's results row keeps its open state.
  final shellHooks = QuantlayShellHooksController();

  /// True while the shell's own conversation sheet is raised; the dock
  /// leaves with it.
  final shellChatOpen = ValueNotifier<bool>(false);

  /// Compact: a sideways swipe on the Games page moves the ticker's
  /// selection to the neighbouring saved game; not while the shell's own
  /// conversation sheet is up.
  void swipeGame(int step) {
    if (shellChatOpen.value) return;
    model.swipeGame(step);
  }

  final weekSections = QCompactSections();

  /// The week page waits in its own shape until it can draw (owner
  /// 2026-10-21: "the old UI shows until the new loads … no old layouts or
  /// things should be displayed"): until the feed's week entry is in, or
  /// the feed has answered without one, and the published week has
  /// answered, with the week or a failure the page then says with its
  /// retry. A shell for a state would be a guess; the placeholder claims
  /// only the page's format, known from the first frame. Past its deadline
  /// it asks again of whichever has not answered.
  Widget weekGate(WeekEntry? entry, LiveFeedRepository? feed, Widget child) {
    final feedKnown = entry != null || feedAnswered(feed);
    final weekKnown = model.publishedWeekAnswered;
    return QArrivalGate(
      identity: 'week-state',
      ready: feedKnown && weekKnown,
      placeholder: _WeekPlaceholder(
        onRetry: () {
          if (!weekKnown) unawaited(publishedWeek?.refresh());
          if (!feedKnown && feed != null) unawaited(feed.refresh());
        },
      ),
      child: child,
    );
  }

  /// The wrench (and the chat's Builds): the build page of the game loaded,
  /// the game page's What if… sheet on its featured prop, as "Build your own"
  /// opens it (owner 2026-09-29: "make build open the build page for the
  /// current game loaded"). The old build sheet left with the old Games page.
  void openChatBuilds() {
    final game = explorer.requestedGameId;
    runScript(game.isEmpty ? null : game);
  }

  /// Wide: the chat over the pages about games, a floating composer that
  /// grows into its panel (owner 2026-10-05: "we need a chat thing for
  /// wide … it got dropped"; "no ask bar").
  Widget pageChat() => WorkspaceChatDock(
    key: homeChat,
    tucked: composerTucked,
    analyst: pageAnalyst,
    onExplore: openExplorer,
    onBuilds: openChatBuilds,
  );

  bool get destinationRouteOpen => destination != 0;

  /// Whether the compact dock is open: collapsed on every load, moved only
  /// by the reader (see QCompactChrome).
  final compactChrome = QCompactChrome();

  void navigationChanged() {
    model.leaving();
    if (navigation.selected != destination) {
      bootTrail('page ${navigation.uri.path}');
    }
    homeChat.currentState?.close();
    composerAway.value = false;
    if (navigation.selected != 0) weekSections.reset(null);
    final part = parts[navigation.selected];
    if (part != null && !part.ready) {
      // The section's code arrives first: the page showing stays until it
      // has, then the reader moves in one step. A part that cannot come
      // still moves the reader, to a box that asks for it again.
      final target = navigation.selected;
      unawaited(
        part.ensure().then(
          (_) {
            if (mounted && navigation.selected == target) {
              model.destination = target;
            }
          },
          onError: (Object _) {
            if (mounted && navigation.selected == target) {
              model.destination = target;
            }
          },
        ),
      );
    } else if (mounted) {
      model.destination = navigation.selected;
    }
    model.arriving();
  }

  /// The sections whose code arrives when they are first shown, by their
  /// index. The week and the landing page are always here; the game page
  /// (the translation-layer port) is a part like the others.
  late final parts = <int, DeferredPart>{
    1: DeferredPart('games', () => game_part.loadLibrary()),
    5: DeferredPart('support', () => guild_reading_part.loadLibrary()),
    6: DeferredPart('model', () => model_part.loadLibrary()),
    7: DeferredPart('sign-in', () => sign_in_part.loadLibrary()),
    8: DeferredPart('account', () => account_part.loadLibrary()),
  };

  /// A deferred section's page once its code is here; until then an empty
  /// box, and the part is asked for.
  Widget whenReady(int section, Widget Function() page) {
    final part = parts[section]!;
    if (part.ready) return page();
    unawaited(
      part.ensure().then((_) {
        if (mounted) setState(() {});
      }, onError: (Object _) {}),
    );
    return const SizedBox.expand();
  }

  final destinationReader = GlobalKey<QuantlayDestinationReaderState>();

  /// The shell's collapsed title and mark, and the chrome the page has
  /// taken, from the showing page's scroll: the bar and the chrome follow
  /// the page they are over, not as the page just left had them.
  void syncCompactMark() {
    if (!mounted) return;
    final position = destinationReader.currentState?.body(destination);
    final pixels = position != null && position.hasPixels
        ? position.pixels
        : 0.0;
    final next = pixels > 40;
    if (next != compactMark.value) compactMark.value = next;
    if (QCompact.of(context) && const {0, 1}.contains(destination)) {
      chromeHidden.value = pixels.clamp(0.0, chromeExtent.value);
    }
  }

  /// The week's lines in the week's finder sheet (owner 2026-09-29: "same
  /// finder, just add props to the sheet as well, fuzzy match"): the
  /// finder's words find them; a line opens on its game's Props tab.
  Widget finderProps(String query, VoidCallback pop) => WeekPropResults(
    load: model.readings.weekLines,
    query: query,
    onOpen: (gameId, propId) {
      pop();
      model.gameReading.askProp(gameId: gameId, propId: propId);
      openGameId(gameId);
    },
  );

  @override
  void initState() {
    super.initState();
    arrived = destination;
    model.addListener(modelChanged);
    navigation.addListener(navigationChanged);
    composerAway.addListener(tuckComposer);
    demo.addListener(tuckComposer);
    // An arrival naming a step starts there, and a reload resumes the
    // tour, once the week and the feed have answered (see [startDemoWhenReady]).
    WidgetsBinding.instance.addPostFrameCallback((_) => startDemoWhenReady());
    // After the frame: the finder may already have built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) QCompactFinder.props.value = finderProps;
    });
    if (model.start() case final token?) openSharedView(token);
    // A link may open the Desk with a question (desk_link.dart); the router
    // has the address after the first frame.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(askFromLink()),
    );
    // A desktop fetches every section's code at idle after its first frame;
    // a phone fetches a section's the first time it opens it.
    if (!compactMemoryBudget) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => SchedulerBinding.instance.scheduleTask(() {
          for (final part in parts.values) {
            unawaited(part.ensure().catchError((Object _) {}));
          }
        }, Priority.idle),
      );
    }
  }

  /// `?ask=` (and `&send=1`): the Desk opens on the page's game with the
  /// question in its composer, and sends it when asked to. The question
  /// leaves the address first: a change of address closes the Desk, and a
  /// reload or Back should not ask again.
  Future<void> askFromLink() async {
    final link = DeskLink.from(navigation.uri, Uri.base);
    if (link == null || !mounted) return;
    navigation.restore(link.cleaned);
    try {
      await parts[navigation.selected]?.ensure();
    } catch (_) {
      // The section's code did not come; the Desk still opens where it can.
    }
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await ask(link.question);
    if (link.send && mounted) await pageAnalyst.submit(link.question);
  }

  Future<void> openSharedView(String token) async {
    final opened = await model.openSharedView(token);
    if (!mounted) return;
    if (opened) {
      await openExplorer();
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'This view could not be opened from its original forecast.',
        ),
      ),
    );
    await model.openLeadGame();
  }

  bool grid = false, details = false;
  @override
  void dispose() {
    chromeHidden.dispose();
    chromeExtent.dispose();
    titleHandoff.dispose();
    sceneSky.dispose();
    pageBand.dispose();
    final props = finderProps;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (QCompactFinder.props.value == props) QCompactFinder.props.value = null;
    });
    navigation.removeListener(navigationChanged);
    model.removeListener(modelChanged);
    model.dispose();
    compactChrome.dispose();
    compactMark.dispose();
    pageMoves.dispose();
    composerAway.dispose();
    composerTucked.dispose();
    demo.dispose();
    scroll.dispose();
    mastheadMotion.dispose();
    shellHooks.dispose();
    shellChatOpen.dispose();
    weekSections.dispose();
    super.dispose();
  }

  Future<void> info(String title, List<Widget> children) => showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            gap: QSpace.base,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(title, style: context.qlText.headlineMedium!),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    tooltip: 'Close dialog',
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              ...children,
            ],
          ),
        ),
      ),
    ),
  );
  Future<void> ask([String initial = '', ExplorerQuestion? prepared]) async {
    // The conversation opens whatever the page holds (owner 2026-10-13:
    // "chat compose no longer opening on mobile"). The backend's readings
    // carry no archived population, so a saved or unpublished game has no
    // card identity ([ExplorerController.cardIdentity] is null for it), and
    // waiting for one left Ask, and the dock's swipe up, doing nothing on
    // those games. The panel says what it can and cannot count.
    if (!mounted) return;
    if (prepared != null && explorer.bundle != null) {
      explorer.choose(prepared, userInitiated: true);
    }
    homeChat.currentState?.show(initial: initial);
  }

  void navigate(int value) {
    if (value == 0 && destination == 0 && scroll.hasClients) {
      scroll.animateTo(
        0,
        duration: context.qlMotion,
        curve: Curves.easeOutCubic,
      );
    }
    // Back to Games: the game the reader had there, not the week's hero.
    openDestination(value, game: value == 1 ? gamesGame : null);
  }

  Future<void> openExplorer() =>
      openDestination(1, pattern: QuantlayTransition.detail);
  void showMethod() => navigation.openModel(game: explorer.requestedGameId);
  void showSupport() => showSupportInfo(context);

  Future<void> openDestination(
    int value, {
    QuantlayTransition pattern = QuantlayTransition.destination,
    String? game,
  }) async {
    homeChat.currentState?.close();
    navigation.show(
      value,
      game: value == 1 ? game ?? explorer.requestedGameId : null,
    );
  }

  void openGame(Game game) {
    if (game.snapshotDigest != null || game.id == 'den-kc') {
      // Go at once: the Games page draws its skeletons while the saved game
      // loads under it. A navigation never waits for data.
      unawaited(
        explorer.load(
          game.snapshotDigest != null ? game.id : leadGameId,
          expectedDigest: game.snapshotDigest,
        ),
      );
      openExplorer();
    } else {
      Navigator.push<void>(
        context,
        MaterialPageRoute(builder: (_) => GameReferencePage(game: game)),
      );
    }
  }

  Future<void> showMastheadLab() => showDialog<void>(
    context: context,
    builder: (context) => MastheadLab(controller: mastheadMotion),
  );

  /// The week's strip on the game page too (owner 2026-09-29: "add this to
  /// game page as well, like a live tracker"): the same section the week
  /// page shows, from the feed's entry, without the week page's anchor.
  /// The week's live tracker on the game page: only while a game of the
  /// week is in play, and quiet (owner 2026-09-29: "should only show when
  /// games are live, else nothing; less imposing, keeping the mech").
  Widget? gameWeekTracker() {
    final entry = presentEntry(QuantlayLiveScope.maybeOf(context));
    // Only with another game in play: a tracker whose one live game is the
    // page's own links back to itself (owner 2026-10-05: "fix this
    // awkwardness down here").
    final here = explorer.requestedGameId;
    if (entry == null ||
        !entry.games.any(
          (g) => g.state == WeekGameState.inPlay && g.gameId != here,
        )) {
      return null;
    }
    return RepaintBoundary(
      child: WeekGamesSection(
        entry: entry,
        record: record,
        onOpenGame: openGameId,
        onSettlementGame: openGameId,
        quiet: true,
      ),
    );
  }

  /// The saved-game switcher: the saved games as the week's finder lists
  /// them, the same rows (the two marks, the matchup in codes, the game in
  /// play underlined in clay), newest week first under its own header, and
  /// each week in kickoff order with its kickoff on the row.
  /// The reader's saved picks, across games (owner 2026-09-29: "more a
  /// tracker of picks than saved games … make it just saved picks"). A
  /// pick's game opens on Games; the week's games are Games' own.
  Future<void> showSavedGames() async {
    final catalog = catalogMembers ?? await explorer.repository.catalog();
    if (!mounted) return;
    final byId = {for (final m in catalog) m.gameId: m};
    final selected = await showQCompactSheet<String>(
      context,
      tall: true,
      label: 'Saved picks',
      child: Builder(
        builder: (sheet) => Column(
          key: const ValueKey('compact-saved-picks'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Saved picks', style: context.qlText.titleLarge),
            const SizedBox(height: 12),
            PicksTracker(
              readingOf: (id) => model.readings
                  .load(id)
                  .then<GameReading?>((r) => r, onError: (_) => null),
              onOpenGame: (id) => Navigator.pop(sheet, id),
            ),
          ],
        ),
      ),
    );
    if (selected == null || !mounted) return;
    navigation.show(1, game: selected);
    final member = byId[selected];
    if (member != null && explorer.requestedGameId != selected) {
      explorer.load(selected, expectedDigest: member.digest);
    }
  }

  /// The shell's own layers on compact: the one conversation sheet, then the
  /// dock, which steps aside while a page's own sheet or modal covers it.
  List<Widget> compactLayers(BuildContext context) => [
    Positioned.fill(
      child: WorkspaceChatDock(
        key: homeChat,
        onOpenChanged: (open) {
          shellChatOpen.value = open;
          // Closing the chat closes the dock.
          if (!open) compactChrome.close();
        },
        analyst: pageAnalyst,
        onExplore: openExplorer,
        onBuilds: openChatBuilds,
      ),
    ),
    Positioned.fill(
      child: ValueListenableBuilder<QuantlayShellHooks?>(
        valueListenable: shellHooks,
        builder: (context, hooks, _) => ValueListenableBuilder<bool>(
          valueListenable:
              hooks?.covering ?? const AlwaysStoppedAnimation<bool>(false),
          builder: (context, covered, _) => ValueListenableBuilder<bool>(
            valueListenable: shellChatOpen,
            // The dock leaves while a page's sheet or the shell's own
            // conversation sheet covers the page.
            builder: (context, chatOpen, _) => ListenableBuilder(
              listenable: demo,
              builder: (context, _) {
                // The demo's card holds the foot on all but the Desk's step.
                final demoFoot =
                    demo.active && demo.step.place != DemoPlace.chat;
                return Offstage(
              offstage: covered || chatOpen || demoFoot,
              child: TickerMode(
                enabled: !(covered || chatOpen || demoFoot),
                child: Stack(
                  children: [
                    // The dock is the Ask pill: it opens the page's
                    // conversation sheet or the shell's own, where the
                    // destinations, the game switch and the selection are.
                    Positioned(
                      left: QCompact.margin,
                      right: QCompact.margin,
                      bottom:
                          QCompact.dockInset +
                          MediaQuery.paddingOf(context).bottom,
                      // The demo's Desk step lights the Ask pill.
                      child: DemoAnchor(
                        id: 'desk',
                        child: QCompactChromeDock(
                          chrome: compactChrome,
                          onAsk: () => (hooks?.ask ?? ask)(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
              },
            ),
          ),
        ),
      ),
    ),
  ];

  Widget devBar(double width, double height) {
    final size = WindowClass.forWidth(width);
    return Material(
      color: QuantlayColors.paperOf(context.qlScheme),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: QColumn(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          gap: QSpace.tight,
          children: [
            QWrap(
              gap: QSpace.tight,
              lineGap: QSpace.hair,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  publishedWeek?.value == null
                      ? 'Dev · Flutter'
                      : 'Dev · W${publishedWeek!.value!.week} · ${publishedWeek!.value!.digest.substring(0, 8)}',
                  style: context.qlText.labelSmall!,
                ),
                Semantics(
                  label: 'Viewport ${width.round()} ${size.name}',
                  child: Text(
                    '${width.round()} × ${height.round()} · ${size.name}',
                    style: context.qlText.labelSmall!.copyWith(
                      color: context.qlScheme.onSurface,
                    ),
                  ),
                ),
                if (width >= 900)
                  Text(
                    '${size.columns} columns · ${size.gutter.round()}px gutters',
                    style: context.qlText.labelSmall!,
                  ),
                devButton('Grid', grid, () => setState(() => grid = !grid)),
                devButton('Preview sizes', null, preview),
                devButton('Masthead lab', null, showMastheadLab),
                devButton(
                  'Warm game cards',
                  null,
                  () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PigmentGamePreview(
                        onOpen: (bundle) => openGameId(bundle.member.gameId),
                      ),
                    ),
                  ),
                ),
                devButton(
                  'Matchup shape study',
                  null,
                  () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const MatchupShapePreview(),
                    ),
                  ),
                ),
                devButton(
                  'Matchup rail fixture',
                  null,
                  () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const MatchupRailPreview(),
                    ),
                  ),
                ),
                if (explorer.bundle != null)
                  devButton(
                    'Live feed preview',
                    null,
                    () => Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            LiveFeedPreview(bundle: explorer.bundle!),
                      ),
                    ),
                  ),
                devButton('Live game preview', null, () async {
                  await live_game_preview.loadLibrary();
                  if (!mounted) return;
                  await Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => live_game_preview.LiveGamePreview(),
                    ),
                  );
                }),
                devButton(
                  'Account flow preview',
                  null,
                  () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const AccountFlowPreview(),
                    ),
                  ),
                ),
                devButton(
                  'Game reference',
                  null,
                  () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const GameReferencePage(),
                    ),
                  ),
                ),
                devButton(
                  'Visual system',
                  null,
                  () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const VisualSystemPage(),
                    ),
                  ),
                ),
                const QuantlayThemeMenu(),
                devButton(
                  'Breakpoints',
                  details,
                  () => setState(() => details = !details),
                ),
              ],
            ),
            if (details)
              QWrap(
                gap: QSpace.snug,
                lineGap: QSpace.tight,
                children: [
                  for (final item in WindowClass.values)
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: size == item
                            ? QuantlayColors.quietOf(context.qlScheme)
                            : QuantlaySurfaces.of(context).well,
                        borderRadius: BorderRadius.circular(
                          context.qlShapes.sm,
                        ),
                      ),
                      child: Text(
                        '${item.name} · ${item.range}px · ${item.columns} columns',
                        style: context.qlText.labelSmall!,
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget devButton(String label, bool? active, VoidCallback onTap) =>
      active == null
      ? TextButton(onPressed: onTap, child: Text(label))
      : FilterChip(
          label: Text(label),
          selected: active,
          onSelected: (_) => onTap(),
        );

  void preview() {
    double target = 390;
    showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => Dialog(
          insetPadding: const EdgeInsets.all(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: QColumn(
              gap: QSpace.snug,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          'Responsive preview',
                          style: context.qlText.headlineMedium!,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      tooltip: 'Close preview',
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                QWrap(
                  gap: QSpace.tight,
                  lineGap: QSpace.tight,
                  children: [
                    for (final item in WindowClass.values)
                      QChip(
                        '${item.name} ${item.preview.round()}',
                        selected: target == item.preview,
                        onTap: () => update(() => target = item.preview),
                      ),
                  ],
                ),
                Semantics(
                  container: true,
                  child: Text(
                    '${target.round()} logical pixels · scroll inside the preview',
                    style: context.qlText.labelSmall!,
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, c) {
                      final scale = math.min(1.0, c.maxWidth / target);
                      final height = c.maxHeight / scale;
                      return ClipRect(
                        child: FittedBox(
                          fit: BoxFit.contain,
                          alignment: Alignment.topCenter,
                          child: SizedBox(
                            width: target,
                            height: height,
                            child: MediaQuery(
                              data: MediaQuery.of(context)
                                  .copyWith(size: Size(target, height)),
                              child: QuantlayPage(
                                key: ValueKey(target),
                                showDev: false,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      PublishedWeekScope(controller: publishedWeek, child: buildPage(context));

  Widget buildPage(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final presentation = QuantlayPresentation.of(context, constraints);
      final compact = presentation.compact;
      final size = WindowClass.forWidth(width);
      // Compact: the week has a featured game when the ticker has one to
      // show — the same expression, the same catalog and scores.
      final compactShell = QCompact.of(context);
      // The feed answering rebuilds the page: a waiting tour may start.
      if (!demoArrived && demo.entry != null) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => startDemoWhenReady(),
        );
      }
      // No saved week is loaded at boot: the week's strip reads the feed's
      // entry, never a population. Loading every saved game here killed
      // phones at load.
      if (compactShell) weekSections.reset('week');
      final feed = QuantlayLiveScope.maybeOf(context);
      // The week the slate is on, as the feed read it from data (the week
      // cutover), held from load or return so it never moves under a
      // reader. It alone moves the page: the week, its state, and the game
      // the hero follows. With no entry the page claims no state for the
      // week and shows no week block. Nothing here is compared with a date.
      final entry = presentEntry(feed);
      // The analysis (or, before it is published, its waiting note and the
      // week's games) keeps the strip from being the page's only block: a
      // page whose only block is a shape has nothing to read.
      //
      // The week is the readers' page (owner 2026-09-29): the Desk's
      // analysis, the week's strip under its head; the game pages are the
      // numbers.
      final week = weekGate(
        entry,
        feed,
        HeldWeek(
          entry: entry,
          // This week (owner 2026-10-05, the board's "This week: the games
          // feed"): every game on one scroll, live first while in play.
          // The shell's own frame holds the page's edges (a second frame
          // here doubled them: owner 2026-10-06, "the padding").
          child: ListenableBuilder(
            listenable: publishedWeek ?? ValueNotifier<int>(0),
            builder: (context, _) => WeekPage(
              week: WeekOnPage.of(publishedWeek?.value),
              // The published week's read failed: the page says so and asks
              // again.
              onRetry: switch (publishedWeek) {
                final week? when week.value == null && week.error != null =>
                  () => unawaited(week.refresh()),
                _ => null,
              },
              readings: model.readings,
              assets: explorer.repository.assets,
              onOpenGame: openGameId,
              onPastWeeks: () => showPastGames(
                context,
                readings: model.readings,
                explorer: explorer,
                current: explorer.requestedGameId,
                onOpen: openGameId,
              ),
            ),
          ),
        ),
      );
      final content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The featured block opens the page, the week's strip directly
          // under its hero card on every size. On a phone the footer owns
          // the gap above itself.
          if (compactShell)
            week
          else ...[
            // The same gap above the masthead as every page's.
            const QGap(QSpace.base),
            week,
            const QGap(QSpace.roomy),
          ],
          // Compact: the Ask tab in the dock is the way in; no button here.
          if (compact && !compactShell)
            Padding(
              padding: EdgeInsets.only(
                top: context.qlSpacing.vertical(QSpace.roomy),
              ),
              child: QAction(
                role: QActionRole.ask,
                onPressed: ask,
                label: 'Ask Quantlay',
              ),
            ),
          QuantlayFooter(onExplorer: openExplorer),
        ],
      );
      final home = Stack(
        children: [
          // The week's head moves as a game's does (owner 2026-10-17: "this
          // is the entry into the product"): the chrome gives way one to
          // one, then the title hands off to the bar, each settling.
          QCompactTitleHandoffScope(
            handoff: titleHandoff,
            child: QCompactChromeFollow(
              controller: scroll,
              child: QCompactScrollViewport(
                child: CustomScrollView(
                  key: const ValueKey('page-scroll'),
                  controller: scroll,
                  physics: const QPagePhysics(),
                  slivers: [
                    const SliverToBoxAdapter(child: QCompactChromeRoom()),
                    // The body is one tall box: on its own layer a scroll
                    // frame moves the recorded page instead of recording all
                    // of it, off-screen blocks included, again.
                    SliverToBoxAdapter(
                      child: RepaintBoundary(
                        child: shell(
                          content,
                          bottom: compactShell
                              ? QCompactScrollViewport.tail(context)
                              : ConversationDock.footerSpace(context) +
                                    context.qlSpacing.vertical(QSpace.roomy),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // The open row's header condenses and pins over the content,
          // beneath the collapsed title as it comes.
          if (compactShell)
            ListenableBuilder(
              listenable: titleHandoff,
              builder: (context, _) => QCompactPinnedSectionHeader(
                sections: weekSections,
                controller: scroll,
                top: QCompactCollapsedTitle.height * titleHandoff.progress,
              ),
            ),
          if (grid)
            Positioned.fill(
              child: IgnorePointer(
                child: shell(
                  CustomPaint(
                    painter: _GridPainter(
                      size,
                      QuantlayRenderPalette.of(context),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
      return DemoScope(
        controller: demo,
        child: SectionNavigationScope(
        navigation: navigation,
        child: GameNavigationScope(
          controller: explorer,
          onOpen: (member) {
            navigation.show(1, game: member.gameId);
            if (explorer.requestedGameId != member.gameId) {
              explorer.load(member.gameId, expectedDigest: member.digest);
            }
          },
          child: PopScope(
            // The week and the front door leave the site; any other page
            // goes back to the week.
            canPop:
                destination == 1 || destination == SectionNavigation.landing,
            onPopInvokedWithResult: (didPop, _) async {
              if (!didPop && !await destinationReader.currentState!.back()) {
                if (destination >= 6) {
                  navigation.closeUtility();
                } else {
                  navigation.show(1);
                }
              }
            },
            child: Scaffold(
              body: QStatusChrome(
                sky: sceneSky,
                child: SafeArea(
                bottom: false,
                // The dock's upper row (the game in play and Ask) is always
                // there on compact, so every page reserves it.
                child: QCompactDockPresence(
                  miniBar: true,
                  chrome: compactChrome,
                  pageMoves: pageMoves,
                  child: QuantlayShellChat(
                    notifier: shellHooks,
                    // The reader's saved picks open from the conversation
                    // sheet's header, the shell's and every page's own.
                    child: PicksLauncher(
                    open: showSavedGames,
                    child: QCompactNavigation(
                    onSwitch: showSavedGames,
                    child: QCompactChromeCollapse(
                      hidden: chromeHidden,
                      extent: chromeExtent,
                      child: QSceneSky(
                      // The week's scene and a game's write their sky up behind the chrome.
                      sky: compactShell && const {0, 1}.contains(destination)
                          ? sceneSky
                          : null,
                      child: QPageBand(
                      band: destination == 0 ? pageBand : null,
                      child: Stack(
                      children: [
                        Column(
                          children: [
                            // The chrome gives way to the week and a game as
                            // they scroll (owner 2026-10-13, 2026-10-17): the
                            // page says how far ([QCompactChromeCollapse]).
                            QCompactCollapsingChrome(
                              hidden: chromeHidden,
                              extent: chromeExtent,
                              sky: sceneSky,
                              active:
                                  QCompact.of(context) &&
                                  const {0, 1}.contains(destination),
                              nav: ValueListenableBuilder<bool>(
                                valueListenable: compactMark,
                                // The nav bar is chrome, not content: it keeps
                                // its own (smaller) inset rather than the
                                // page's content margin, so its border reads as
                                // the bar's own true width (owner 2026-10-12).
                                builder: (context, mark, _) {
                                  final header = QuantlayHeader(
                                    key: headerAnchor,
                                    onSupport: () =>
                                        navigation.openUtility('/support'),
                                    expanded: false,
                                    compactMark: mark,
                                    selected: destination,
                                    feed: LatestStrip(
                                      bundle: explorer.bundle,
                                      question: explorer.question,
                                      carousel: true,
                                    ),
                                    onSelect: navigate,
                                  );
                                  return QCompact.of(context)
                                      ? header
                                      : QPageFrame(child: header);
                                },
                              ),
                              // The week's rail, its kickoffs and its games
                              // belong to pages about games; the landing sets
                              // it aside.
                              strip: Offstage(
                                offstage:
                                    destination == SectionNavigation.landing,
                                child: TickerMode(
                                  enabled:
                                      destination != SectionNavigation.landing,
                                  // The landing page sets the rail aside but
                                  // still searches the week from the top bar.
                                  child: QCompactFinderKeep(
                                    keep:
                                        destination == SectionNavigation.landing,
                                    child: Builder(
                                      builder: (context) => InnerGamesBar(
                                        key: gamesBar,
                                        repository: explorer.repository,
                                        publishedMembers:
                                            publishedWeek?.value?.members ??
                                            const [],
                                        onLoaded: (members) => season = members,
                                        selectedGameId: explorer.requestedGameId,
                                        // Only a game's own page has a game
                                        // open to mark.
                                        marks: destination == 1,
                                        onSelect: (member) {
                                          // The bar goes to the game on
                                          // every page.
                                          navigation.show(1, game: member.gameId);
                                          if (explorer.requestedGameId !=
                                              member.gameId) {
                                            explorer.load(
                                              member.gameId,
                                              expectedDigest: member.saved
                                                  ? member.digest
                                                  : null,
                                            );
                                          }
                                        },
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (kDebugMode &&
                                (widget.showDev ||
                                    Uri.base.queryParameters['dev'] == '1'))
                              devBar(width, constraints.maxHeight),
                            Expanded(
                              child: NotificationListener<ScrollNotification>(
                                onNotification: (n) {
                                  // The mark is the same on every size: the
                                  // title bar follows it on every page.
                                  if (n.metrics.axis == Axis.vertical &&
                                      n.depth == 0) {
                                    final next = n.metrics.pixels > 40;
                                    if (next != compactMark.value) {
                                      compactMark.value = next;
                                    }
                                    // The reader moving the page, by finger,
                                    // wheel or trackpad, closes the finder's
                                    // line of games.
                                    if (QCompactDockPresence.readerMoves(n)) {
                                      pageMoves.value++;
                                    }
                                    if (n is ScrollUpdateNotification &&
                                        (n.scrollDelta ?? 0).abs() > 2) {
                                      final m = n.metrics;
                                      final end =
                                          m.pixels < 40 || m.extentAfter < 48;
                                      final away = !end && n.scrollDelta! > 0;
                                      if (away != composerAway.value) {
                                        composerAway.value = away;
                                      }
                                    }
                                  }
                                  return false;
                                },
                                // The shell lays the collapsed title over
                                // every destination once it has scrolled:
                                // card headings pin beneath it. Games, with
                                // its own scroll and bar, declares its own.
                                child: QPinInset(
                                  inset: QCompactCollapsedTitle.height,
                                  child: Stack(
                                    children: [
                                      // The demo stops what it lights below
                                      // a phone page's pinned title (the
                                      // game page sets its own).
                                      DemoInsets(
                                          top: (offset) =>
                                              compactShell &&
                                                  destination !=
                                                      SectionNavigation
                                                          .landing &&
                                                  (destination == 0
                                                      ? titleHandoff.progress >
                                                            0
                                                      : offset > 40)
                                              ? QCompactCollapsedTitle.height
                                              : 0,
                                          child: QuantlayDestinationReader(
                                          key: destinationReader,
                                          initialDestination: destination,
                                          destination: destination,
                                          returning: navigation.returning,
                                          fromHistory: navigation.fromHistory,
                                          onHome: () => navigation.show(1),
                                          builders: {
                                            0: (_) => home,
                                            1: (_) {
                                              final page = whenReady(
                                                1,
                                                () => game_part.GameReadingPage(
                                                  key: gamesPage,
                                                  model: model.gameReading,
                                                  explorer: explorer,
                                                  onOpenGame: (id) => navigation
                                                      .show(1, game: id),
                                                  onOpenWeek: () => navigate(0),
                                                  weekTracker: gameWeekTracker(),
                                                  memberOf: (id) {
                                                    for (final m
                                                        in model.season) {
                                                      if (m.gameId == id) {
                                                        return m;
                                                      }
                                                    }
                                                    return null;
                                                  },
                                                ),
                                              );
                                              if (!compactShell) return page;
                                              // Scrollers inside the page keep their own
                                              // drags; a flick nothing else took steps the
                                              // game, without a recognizer competing for
                                              // every drag on the page.
                                              return QSwipeAcross(
                                                onSwipe: swipeGame,
                                                child: page,
                                              );
                                            },
                                            7: (_) => whenReady(
                                              7,
                                              () => sign_in_part.SignInPage(
                                                navigation: navigation,
                                              ),
                                            ),
                                            8: (_) => whenReady(
                                              8,
                                              () => account_part.AccountPage(
                                                navigation: navigation,
                                                explorer: explorer,
                                              ),
                                            ),
                                            6: (_) => whenReady(
                                              6,
                                              () => model_part.ModelPage(
                                                explorer: explorer,
                                                navigation: navigation,
                                                onBack: navigation.closeModel,
                                              ),
                                            ),
                                            5: (_) => whenReady(
                                              5,
                                              () =>
                                                  guild_reading_part.GuildFundingPage(
                                                    onDestination: navigate,
                                                    onBack:
                                                        navigation.closeUtility,
                                                  ),
                                            ),
                                            SectionNavigation.landing: (_) =>
                                                HomePage(
                                                  explorer: explorer,
                                                  week: publishedWeek,
                                                  readings: model.readings,
                                                  onOpenGame: (id) => navigation
                                                      .show(1, game: id),
                                                  onWhatIf: runScript,
                                                  // This week has its page again.
                                                  onWeek: () => navigate(0),
                                                  onTrackRecord: () =>
                                                      showTrackRecord(context),
                                                ),
                                          },
                                        ),
                                        ),
                                      // Compact: the page title collapses into a bar beneath
                                      // the chrome once the page scrolls, as Games does;
                                      // the week's hands its own title to it with the
                                      // scroll ([QCompactTitleHandoff]). Games draws its
                                      // own beside the build editor.
                                      if (destination != 1)
                                        Positioned(
                                          top: 0,
                                          left: 0,
                                          right: 0,
                                          child: ListenableBuilder(
                                            listenable: Listenable.merge([
                                              compactMark,
                                              titleHandoff,
                                              sceneSky,
                                              pageBand,
                                            ]),
                                            builder: (context, _) =>
                                                QCompactCollapsedTitle(
                                                  key: const ValueKey(
                                                    'shell-title-collapse',
                                                  ),
                                                  trailing: null,
                                                  // The week's own band: in
                                                  // the iOS app its head
                                                  // sends it with its sky,
                                                  // elsewhere on its own.
                                                  band: destination == 0
                                                      ? sceneSky.value?.band ??
                                                            pageBand.value
                                                      : null,
                                                  title: switch (destination) {
                                                    0 => switch (titleHandoff
                                                        .title) {
                                                      '' => 'The week',
                                                      final title => title,
                                                    },
                                                    5 => 'Support the work',
                                                    6 => 'The model',
                                                    7 => 'Sign in',
                                                    8 => 'Your account',
                                                    _ => '',
                                                  },
                                                  progress:
                                                      compactShell &&
                                                          destination == 0
                                                      ? titleHandoff.progress
                                                      : null,
                                                  visible:
                                                      compactMark.value &&
                                                      const {
                                                        0,
                                                        5,
                                                        6,
                                                        7,
                                                        8,
                                                      }.contains(destination),
                                                  onHelp: () =>
                                                      showQuantlayGuide(
                                                        context,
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
                        if (compactShell) ...compactLayers(context),
                        // Wide: one chat for the week and the game, over
                        // whichever is open (the game page had none since
                        // the old Games page was archived).
                        if (!compactShell && const {0, 1}.contains(destination))
                          Positioned.fill(child: pageChat()),
                        // The guided demo's card, over every page.
                        Positioned.fill(
                          child: DemoLayer(
                            demo: demo,
                            // A phone's Desk sheet, opened from the tour,
                            // covers it until it closes.
                            covered: shellChatOpen,
                            onReturn: switch (demo.entry?.returnTo) {
                              final back? => () => leaveFor(back.toString()),
                              null => null,
                            },
                          ),
                        ),
                      ],
                    )
                    ),
                    ),
                    ),
                    ),
                    ),
                  ),
                ),
              ),
              ),
            ),
          ),
        ),
        ),
      );
    },
  );

  Widget shell(Widget child, {double top = 0, double bottom = 0}) =>
      QCompact.of(context)
      ? Padding(
          padding: EdgeInsets.fromLTRB(
            QCompact.margin,
            top,
            QCompact.margin,
            bottom,
          ),
          child: child,
        )
      : QPageFrame(top: top, bottom: bottom, child: child);
}

class _GridPainter extends CustomPainter {
  const _GridPainter(this.window, this.palette);
  final QuantlayRenderPalette palette;
  final WindowClass window;
  @override
  void paint(Canvas canvas, Size size) {
    final width =
        (size.width - window.gutter * (window.columns - 1)) / window.columns;
    final fill = Paint()..color = palette.geometry.withValues(alpha: .04);
    final border = Paint()
      ..color = palette.geometry.withValues(alpha: .28)
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < window.columns; i++) {
      final rect = Rect.fromLTWH(
        i * (width + window.gutter),
        0,
        width,
        size.height,
      );
      canvas.drawRect(rect, fill);
      canvas.drawRect(rect, border);
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) =>
      window != old.window || palette != old.palette;
}

/// The week page before it can draw, in its own shape (owner 2026-10-21:
/// "the old UI shows until the new loads; we need to update the shell
/// loading to reflect the new pages — no old layouts or things should be
/// displayed"): its header, then on a phone the week's timeline with its
/// games' rows ([SkeletonLayout.weekField]), wider each kickoff's heading
/// over its rows ([SkeletonLayout.weekSlots]). A screen of it, still, in the
/// page's column; like any block it gives up after its deadline, with the
/// gate's retry.
class _WeekPlaceholder extends StatelessWidget {
  const _WeekPlaceholder({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => LoadingSurface(
    label: 'This week',
    identity: 'week-shell',
    height: MediaQuery.sizeOf(context).height,
    layout: QCompact.of(context)
        ? SkeletonLayout.weekField
        : SkeletonLayout.weekSlots,
    card: false,
    animate: false,
    onRetry: onRetry,
  );
}
