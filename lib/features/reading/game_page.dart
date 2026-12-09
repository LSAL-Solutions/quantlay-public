import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';

import '../demo/demo_panel.dart' show DemoAnchor, DemoInsets;
import '../../layout/compact_layout.dart';
import '../../widgets/conversation_dock.dart' show ConversationDock;
import '../../layout/page_format.dart';
import '../../layout/spacing.dart';
import '../../theme.dart';
import '../../widgets/scroll_field.dart' show QPagePhysics;
import '../../widgets/quantlay_footer.dart';
import '../../widgets/section_tabs.dart';
import '../../widgets/side_sheet.dart';
import '../landing/hero_card.dart' show HeroCardFrame, HeroCardReading;
import '../live/espn_game_sheet.dart' show EspnGameSheetBuilder;
import 'live_game_sheet.dart';
import '../venue/game_hero_header.dart';
import 'reading_sections.dart' show teamName;
import '../explorer/explorer_bundle.dart' show ExplorerMember, GameIdentity;
import '../explorer/explorer_controller.dart';
import '../commands/command.dart';
import '../loading/load_model.dart';
import '../loading/loading_surface.dart';
import 'game_reading.dart';
import 'game_markets.dart';
import 'game_read_view.dart';
import 'game_reading_repository.dart';
import 'game_tabs.dart';
import 'live_tab.dart';
import 'reading_marks.dart';
import 'reading_model.dart';
import 'past_games.dart';
import 'player_lines.dart';
import 'prop_groups.dart';
import 'settled.dart';
import '../live/game_result.dart';
import '../live/live_feed.dart';
import '../live/live_game.dart';
import '../live/live_now.dart';
import 'what_if_sheet.dart';

/// The game: tonight's reading of the explorer's game in four tabs
/// (Overview, Props, Flow, Teams), under the game's scene header. A prop
/// opens its detail (pushed on a phone, docked beside the list on wider
/// screens); the What if… sheet asks a prop in a scene from tonight's sims.
/// How to read a game page, one rule a row, each with its figure.
const gameGuideRows = [
  QCompactGuideRow(
    title: 'Counted in 100',
    copy: 'Every number counts simulated games: “70 in 100” means it happened in 70 of every 100 sims of tonight’s game.',
    figure: QFlowFigure.perHundred,
  ),
  QCompactGuideRow(
    title: 'Words travel with the number',
    copy:
        'Strong lean: 70 or more in 100. Lean: 55 to 69. Close call: 45 to 54.',
    figure: QFlowFigure.chanceScale,
  ),
  QCompactGuideRow(
    title: 'Twenty dots',
    copy: 'Each dot is 5 of 100 sims. Count the dots past the line.',
    figure: QFlowFigure.dottedFigures,
  ),
  QCompactGuideRow(
    title: 'The line',
    copy: 'The books’ main line says where a number sits. No prices, no “edge” math.',
    figure: QFlowFigure.lineAcross,
  ),
  QCompactGuideRow(
    title: 'Alternate lines',
    copy: 'Every line the books offer, one dot each on a curve: how many of 100 sims go over at that line. The main line is ringed.',
    figure: QFlowFigure.overCurve,
  ),
  QCompactGuideRow(
    title: 'His past, apart',
    copy: 'Splits are his past games, never mixed with tonight’s sims. The watch list is never folded into a chance.',
    figure: QFlowFigure.pregameBars,
  ),
];

const forecastGuideRows = [
  QCompactGuideRow(
    title: 'Out of 100',
    copy: 'Read 70/100 on the same scale as 30/100. A dash means no number is available.',
    figure: QFlowFigure.perHundred,
  ),
  QCompactGuideRow(
    title: 'The range',
    copy: 'The middle and wider ranges show the spread of possible outcomes. The markers show the supplied quantiles.',
    figure: QFlowFigure.playerRange,
  ),
  QCompactGuideRow(
    title: 'Player lines',
    copy: 'The count is ready with the game. Open Props or a player to load the detailed lines.',
    figure: QFlowFigure.roster,
  ),
];

class GameReadingPage extends StatefulWidget {
  const GameReadingPage({
    super.key,
    required this.model,
    required this.explorer,
    this.onOpenGame,
    this.onOpenWeek,
    this.weekTracker,
    this.memberOf,
  });
  final GameReadingModel model;
  final ExplorerController explorer;

  /// The week's strip as the week page shows it: a live tracker of the
  /// week's games at the head of the Overview, a final opening on its own
  /// settled page. None while the feed serves no week.
  final Widget? weekTracker;

  /// Opens another game on this page (the week control's list of this
  /// week's and past weeks' games).
  final ValueChanged<String>? onOpenGame;

  /// The week's own page, from the WEEK control over the title.
  final VoidCallback? onOpenWeek;

  /// The season schedule's entry for a game, any week: what the header
  /// draws a game by when it has no card (a saved game of an earlier week).
  final ExplorerMember? Function(String gameId)? memberOf;

  @override
  State<GameReadingPage> createState() => _GameReadingPageState();
}

class _GameReadingPageState extends State<GameReadingPage> {
  final scroll = ScrollController();

  /// The phone's scene band (owner 2026-10-13: "the scene header … move to
  /// top where the nav … hides"): the scene's natural height as measured,
  /// and how far the band has shrunk of how far it can, as last laid out.
  double? _sceneExtent;
  double _bandShrink = 0, _bandRange = 0;

  /// The hero header's key: the demo's step on a game lights it.
  final _heroKey = GlobalKey();

  /// The market groups the reader has on (none: every group).
  Set<PropGroup> groupsOn = const {};

  /// The game's markets, filed as the books file them, kept while the
  /// sims, the catalog and the reading stand ([GameMarkets.file]).
  (List<Object?>, GameMarkets)? _markets;
  GameMarkets markets(GameReading r) {
    final m = explorer.market;
    final key = <Object?>[m.population, m.catalog, m.catalogAvailable, r];
    final memo = _markets;
    if (memo != null &&
        memo.$1.length == key.length &&
        [for (var i = 0; i < key.length; i++) identical(memo.$1[i], key[i])]
            .every((same) => same)) {
      return memo.$2;
    }
    final out = GameMarkets.file(explorer, r);
    _markets = (key, out);
    return out;
  }

  /// The sims or the prices arrived: the markets list counts again.
  void _marketChanged() {
    // The badge is visible on every tab, so it must follow the same source
    // as the list even when Props is not selected.
    if (mounted) setState(() {});
  }

  (GameReading, String?, String?)? _propsRequested;
  (GameReading, String?, String?)? _propsLoading;
  String? _propsError;

  (GameReading, String?, String?) _propsKey(
    GameReading reading,
    LiveFeedRepository? feed,
  ) => (
    reading,
    reading.isMarginal ? null : explorer.market.bundle?.snapshotKey,
    reading.isMarginal ? null : feed?.catalogRevision(reading.gameId),
  );

  bool _propsReady(GameReading reading, LiveFeedRepository? feed) {
    if (reading.isMarginal) return reading.propsLoaded;
    final market = explorer.market;
    return _propsLoading != _propsKey(reading, feed) &&
        !market.loading &&
        market.population?.bundle.member.gameId == reading.gameId &&
        (!(feed?.hasCatalog(reading.gameId) ?? false) ||
            (market.catalog?.gameId == reading.gameId &&
                market.catalog?.revision ==
                    feed?.catalogRevision(reading.gameId)));
  }

  int? _propsCount(GameReading? reading, LiveFeedRepository? feed) {
    if (reading == null) return model.propsCount;
    if (_propsReady(reading, feed)) {
      final filed = markets(reading);
      return PropGroup.values.fold<int>(
        0,
        (count, group) => count + filed.count(group),
      );
    }
    // The Props tab lists only the players the books price (owner 2026-10-14): a forecast's count of them, before
    // its rows load, so the badge never jumps.
    return feed?.propsCountFor(
          reading.gameId,
          forecastDigest: reading.forecastDigest,
        ) ??
        (reading.isMarginal ? reading.lineCoverage?.props : null) ??
        reading.propsCount ??
        model.propsCount;
  }

  /// Only opening Props asks for its large legacy artifacts. All of its
  /// dependencies finish before the list and badge change together.
  void _prepareProps(GameReading reading, LiveFeedRepository? feed) {
    if (reading.isMarginal && reading.propsLoaded) return;
    final key = _propsKey(reading, feed);
    if (_propsRequested == key) return;
    _propsRequested = _propsLoading = key;
    _propsError = null;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted ||
          _propsRequested != key ||
          model.reading?.value != reading) {
        return;
      }
      try {
        if (reading.isMarginal) {
          await model.ensureProps();
          return;
        }
        if (explorer.market.bundle == null) {
          throw const FormatException(
            'The game’s lines are not available yet.',
          );
        }
        explorer.market.wantPrices();
        await Future.wait([
          explorer.market.load(),
          _readPrices(feed, reading.gameId),
        ]);
      } catch (_) {
        if (mounted && _propsRequested == key) {
          _propsError = 'The game’s lines could not be loaded.';
        }
      } finally {
        if (mounted && _propsRequested == key) {
          setState(() => _propsLoading = null);
        }
      }
    });
  }

  GameReadingModel get model => widget.model;
  ExplorerController get explorer => widget.explorer;

  static const _captions = {
    GameTab.overview: 'Who wins, where the edge is, and what swings it.',
    GameTab.props: 'Every player line, strongest lean first.',
    GameTab.matchup:
        'How the game might go, and each offense against the other defense.',
    GameTab.players: 'Every player with a line tonight, and his sheet.',
    GameTab.read: 'The Desk’s write-up of this game, every number from it.',
  };

  /// While the game is in play, the Overview's place is the Live tab.
  static const _liveCaption =
      'The game as it stands, and the sims rerun from this spot.';

  /// While the game is in play, the Props tab's player lines are rerun too.
  static const _liveProps =
      'Every player line rerun from this spot, beside its count before '
      'kickoff; the books’ other markets as the sims saw them before kickoff.';

  /// Once the game is final: the same tabs, read back against what happened.
  static const _settledCaptions = {
    GameTab.overview: 'How it ended, beside what the sims said.',
    GameTab.props: 'Every player line and how it settled.',
    GameTab.matchup:
        'The scripts the sims saw, the one the game took, and each side.',
    GameTab.players: 'Every player’s lines, and how they settled.',
    GameTab.read: 'The Desk’s write-up of this game, every number from it.',
  };

  @override
  void initState() {
    super.initState();
    explorer.market.addListener(_marketChanged);
  }

  @override
  void dispose() {
    explorer.market.removeListener(_marketChanged);
    scroll.dispose();
    super.dispose();
  }

  /// The Overview's first card: who wins before kickoff and once it is over;
  /// while the game is played, ESPN's box score in its place (owner
  /// 2026-10-15: "for live we need to pull box score from espn and display
  /// that instead of this"), the before-kickoff card standing in until ESPN
  /// answers, and wherever ESPN has nothing for the game.
  Widget _lead(
    GameReading r, {
    required GameResult result,
    required bool wide,
    required bool live,
  }) => !live
      ? _whoWins(r, result: result, wide: wide)
      : EspnGameSheetBuilder(
          gameId: r.gameId,
          builder: (context, sheet) => sheet == null || sheet.state == 'pre'
              ? _whoWins(r, result: result, wide: wide)
              : LiveGameSheet(gameId: r.gameId, sheet: sheet),
        );

  /// The game's numbers, first in the Overview (owner 2026-10-13: "move the
  /// bottom pieces under the overview section as the first part"): who wins
  /// in one number and one bar, the likely score and the total, read before
  /// kickoff, then the strongest calls, each opening its line, on the
  /// landing card's paper.
  Widget _whoWins(
    GameReading r, {
    required GameResult result,
    required bool wide,
  }) => HeroCardFrame(
    card: true,
    child: DemoAnchor(
      id: 'who-wins',
      child: HeroCardReading(
        reading: r,
        started: result.live || result.over,
        // Wider than a phone, the calls beside the numbers (owner 2026-10-22:
        // the card "is unnecessarily wide").
        beside: !QCompact.of(context),
        onCall: (p) => _openProp(p.id, r, wide: wide),
      ),
    ),
  );

  /// Where the scene, let go part way into its band, comes to rest: whole
  /// or the band ([QCompactChromeFollow] settles the chrome before it).
  double? _bandRest(double y) {
    if (_bandShrink <= 0 || _bandShrink >= _bandRange) return null;
    return _bandShrink < _bandRange / 2
        ? y - _bandShrink
        : y + _bandRange - _bandShrink;
  }

  /// The game the header draws: its card, or, for a game the backend reads
  /// without one (a saved or unpublished game), its place in the week's
  /// schedule, which is all the scene and the split need.
  GameIdentity? get _identity =>
      explorer.cardIdentity ??
      switch (explorer.publishedMember(model.gameId) ??
          widget.memberOf?.call(model.gameId)) {
        final member? => ScheduledGameIdentity(member),
        null => null,
      };

  /// The phone's hero: the scene and the split, pinned once it reaches the
  /// top and shrinking into the band as the page scrolls on, the page's
  /// side margins easing out so the band runs edge to edge where the nav
  /// bar was.
  /// The page's own row on the full-bleed scene's sky (owner 2026-10-17's
  /// mock): the week, as the control it is, at its start and the page's
  /// help at its end, in the sky's ink. The scene and the week's strip name
  /// both teams, so the matchup is not said again (owner 2026-10-12); the
  /// heading stays for a screen reader.
  Widget _sceneHead(
    BuildContext context, {
    required String title,
    required GameReading? reading,
    required Color start,
    required Color end,
  }) {
    // The week, from the reading or, before one is published, the game's
    // own identity: the row reads the same in every state.
    final week =
        reading?.week ??
        explorer.cardIdentity?.week ??
        explorer.publishedMember(model.gameId)?.week;
    return Row(
      children: [
        Semantics(
          header: true,
          headingLevel: 1,
          label: title,
          child: const SizedBox.shrink(),
        ),
        if (reading != null && widget.onOpenGame != null)
          PastGamesControl(
            week: reading.week,
            readings: model.repository,
            explorer: explorer,
            onOpen: widget.onOpenGame!,
            onWeek: widget.onOpenWeek,
            ink: start,
          )
        else if (week != null && week > 0)
          Text(
            'WEEK $week',
            style: context.qlType[QTypeRole.scenePlace].copyWith(color: start),
          ),
        const Spacer(),
        QCompactInfoButton(onPressed: _guide, color: end),
      ],
    );
  }

  Widget _band(
    GameReading? reading, {
    required GameResult result,
    LiveGameState? live,
    Widget Function(BuildContext context, Color start, Color end)? head,
  }) {
    final bundle = _identity;
    // A game in play wears its taller scene, which holds its field (the
    // header's own rule): its header waits, and first lands, at that height,
    // so nothing under it moves when it comes.
    final playing = live?.inPlay ?? false;
    if (bundle == null) {
      return SliverToBoxAdapter(
        child: GameHeroHeader.loading(bleed: true, live: playing),
      );
    }
    final score = result.live || result.over ? result.score : null;
    final status = score == null
        ? null
        : score.status.trim().isNotEmpty
        ? score.status
        : (result.over ? 'Final' : 'Live');
    return SliverPersistentHeader(
      pinned: true,
      delegate: _SceneBand(
        extent:
            (_sceneExtent ??
                (playing
                    ? QuantlayHeroHeaderTheme.liveHeight
                    : QuantlayHeroHeaderTheme.bleedHeight)) +
            GameHeroHeader.splitHeight,
        onShrink: (shrink, range) {
          _bandShrink = shrink;
          _bandRange = range;
        },
        builder: (context, t) {
          final hero = KeyedSubtree(
              key: _heroKey,
              child: DemoAnchor(
                id: 'game-header',
                child: GameHeroHeader(
                  bundle: bundle,
                  assets: explorer.repository.assets,
                  awayName: reading == null
                      ? null
                      : teamName(reading, reading.away),
                  homeName: reading == null
                      ? null
                      : teamName(reading, reading.home),
                  awayScore: score?.awayScore,
                  homeScore: score?.homeScore,
                  possession: live == null || !live.inPlay
                      ? null
                      : possessionTeam(
                          live.possession,
                          home: bundle.homeCode,
                          away: bundle.awayCode,
                        ),
                  collapse: t,
                  status: status,
                  over: result.over,
                  sceneExtent: _sceneExtent,
                  onSceneHeight: (h) {
                    if (mounted && _sceneExtent != h) {
                      setState(() => _sceneExtent = h);
                    }
                  },
                  // The scene full bleed, the page's row on its sky (owner
                  // 2026-10-17: "a full bleed"; 2026-10-22: the redesign "was
                  // for both mobile and desktop"), its words on the page's
                  // column.
                  bleed: true,
                  head: head,
                ),
              ),
            );
          return hero;
        },
      ),
    );
  }

  /// The game's book lines for the markets list: the feed's catalog for
  /// the game, handed to the market once per revision (the old Games list
  /// did this; a phone reads it only once the list is up).
  String? _pricesAsked;
  Future<void> _readPrices(LiveFeedRepository? feed, String gameId) async {
    if (feed == null || !feed.hasCatalog(gameId)) return;
    final revision = feed.catalogRevision(gameId);
    final ask = '$gameId|$revision';
    if (_pricesAsked == ask && explorer.market.catalog?.gameId == gameId) {
      return;
    }
    _pricesAsked = ask;
    final catalog = await feed.catalogFor(gameId);
    if (!mounted ||
        _pricesAsked != ask ||
        model.gameId != gameId ||
        feed.catalogRevision(gameId) != revision) {
      return;
    }
    if (catalog == null) {
      throw const FormatException('The book lines are unavailable.');
    }
    explorer.market.acceptCatalog(catalog);
    explorer.market.refreshCatalog();
  }

  /// A prop asked from the week's finder: its group on and open on the
  /// Props tab, and the prop opened, one frame after the reading draws.
  void _answerProp(GameReading? reading, {required bool wide}) {
    if (reading == null || model.askedProp == null) return;
    if (reading.isMarginal && !reading.propsLoaded) {
      _prepareProps(reading, null);
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final prop = reading.prop(model.takeProp(reading) ?? '');
      if (prop == null) return;
      setState(() => groupsOn = {PropGroup.of(prop)});
      model.show(GameTab.props);
      _openProp(prop.id, reading, wide: wide);
    });
  }

  /// A prop tapped anywhere opens its player's sheet on that line.
  void _openProp(String id, GameReading reading, {required bool wide}) {
    final prop = reading.prop(id);
    if (prop == null) return;
    model.openProp(id);
    _openPlayer(prop.player, reading, wide: wide, line: prop);
  }

  /// A player's sheet: on [line] when given, else on his strongest line,
  /// else (no line posted for him yet) his evidence and his other markets.
  /// The site's side sheet on a wide screen, a page on a phone.
  void _openPlayer(
    ReadingPlayer player,
    GameReading reading, {
    required bool wide,
    ReadingProp? line,
  }) {
    final initial =
        line ??
        reading.props.where((p) => p.player.id == player.id).firstOrNull;
    if (line == null && initial != null) model.openProp(initial.id);
    if (wide) {
      showQuantlaySideSheet<void>(
        context,
        label: player.name,
        kicker: [
          reading.teams[player.team]?.name ?? player.team,
          ?player.position,
        ].join(' · '),
        // The sheet is the player's: its bars wear his team's colour, the
        // game's colours set again since the sheet stands outside the page.
        builder: (sheet) => QuantlayBarTokens.scope(
          sheet,
          away: reading.away,
          home: reading.home,
          child: QuantlayTeamBars(
            team: player.team,
            child: ListenableBuilder(
              listenable: model,
              builder: (context, _) {
                // Another game chosen under the sheet: the sheet leaves with its
                // game.
                if (model.gameId != reading.gameId) {
                  _leave(context);
                  return const SizedBox.shrink();
                }
                final chosen = reading.prop(model.propId ?? '');
                return PlayerLines(
                  reading: reading,
                  player: player,
                  prop: chosen != null && chosen.player.id == player.id
                      ? chosen
                      : initial,
                  explorer: explorer,
                  onSelect: model.openProp,
                  named: false,
                );
              },
            ),
          ),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      quantlayRoute<void>(
        context,
        builder: (_) => _PlayerPage(
          model: model,
          reading: reading,
          player: player,
          initial: initial,
          explorer: explorer,
        ),
      ),
    );
  }

  /// A What if… asked before the page was here: the sheet opens on the
  /// game's featured prop once the reading has come, one frame after it
  /// draws. A game with no player lines shows its Props tab instead.
  void _answerWhatIf(GameReading? reading, LoadModel<GameReading>? load) {
    if (!model.whatIfAsked) return;
    if (reading == null) {
      if (load?.failed ?? false) model.dropWhatIf();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !model.takeWhatIf(reading)) return;
      final featured = [
        for (final id in reading.game.featured) ?reading.prop(id),
      ];
      final prop = featured.isNotEmpty
          ? featured.first
          : reading.props.isEmpty
          ? null
          : reading.props.first;
      if (prop == null) {
        model.show(GameTab.props);
        return;
      }
      showWhatIfSheet(
        context,
        reading: reading,
        prop: prop,
        explorer: explorer,
      );
    });
  }

  /// The game page's ⓘ: the site's illustrated guide, a figure beside each
  /// rule (owner 2026-09-29: "info icons … the format with icons … a token
  /// theme"; the rows wear [QuantlayInfoTokens]).
  void _guide() => showQuantlayInfoGuide(
    context,
    title: 'How to read this game',
    rows: model.reading?.value?.isMarginal == true
        ? forecastGuideRows
        : gameGuideRows,
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final load = model.reading;
        // While the game's forecast source resolves there is no read yet:
        // the page stands in its own shape, never blank (owner 2026-10-21:
        // "the old UI shows until the new loads"), and says so if the
        // source is turned away.
        if (load == null) {
          return ListenableBuilder(
            listenable: explorer,
            builder: (context, _) => _scoped(context, null, null),
          );
        }
        return ListenableBuilder(
          listenable: Listenable.merge([load, load.load]),
          builder: (context, _) => _scoped(context, load.value, load),
        );
      },
    );
  }

  /// The page, the bars that set one team against the other in the two
  /// teams' own colours on their game's page (owner 2026-10-08).
  Widget _scoped(
    BuildContext context,
    GameReading? reading,
    LoadModel<GameReading>? load,
  ) {
    final page = _page(context, reading, load);
    final away = reading?.away ?? explorer.cardIdentity?.awayCode;
    final home = reading?.home ?? explorer.cardIdentity?.homeCode;
    if (away == null || home == null) return page;
    return QuantlayBarTokens.scope(
      context,
      away: away,
      home: home,
      child: page,
    );
  }

  /// [load] is none while the game's forecast source resolves.
  Widget _page(
    BuildContext context,
    GameReading? reading,
    LoadModel<GameReading>? load,
  ) {
    _answerWhatIf(reading, load);
    final compact = QCompact.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final wide = !compact && width >= 1100;
    _answerProp(reading, wide: wide);
    final title = reading == null
        ? (explorer.cardIdentity == null
              ? 'The game'
              : '${explorer.cardIdentity!.awayCode} @ ${explorer.cardIdentity!.homeCode}')
        : '${reading.away} @ ${reading.home}';
    // The feed calls the final; the settlement follows it with the box
    // score. Either makes the page the settled game's.
    final result = GameResult.read(context, model.gameId);
    // The live pipeline's own word on the game (the feed's `live` entry):
    // in play until its final, when the settled Overview returns.
    final feed = QuantlayLiveScope.maybeOf(context);
    final live = feed == null || feed.preview
        ? null
        : feed.liveFor(model.gameId);
    final marginalLive = live?.sourceKind == 'tensorlens_marginal';
    final over =
        reading?.settlement != null ||
        result.over ||
        live?.phase == LivePhase.finalScore;
    final inPlay = !over && (result.live || (live?.inPlay ?? false));
    final tabs = SectionTabs(
      labels: [for (final t in GameTab.values) t.labelFor(live: inPlay)],
      leading: {
        if (inPlay)
          GameTab.overview.index: LivePip(
            color: QuantlayReadingColors.of(context).over,
          ),
      },
      // Props with the count of its lines (owner 2026-10-05, "Props 212"):
      // the Props tab's own groups, summed.
      counts: {GameTab.props.index: ?_propsCount(reading, feed)},
      index: model.tab.index,
      onChanged: (i) => model.show(GameTab.values[i]),
      caption: inPlay && marginalLive && model.tab == GameTab.overview
          ? 'The game as it stands, beside the saved pregame reading.'
          : inPlay && marginalLive && model.tab == GameTab.props
          ? 'Every player line now, beside its number before kickoff.'
          : reading?.isMarginal == true
          ? switch (model.tab) {
              GameTab.props => 'Every available player line.',
              GameTab.players => 'Player forecasts and their ranges.',
              _ => _captions[model.tab]!,
            }
          : inPlay && model.tab == GameTab.overview
          ? _liveCaption
          : inPlay && model.tab == GameTab.props
          ? _liveProps
          : (over ? _settledCaptions : _captions)[model.tab]!,
    );
    final body = <Widget>[];
    if (reading == null) {
      body.add(
        SliverToBoxAdapter(child: QPageFrame(child: _state(context, load))),
      );
    } else {
      body.addAll(
        _tab(
          context,
          reading,
          wide: wide,
          result: result,
          inPlay: inPlay,
          marginalLive: marginalLive,
        ),
      );
    }
    final slivers = <Widget>[
      // Room for the phone's chrome, which gives way over the scene.
      if (compact) const SliverToBoxAdapter(child: QCompactChromeRoom()),
      // The same scene on every width (owner 2026-10-14: "make sure all these
      // changes carry over to desktop and ipad"; 2026-10-22: the redesign
      // "was for both mobile and desktop"): full bleed, the week and the help
      // on its sky, pinned and closing into its band as the page scrolls on.
      _band(
        reading,
        result: result,
        live: live,
        head: (context, start, end) => _sceneHead(
          context,
          title: title,
          reading: reading,
          start: start,
          end: end,
        ),
      ),
      SliverToBoxAdapter(
        child: QPageFrame(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: context.qlSpacing.vertical(QSpace.snug)),
              tabs,
            ],
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: SizedBox(height: context.qlSpacing.vertical(QSpace.roomy)),
      ),
      ...body,
      // FIXTURE, debug builds only (owner 2026-10-13: "add some fixture data
      // for now to test it"): a game whose reading is not published has too
      // little page to scroll its header closed, so a phone gets rows of
      // filler under it (never under the page's placeholder, which is a
      // screen of its own). Remove once the band is signed off.
      if (kDebugMode && compact && reading == null && !_onItsWay(load))
        SliverToBoxAdapter(child: QPageFrame(child: _scrollFixture(context))),
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.only(
            top: context.qlSpacing.vertical(QSpace.section),
          ),
          child: const QuantlayFooter(),
        ),
      ),
      SliverToBoxAdapter(
        // Wide: the floating composer's room beneath the footer, as the
        // week's page keeps it.
        child: SizedBox(
          height: compact
              ? QCompactScrollViewport.tail(context)
              : ConversationDock.footerSpace(context),
        ),
      ),
    ];
    final view = QCompactScrollViewport(
      child: CustomScrollView(
        key: const ValueKey('game-reading-scroll'),
        controller: scroll,
        physics: const QPagePhysics(),
        slivers: slivers,
      ),
    );
    // The scene band pins in the scroll itself, under the masthead (a phone's
    // under the chrome it takes the place of); the demo stops what it lights
    // below it. A phone's chrome follows the page one to one until it is
    // gone, and comes back only at the top.
    return QCompactChromeFollow(
      controller: scroll,
      rest: _bandRest,
      child: DemoInsets(
        top: (_) => _bandShrink > 0 ? QuantlayHeroHeaderTheme.bandHeight : 0,
        child: view,
      ),
    );
  }

  /// FIXTURE (debug builds only): filler rows that give an unpublished game
  /// room to scroll its header closed.
  Widget _scrollFixture(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: context.qlSpacing.vertical(QSpace.roomy)),
    child: QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.snug,
      children: [
        for (var i = 1; i <= 8; i++)
          DecoratedBox(
            decoration: BoxDecoration(
              color: QuantlaySurfaces.of(context).tile,
              borderRadius: BorderRadius.circular(QuantlaySurfaces.tileRadius),
            ),
            child: SizedBox(
              height: 96,
              child: Center(
                child: Text(
                  'Fixture row $i · debug only',
                  style: context.qlType.caption,
                ),
              ),
            ),
          ),
      ],
    ),
  );

  /// Before the reading is here: loading, waiting for it to be published,
  /// or a failed read with its retry.
  Widget _state(BuildContext context, LoadModel<GameReading>? load) {
    final type = context.qlType;
    final failure = switch (load?.load.result) {
      Failure<GameReading>(:final error) => error,
      _ => load?.publicationFailure,
    };
    if (failure is ReadingNotPublished || failure is ReadingNotCurrent) {
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: QColumn(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          gap: QSpace.tight,
          children: [
            Text('Waiting', style: type.label),
            Text(
              failure is ReadingNotCurrent
                  ? 'This game’s forecast was just saved again; its reading follows it.'
                  : 'The reading for this game is not published yet. It follows the game’s saved forecast.',
              style: type.body,
            ),
          ],
        ),
      );
    }
    // The tab's own opening while the reading comes (owner 2026-10-21: "the
    // old UI shows until the new loads … no old layouts"): a screen of the
    // Overview's, its who-wins card first; another tab's rows. A source
    // turned away, or a read that failed, says so with its retry.
    final error = load == null
        ? explorer.error
        : load.failed
        ? load.load.message
        : null;
    return LoadingSurface(
      label: 'This game',
      height: MediaQuery.sizeOf(context).height,
      layout: model.tab == GameTab.overview
          ? SkeletonLayout.overview
          : SkeletonLayout.rows,
      card: model.tab != GameTab.overview,
      error: error,
      onRetry: error == null
          ? null
          : load == null
          ? explorer.retry
          : () => load.retry(),
    );
  }

  /// The reading is on its way: neither its forecast source nor its read
  /// has been turned away, and it is not waiting to be published. The
  /// page's placeholder stands in its place.
  bool _onItsWay(LoadModel<GameReading>? load) =>
      load == null ? explorer.error == null : !load.failed;

  List<Widget> _tab(
    BuildContext context,
    GameReading r, {
    required bool wide,
    required GameResult result,
    bool inPlay = false,
    bool marginalLive = false,
  }) {
    Widget framed(Widget child) =>
        SliverToBoxAdapter(child: QPageFrame(child: child));
    void open(String id) => _openProp(id, r, wide: wide);
    final settled = r.settlement;
    switch (model.tab) {
      case GameTab.overview when inPlay && (!r.isMarginal || marginalLive):
        // The game in play: ESPN's box score, the Live tab, then the week's
        // strip as the Overview carries it.
        final gap = context.qlSpacing.vertical(QSpace.roomy);
        return [
          framed(_lead(r, result: result, wide: wide, live: true)),
          SliverToBoxAdapter(child: SizedBox(height: gap)),
          framed(
            LiveTab(
              reading: r,
              wide: wide,
              result: result,
              onOpenProp: open,
              onShow: model.show,
              // The page's header carries the score (see _hero).
              scoreAbove:
                  explorer.cardIdentity != null &&
                  result.score != null &&
                  (result.live || result.over),
            ),
          ),
          if (widget.weekTracker case final tracker?) ...[
            SliverToBoxAdapter(child: SizedBox(height: gap)),
            framed(tracker),
          ],
        ];
      case GameTab.overview:
        final gap = context.qlSpacing.vertical(QSpace.roomy);
        // The props to watch come with the reading (the old reading carried them inline): the Overview never reads every
        // player row, which on a phone was the 1.1 MB that killed the page (2026-10-15).
        return [
          framed(_lead(r, result: result, wide: wide, live: result.live)),
          SliverToBoxAdapter(child: SizedBox(height: gap)),
          // A settled game then tells how it ended; the reading follows as
          // the sims saw it before kickoff.
          if (settled != null)
            framed(SettledSummary(reading: r, settlement: settled))
          else if (result.over)
            framed(SettlingNotice(reading: r, result: result))
          else if (result.live)
            framed(LiveNotice(reading: r, result: result)),
          if (settled != null || result.over || result.live)
            SliverToBoxAdapter(child: SizedBox(height: gap)),
          if (widget.weekTracker case final tracker?) ...[
            framed(tracker),
            SliverToBoxAdapter(child: SizedBox(height: gap)),
          ],
          framed(
            OverviewTab(
              reading: r,
              wide: wide,
              onOpenProp: open,
              onShow: model.show,
            ),
          ),
        ];
      case GameTab.matchup:
        return [framed(MatchupTab(reading: r, wide: wide, onOpenProp: open))];
      case GameTab.read:
        final reads = model.reads;
        if (reads == null) return const [];
        final report = GameReadTab(
          reading: r,
          repository: reads,
          onOpenProp: open,
          onOpenPlayer: (player) => _openPlayer(player, r, wide: wide),
          onNumbers: () => model.show(GameTab.overview),
          asOf: model.reportAsOf,
          onChoose: model.chooseReport,
        );
        // The report sets its own column and, wider, the rail beside it
        // (ResearchArticle), in line with the tabs.
        return [framed(report)];
      case GameTab.players:
        if (r.isMarginal && !r.propsLoaded) {
          _prepareProps(r, null);
          return [
            framed(
              LoadingSurface(
                label: 'Player lines',
                height: 240,
                layout: SkeletonLayout.rows,
                error: _propsError,
                onRetry: _propsError == null
                    ? null
                    : () => setState(() {
                        _propsRequested = null;
                        _propsError = null;
                      }),
              ),
            ),
          ];
        }
        return [
          framed(
            PlayersTab(
              reading: r,
              onOpen: (player) => _openPlayer(player, r, wide: wide),
            ),
          ),
        ];
      case GameTab.props:
        // Every market the books offer on the game, counted in tonight's
        // sims, filed as the books file them (owner 2026-09-29): the sims
        // and the book lines are read once the list is up.
        final feed = QuantlayLiveScope.maybeOf(context);
        _prepareProps(r, feed);
        if (!_propsReady(r, feed)) {
          final error = _propsError ?? explorer.market.error;
          return [
            framed(
              LoadingSurface(
                label: 'Loading props',
                height: 240,
                layout: SkeletonLayout.rows,
                error: error,
                onRetry: error == null
                    ? null
                    : () => setState(() {
                        _propsRequested = null;
                        _propsError = null;
                      }),
              ),
            ),
          ];
        }
        final filed = markets(r);
        final chips = [
          for (final g in PropGroup.values)
            if (filed.count(g) > 0) g,
        ];
        final on = {
          for (final g in groupsOn)
            if (filed.count(g) > 0) g,
        };
        final shown = [
          for (final g in chips)
            if (on.isEmpty || on.contains(g)) g,
        ];
        final gap = context.qlSpacing.vertical(QSpace.tight);
        final filter = framed(
          PropGroupBar(
            groups: chips,
            counts: {for (final g in chips) g: filed.count(g)},
            selected: on,
            onChanged: (next) => setState(() => groupsOn = next),
          ),
        );
        if (shown.isEmpty) {
          return [
            filter,
            framed(
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: SizedBox(
                  width: double.infinity,
                  child: Text(
                    'This game’s lines aren’t in our odds yet.',
                    style: context.qlType.body,
                  ),
                ),
              ),
            ),
          ];
        }
        // A category: its heading, the game's lines grid where it heads the
        // game lines, then each sub-market's name over its card of rows.
        bool hasLines(PropGroup g) =>
            g == PropGroup.gameLines && filed.gameLines.isNotEmpty;
        int categoryLength(PropGroup g) =>
            1 + (hasLines(g) ? 1 : 0) + filed.cards(g).length;
        Widget categoryItem(PropGroup g, int index) {
          if (index == 0) {
            return PropGroupHeading(group: g, count: filed.count(g));
          }
          if (index == 1 && hasLines(g)) {
            return GameLinesTable(reading: r, ladders: filed.gameLines);
          }
          final s = filed.cards(g)[index - (hasLines(g) ? 2 : 1)];
          return QColumn(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            gap: QSpace.hair,
            children: [
              Text(s.label, style: context.qlType.label),
              // While the game is in play its player lines carry their
              // live counts; before kickoff the card is as it was.
              if (r.isMarginal && !marginalLive)
                MarketSectionCard(section: s, reading: r, onOpenProp: open)
              else
                LiveNowBuilder(
                  gameId: r.gameId,
                  builder: (context, live) => MarketSectionCard(
                    section: s,
                    reading: r,
                    onOpenProp: open,
                    live:
                        !r.isMarginal ||
                            (live?.entry.sourceKind == 'tensorlens_marginal' &&
                                live?.summary?.isMarginal == true)
                        ? live?.summary
                        : null,
                  ),
                ),
            ],
          );
        }
        List<Widget> category(PropGroup g) => [
          for (var i = 0; i < categoryLength(g); i++) categoryItem(g, i),
        ];
        if (wide) {
          // Two columns on a wide page (owner 2026-10-05, the desktop's
          // wide formatting): the markets in reading order, down the left
          // then the right, split at half their rows; a category's heading
          // stays with its first market.
          final units = <({double rows, List<Widget> parts})>[];
          for (final g in shown) {
            final parts = category(g);
            final sections = filed.cards(g);
            final lines =
                g == PropGroup.gameLines && filed.gameLines.isNotEmpty;
            final lead = lines ? 2 : 1;
            final first = [...parts.take(lead)];
            var rows = lines ? 9.0 : 1.0;
            if (sections.isNotEmpty) {
              first.add(parts[lead]);
              rows += sections.first.count + 1;
            }
            units.add((rows: rows, parts: first));
            for (var k = 1; k < sections.length; k++) {
              units.add((
                rows: sections[k].count + 1.0,
                parts: [parts[lead + k]],
              ));
            }
          }
          final total = units.fold(0.0, (n, u) => n + u.rows);
          final left = <Widget>[], right = <Widget>[];
          var run = 0.0;
          for (final u in units) {
            (run < total / 2 ? left : right).addAll(u.parts);
            run += u.rows;
          }
          Widget column(List<Widget> c) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap,
            children: c,
          );
          final list = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: context.qlSpacing.horizontal(QSpace.section),
            children: [
              Expanded(child: column(left)),
              Expanded(child: column(right)),
            ],
          );
          // A prop opens its player's side sheet.
          return [
            filter,
            SliverToBoxAdapter(child: SizedBox(height: gap)),
            framed(list),
          ];
        }
        return [
          filter,
          SliverToBoxAdapter(child: SizedBox(height: gap)),
          // Each piece is built as it comes into view (phone memory).
          for (final g in shown)
            SliverPadding(
              padding: EdgeInsets.symmetric(
                horizontal: context.qlSpacing.horizontal(QSpace.base),
              ),
              sliver: SliverList.separated(
                itemCount: categoryLength(g),
                separatorBuilder: (_, _) => SizedBox(height: gap),
                itemBuilder: (context, i) => categoryItem(g, i),
              ),
            ),
        ];
    }
  }
}

/// Closes a player's page or sheet whose game is no longer the page's, one
/// frame on (the tree is building).
void _leave(BuildContext context) =>
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted) Navigator.of(context).maybePop();
    });

/// A player's page on a phone: pushed over the game from one of his props;
/// its layout (the way back, the game's strip and his chips pinned) is
/// [PlayerLinesPage]. Which of his lines is in view is the page model's (the
/// reader's choice).
class _PlayerPage extends StatelessWidget {
  const _PlayerPage({
    required this.model,
    required this.reading,
    required this.player,
    required this.initial,
    required this.explorer,
  });
  final GameReadingModel model;
  final GameReading reading;
  final ReadingPlayer player;

  /// His line the page opens on; none while the books post him none.
  final ReadingProp? initial;
  final ExplorerController explorer;
  @override
  Widget build(BuildContext context) {
    // His page's bars wear his team's colour, the game's colours set again
    // since the page stands outside the game's.
    return QuantlayBarTokens.scope(
      context,
      away: reading.away,
      home: reading.home,
      child: QuantlayTeamBars(team: player.team, child: _page(context)),
    );
  }

  Widget _page(BuildContext context) {
    return Material(
      color: context.qlScheme.surface,
      child: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: model,
          builder: (context, _) {
            // The reader chose another game under the page: back to that
            // game's overview (owner 2026-09-29).
            if (model.gameId != reading.gameId) {
              _leave(context);
              return const SizedBox.shrink();
            }
            final chosen = reading.prop(model.propId ?? '');
            return PlayerLinesPage(
              reading: reading,
              player: player,
              prop: chosen != null && chosen.player.id == player.id
                  ? chosen
                  : initial,
              explorer: explorer,
              onSelect: model.openProp,
              onBack: () => Navigator.of(context).maybePop(),
            );
          },
        ),
      ),
    );
  }
}

/// The phone's scene header as a sliver: whole at [extent], pinned at the
/// top once it gets there, shrinking to [GameHeroHeader.bandHeight] as the
/// page scrolls on. [builder] draws it at how far it has collapsed (0 whole,
/// 1 the band); [onShrink] hears where it stands, for the page's settling.
class _SceneBand extends SliverPersistentHeaderDelegate {
  _SceneBand({
    required this.extent,
    required this.builder,
    required this.onShrink,
  });
  final double extent;
  final Widget Function(BuildContext context, double collapse) builder;
  final void Function(double shrink, double range) onShrink;

  @override
  double get minExtent => GameHeroHeader.bandHeight;
  @override
  double get maxExtent => math.max(extent, minExtent);

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    final range = maxExtent - minExtent;
    final shrink = shrinkOffset.clamp(0.0, range);
    onShrink(shrink, range);
    return builder(context, range <= 0 ? 1 : shrink / range);
  }

  @override
  bool shouldRebuild(_SceneBand old) => true;
}
