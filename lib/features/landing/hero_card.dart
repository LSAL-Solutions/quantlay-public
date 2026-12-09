import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart' show QCompact;
import '../../theme.dart';
import '../../widgets/team_split_bar.dart';
import '../demo/demo_controller.dart' show DemoScope;
import '../demo/demo_panel.dart' show DemoAnchor;
import '../explorer/explorer_bundle.dart';
import '../homepage/featured_game_header.dart' show CardWeatherScene;
import '../live/game_result.dart';
import '../live/live_feed.dart' show QuantlayLiveScope;
import '../live/live_game.dart';
import '../live/live_now.dart';
import '../loading/loading_surface.dart';
import '../reading/game_reading.dart';
import '../reading/game_reading_repository.dart';
import '../reading/reading_marks.dart' show LeanMark, LivePip, leanArrow, leanInk;
import '../reading/reading_sections.dart' show teamName;
import '../venue/game_hero_header.dart';
import '../venue/game_horizon.dart' show HorizonScene;
import '../venue/scene_turns.dart';

/// The landing hero's card ("The 1a hero card, without paths", 4a; dark,
/// 5a): the game's weather scene, the team split, who wins in one number
/// and one bar, the likely score and total against the book's line, and
/// tonight's strongest calls. It keeps the card's bone paper and width; the
/// fan of paths is gone, and the motion comes from the numbers themselves:
/// the count, the bar growing, the rows rising. Every figure is the game's
/// reading; nothing on it is an example.
class HeroGameCard extends StatefulWidget {
  const HeroGameCard({
    super.key,
    required this.reading,
    required this.bundle,
    required this.assets,
    this.waiting = false,
    this.started = false,
  });
  final GameReading? reading;
  final GameIdentity? bundle;
  final AssetBundle assets;

  /// The reading is still on its way.
  final bool waiting;

  /// The game has kicked off: the card reads as the pregame reading it is.
  final bool started;

  /// The card's board width.
  static const width = 390.0;

  /// The calls the card lists, strongest first: the props to watch the forecast names, then the strongest leans
  /// of the rest, over or under alike (whichever engine read the game; before its rows load, none). A call is a
  /// lean at a book's line (owner 2026-10-15: "strongest calls cannot have a 0 probability"): a prop with no
  /// chance at a line is never one.
  static List<ReadingProp> calls(GameReading r) {
    bool call(ReadingProp p) => !p.binary && p.line != null && p.lean != null;
    final featured = [
      for (final id in r.game.featured)
        if (r.prop(id) case final p? when call(p)) p,
    ];
    if (featured.length >= 3) return featured.take(3).toList();
    final rest =
        r.props.where((p) => call(p) && !featured.contains(p)).toList()
          ..sort((a, b) => b.lean!.per100.compareTo(a.lean!.per100));
    return [...featured, ...rest].take(3).toList();
  }

  /// "Mahomes", "Walker" for "Kenneth Walker III": the name a call is read by.
  static String surname(String name) {
    const suffixes = {'jr', 'jr.', 'sr', 'sr.', 'ii', 'iii', 'iv', 'v'};
    final words = name.split(' ').where((w) => w.isNotEmpty).toList();
    while (words.length > 1 && suffixes.contains(words.last.toLowerCase())) {
      words.removeLast();
    }
    return words.isEmpty ? name : words.last;
  }

  @override
  State<HeroGameCard> createState() => _HeroGameCardState();
}

class _HeroGameCardState extends State<HeroGameCard>
    with SingleTickerProviderStateMixin {
  /// The card counts in once per game per session, as the win chance does.
  static final _shown = <String>{};
  late final motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
    value: 1,
  );
  String? counted;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    arm();
  }

  @override
  void didUpdateWidget(covariant HeroGameCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    arm();
  }

  void arm() {
    final id = widget.reading?.gameId;
    if (id == null || counted == id) return;
    counted = id;
    if (!MediaQuery.disableAnimationsOf(context) && _shown.add(id)) {
      motion.forward(from: 0);
    } else {
      motion.value = 1;
    }
  }

  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  /// One step of the card's arrival, on the board's own timing: [start] to
  /// [end] seconds of its 1.6.
  Animation<double> step(double start, double end, {Curve? curve}) =>
      CurvedAnimation(
        parent: motion,
        curve: Interval(
          start / 1.6,
          end / 1.6,
          curve: curve ?? const Cubic(.05, .7, .1, 1),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final r = widget.reading, b = widget.bundle;
    // A final shows its score on the split, as a live game does.
    final result = r == null ? null : GameResult.read(context, r.gameId);
    final finalAway = result != null && result.over ? result.away : null;
    final finalHome = result != null && result.over ? result.home : null;
    Widget body(LiveNow? live) {
      final summary = live?.summary;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (b != null)
            // The demo's step on the sky lights the card's scene.
            DemoAnchor(
              id: 'hero-scene',
              child: GameHeroHeader(
                bundle: b,
                assets: widget.assets,
                awayName: r == null ? null : teamName(r, r.away),
                homeName: r == null ? null : teamName(r, r.home),
                awayScore: summary?.state.away ?? finalAway,
                homeScore: summary?.state.home ?? finalHome,
                card: true,
              ),
            )
          else
            const LoadingSurface(
              label: 'The game',
              height: CardWeatherScene.height + GameHeroHeader.splitHeight,
              layout: SkeletonLayout.scene,
            ),
          if (r != null)
            HeroCardReading(
              reading: r,
              live: live,
              started: widget.started,
              step: step,
            )
          else if (widget.waiting)
            const LoadingSurface(
              label: 'The reading',
              height: 320,
              layout: SkeletonLayout.rows,
            )
          else
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'The reading follows the game’s saved forecast.',
                style: context.qlType.body,
              ),
            ),
        ],
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: HeroGameCard.width + 30),
        child: HeroCardFrame(
          boxKey: const ValueKey('hero-game-card'),
          child: r == null
              ? body(null)
              : LiveNowBuilder(
                  gameId: r.gameId,
                  builder: (context, live) => body(live),
                ),
        ),
      ),
    );
  }
}

/// The hero card's frame: the board's paper, bone on the light page and the
/// dark card on carbon, with no edge (owner 2026-10-11: "remove that
/// outline"); the paper alone sets it off the page. A phone runs it
/// straight, square with the page (owner 2026-10-05: "no curve on mobile");
/// wider, a scene's
/// corners (the hero header's token, straight: owner 2026-10-08). The
/// landing's card and the game page's hero (its header over the game's
/// numbers) both wear it.
class HeroCardFrame extends StatelessWidget {
  const HeroCardFrame({
    super.key,
    this.boxKey,
    this.card = false,
    required this.child,
  });
  final Widget child;

  /// The frame's own box, for a test that reads its corners.
  final Key? boxKey;

  /// A game page's card on the hero's paper rather than the hero itself: it
  /// wears the corners the page's other cards wear (the sheet's) on a phone
  /// too, where the hero stands square.
  final bool card;

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme;
    final dark = scheme.brightness == Brightness.dark;
    final paper = dark
        ? QuantlayColors.darkCard
        : QuantlaySurfaces.of(context).sheet;
    final corner = card
        ? BorderRadius.circular(
            QuantlaySurfaces.of(context).radius(QSurfaceRole.sheet),
          )
        : QCompact.of(context)
        ? BorderRadius.zero
        : BorderRadius.circular(context.qlHeroHeader.corner);
    return DecoratedBox(
      key: boxKey,
      decoration: BoxDecoration(
        color: paper,
        borderRadius: corner,
      ),
      child: ClipRRect(borderRadius: corner, child: child),
    );
  }
}


/// The landing's card turning between games (owner 2026-10-05, "they
/// should flip between teams"): the featured game first, then the other
/// games in play, or else the rest of the next kickoff, each read once and
/// kept. Every few seconds the card turns over to the next game; its dots
/// say which and choose one. Under reduced motion it stands on the one
/// chosen.
class HeroRotation extends StatefulWidget {
  const HeroRotation({
    super.key,
    required this.reading,
    required this.bundle,
    required this.assets,
    required this.others,
    required this.readings,
    this.waiting = false,
    this.started = false,
    this.shown,
    this.most = 6,
  });

  /// The game on the card now, for what follows it (the call card).
  final ValueNotifier<GameReading?>? shown;

  /// The featured game, as the hero has it.
  final GameReading? reading;
  final GameIdentity? bundle;
  final AssetBundle assets;
  final bool waiting, started;

  /// The other games it may turn to, in order: more than it shows, so a
  /// scene seen twice can give way to the next (see [SceneTurns]).
  final List<ExplorerMember> others;
  final GameReadingRepository readings;

  /// The most cards in one turning, the featured game's among them.
  final int most;

  /// How long each game stands, and the turn between two.
  static const every = Duration(seconds: 8);
  static const turn = Duration(milliseconds: 560);

  @override
  State<HeroRotation> createState() => _HeroRotationState();
}

class _HeroRotationState extends State<HeroRotation> {
  final _read = <String, GameReading>{};
  final _scene = <String, HorizonScene>{};
  final _tried = <String>{}, _peeked = <String>{};
  final _sceneDone = <String>{}, _readDone = <String>{};
  bool _placing = false, _reading = false;
  Timer? _timer;

  /// How long a featured game under a roof waits for a game with a sky to
  /// open on; past it the card opens on what it has.
  static const _holdAtMost = Duration(seconds: 4);
  Timer? _hold;
  bool _waited = false;

  /// The game on the card, once the card has turned or been chosen; until
  /// then the turning's first.
  String? _at;

  String get _featured =>
      widget.reading?.gameId ?? widget.bundle?.member.gameId ?? '';

  /// The scene a game is known to have: read, or a fixed roof.
  HorizonScene? _sceneOf(String id, GameIdentity? game) =>
      _scene[id] ?? (game == null ? null : SceneTurns.known(game));

  /// The cards to turn through: the featured game, then each other once
  /// read with a full card (three calls, owner 2026-10-05), no scene more
  /// than twice and a sky first (owner 2026-10-05, [SceneTurns]).
  List<(String, GameReading?, GameIdentity?)> get cards {
    HorizonScene? scene((String, GameReading?, GameIdentity?) c) =>
        _sceneOf(c.$1, c.$3);
    return SceneTurns.skies(
      SceneTurns.order([
        (_featured, widget.reading, widget.bundle),
        for (final m in widget.others)
          if (_read[m.gameId] case final r?
              when HeroGameCard.calls(r).length >= 3)
            (m.gameId, r, ScheduledGameIdentity(m)),
      ], scene),
      scene,
    ).take(widget.most).toList();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _hold ??= Timer(_holdAtMost, () {
      if (mounted) setState(() => _waited = true);
    });
    _place();
    _arm();
  }

  @override
  void didUpdateWidget(covariant HeroRotation old) {
    super.didUpdateWidget(old);
    _place();
    _arm();
  }

  /// Each game's scene first, all at once (a weather reading the header
  /// reads anyway), then the readings of the games the turning keeps.
  Future<void> _place() async {
    if (_placing) return;
    _placing = true;
    try {
      while (mounted) {
        final games = <String, GameIdentity>{
          _featured: ?widget.bundle,
          for (final m in widget.others) m.gameId: ScheduledGameIdentity(m),
        };
        final fresh = [
          for (final e in games.entries)
            if (_tried.add(e.key)) e,
        ];
        if (fresh.isEmpty || !mounted) break;
        final feed = QuantlayLiveScope.maybeOf(context);
        await Future.wait([
          for (final e in fresh)
            SceneTurns.of(e.value, widget.assets, feed)
                .then<void>((scene) {
                  if (mounted) setState(() => _scene[e.key] = scene);
                }, onError: (Object _) {
                  // A scene that cannot be read counts as none known.
                })
                .whenComplete(() => _sceneDone.add(e.key)),
        ]);
      }
    } finally {
      _placing = false;
    }
    await _readOthers();
  }

  /// Whether the card holds its loading face rather than open on a
  /// featured game under a roof (owner 2026-10-05): until a game with a sky
  /// is ready, while one may still come, for at most [_holdAtMost].
  bool _holding(List<(String, GameReading?, GameIdentity?)> list) {
    if (_waited || _at != null || list.first.$1 != _featured) return false;
    if (!SceneTurns.colourless(_sceneOf(_featured, widget.bundle))) {
      return false;
    }
    return widget.others.any((m) {
      final scene = _sceneOf(m.gameId, ScheduledGameIdentity(m));
      if (scene == null) return !_sceneDone.contains(m.gameId);
      return !SceneTurns.colourless(scene) && !_readDone.contains(m.gameId);
    });
  }

  /// The other games' readings, in the order the scenes leave them, until
  /// the turning is full: a game whose scene is already shown twice is
  /// never read.
  Future<void> _readOthers() async {
    if (_reading) return;
    _reading = true;
    try {
      while (mounted && cards.length < widget.most) {
        final next = SceneTurns.order(
          widget.others,
          (m) => _sceneOf(m.gameId, ScheduledGameIdentity(m)),
        ).where((m) => _peeked.add(m.gameId)).firstOrNull;
        if (next == null) break;
        try {
          final r = await widget.readings.peek(next.gameId);
          if (!mounted) return;
          setState(() => _read[next.gameId] = r);
          _arm();
        } catch (_) {
          // A game without a published reading is not turned to.
        } finally {
          _readDone.add(next.gameId);
          if (mounted) setState(() {});
        }
      }
    } finally {
      _reading = false;
    }
  }

  void _arm() {
    if (_timer != null || !mounted) return;
    if (MediaQuery.disableAnimationsOf(context) || cards.length < 2) return;
    _timer = Timer.periodic(HeroRotation.every, (_) {
      if (!mounted) return;
      // The demo's spotlight on a part of the card holds it still.
      final demo = context.getInheritedWidgetOfExactType<DemoScope>()?.notifier;
      if (demo != null && demo.holdsHero) return;
      final list = cards;
      if (list.length < 2) return;
      // Before its first turn the card is on the turning's first.
      final at = math.max(0, list.indexWhere((c) => c.$1 == _at));
      setState(() => _at = list[(at + 1) % list.length].$1);
    });
  }

  void _choose(String id) {
    _timer?.cancel();
    _timer = null;
    setState(() => _at = id);
    _arm(); // the chosen game gets its full time
  }

  @override
  void dispose() {
    _timer?.cancel();
    _hold?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final list = cards;
    // The demo's opening steps speak of this card: it stands on its first
    // game, which always has a sky (see [SceneTurns.order]).
    if (_at != null && (DemoScope.maybeOf(context)?.holdsHero ?? false)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _at = null);
      });
    }
    if (_holding(list)) {
      return HeroGameCard(
        key: const ValueKey('hero-turn-hold'),
        reading: null,
        bundle: null,
        assets: widget.assets,
        waiting: true,
      );
    }
    final at = math.max(0, list.indexWhere((c) => c.$1 == _at));
    final (id, reading, bundle) = list[at];
    final first = id == _featured;
    // Tell what follows the card which game it is on, after this frame.
    if (widget.shown case final shown? when shown.value?.gameId != reading?.gameId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) shown.value = reading;
      });
    }
    final result = GameResult.read(context, id);
    final still = MediaQuery.disableAnimationsOf(context);
    final card = HeroGameCard(
      key: ValueKey('hero-turn-$id'),
      reading: reading,
      bundle: bundle,
      assets: widget.assets,
      waiting: first && widget.waiting,
      started: first ? widget.started : (result.live || result.over),
    );
    final scheme = context.qlScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 10,
      children: [
        if (still || list.length < 2)
          card
        else
          AnimatedSize(
            duration: HeroRotation.turn,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: HeroRotation.turn,
              // The old card turns away in the first half, the new one
              // turns in over the second: one card, turned over.
              switchInCurve: const Interval(.5, 1, curve: Curves.easeOutCubic),
              switchOutCurve: const Interval(.5, 1, curve: Curves.easeInCubic),
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [...previous, ?current],
              ),
              transitionBuilder: (child, t) {
                final incoming = child.key == card.key;
                return AnimatedBuilder(
                  animation: t,
                  child: child,
                  builder: (context, child) => Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, .0012)
                      ..rotateY(
                        (1 - t.value) * math.pi / 2 * (incoming ? -1 : 1),
                      ),
                    child: child,
                  ),
                );
              },
              child: card,
            ),
          ),
        if (list.length > 1)
          Semantics(
            label: 'Game ${at + 1} of ${list.length}',
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < list.length; i++)
                  GestureDetector(
                    key: ValueKey('hero-turn-dot-$i'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _choose(list[i].$1),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 8,
                      ),
                      child: AnimatedContainer(
                        duration: still
                            ? Duration.zero
                            : const Duration(milliseconds: 240),
                        width: i == at ? 22 : 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: i == at
                              ? scheme.onSurface
                              : scheme.outlineVariant,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The card's reading under its scene: who wins in one number and one bar,
/// the likely score and the total, and, on the landing, the strongest
/// calls. In play it is the live card (who wins now, what the last play
/// did) where the game has live reruns. The game page hangs it under its own
/// hero with the calls too, each opening its line (owner 2026-10-11: "make
/// the game page card match the landing page with the team evals connected
/// to the hero", then "add the top leaning picks to the game card").
class HeroCardReading extends StatelessWidget {
  const HeroCardReading({
    super.key,
    required this.reading,
    this.live,
    this.started = false,
    this.calls = true,
    this.beside = false,
    this.onCall,
    this.step,
  });
  final GameReading reading;

  /// The calls beside the numbers rather than under them: a card as wide as a
  /// desktop's page (owner 2026-10-22: the card under the hero "is
  /// unnecessarily wide"), each half at a reading width.
  final bool beside;

  /// The game's live state; none reads the card before kickoff.
  final LiveNow? live;

  /// The game has kicked off: the numbers read as the pregame reading.
  final bool started;

  /// The strongest calls under the team's numbers (the landing's card).
  final bool calls;

  /// A call tapped: the game page opens its line; none leaves the rows still.
  final ValueChanged<ReadingProp>? onCall;

  /// The card's arrival, one step of it per figure; none stands still.
  final Animation<double> Function(double, double, {Curve? curve})? step;

  static Animation<double> _still(double start, double end, {Curve? curve}) =>
      kAlwaysCompleteAnimation;

  @override
  Widget build(BuildContext context) {
    final r = reading, summary = live?.summary;
    if (!r.isMarginal && live != null && summary != null) {
      return _LiveReading(
        reading: r,
        live: live!,
        summary: summary,
        calls: calls,
        onCall: onCall,
      );
    }
    return _Reading(
      reading: r,
      started: started,
      step: step ?? _still,
      calls: calls,
      beside: beside,
      onCall: onCall,
    );
  }
}

class _Reading extends StatelessWidget {
  const _Reading({
    required this.reading,
    required this.started,
    required this.step,
    this.calls = true,
    this.beside = false,
    this.onCall,
  });
  final GameReading reading;
  final bool started;
  final Animation<double> Function(double, double, {Curve? curve}) step;
  final bool calls, beside;
  final ValueChanged<ReadingProp>? onCall;

  @override
  Widget build(BuildContext context) {
    final r = reading, type = context.qlType, scheme = context.qlScheme;
    final dark = scheme.brightness == Brightness.dark;
    final ink = QuantlayReadingColors.of(context);
    final quiet = scheme.onSurfaceVariant;
    final well = dark ? QuantlayColors.darkWell : scheme.surfaceContainer;
    final away = r.game.win[r.away], home = r.game.win[r.home];
    final knownWin = away != null && home != null;
    final tie = r.game.tie;
    final leader = knownWin && away > home ? r.away : r.home;
    final lead = knownWin ? math.max(away, home) : null;
    final even = knownWin && away == home;
    // The likely score, the leader first: "KC 24–20".
    final scores = r.game.scoreMiddle;
    final first = (scores[r.home] ?? 0) >= (scores[r.away] ?? 0)
        ? r.home
        : r.away;
    final second = first == r.home ? r.away : r.home;
    final likely = scores[first] == null || scores[second] == null
        ? null
        : '$first ${scores[first]!.round()}–${scores[second]!.round()}';
    final total = r.game.total?.middle.round();
    final line = r.game.board?.total;
    final calls = this.calls ? HeroGameCard.calls(r) : const <ReadingProp>[];

    Widget rise(Animation<double> t, Widget child) => AnimatedBuilder(
      animation: t,
      child: child,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, 16 * (1 - t.value)),
        child: child,
      ),
    );

    final grow = step(.3, 1.3, curve: const Cubic(.2, 0, 0, 1));
    final (awayInk, homeInk) = TeamSplitBar.colors(r.away, r.home);
    final bar = !knownWin ? const SizedBox(height: 12) : AnimatedBuilder(
      animation: grow,
      builder: (context, _) => TeamSplitBar(
        away: away,
        home: home,
        tie: tie ?? 0,
        awayColor: awayInk,
        homeColor: homeInk,
        grow: grow.value,
      ),
    );
    final count = step(.3, 1.2, curve: Curves.easeOutCubic);

    Widget tile(String label, Widget value, double at) => rise(
      step(at, at + .5),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: well,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            Text(
              label,
              style: type.kicker.copyWith(color: quiet),
            ),
            value,
          ],
        ),
      ),
    );

    final numbers = <Widget>[
        // The demo's step on counts lights who wins and its bar.
        DemoAnchor(
          id: 'hero-count',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
          child: Semantics(
            container: true,
            label: !knownWin ? 'Who wins: unavailable' : even
                ? 'Who wins: even, ${r.away} $away, ${r.home} $home in 100'
                : 'Who wins: ${teamName(r, leader)}, $lead in 100 '
                      '(${r.away} $away, tie $tie, ${r.home} $home)',
            child: ExcludeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text(
                          started ? 'Who wins · Before kickoff' : 'Who wins',
                          style: type.kicker.copyWith(color: quiet),
                        ),
                        Text(
                          !knownWin ? 'Unavailable' : even ? 'Even' : teamName(r, leader),
                          style: type.finding,
                        ),
                      ],
                    ),
                  ),
                  AnimatedBuilder(
                    animation: count,
                    builder: (context, _) => Text(
                      lead == null ? '—' : '${(lead * count.value).round()}',
                      key: const ValueKey('hero-card-win'),
                      style: type.dataLarge.copyWith(
                        fontSize: 56,
                        color: ink.over,
                      ),
                    ),
                  ),
                  Text(' in 100', style: type.caption.copyWith(color: quiet)),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: ExcludeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: [
                bar,
                DefaultTextStyle(
                  style: type.data.copyWith(
                    fontWeight: FontWeight.w500,
                    fontSize: 12,
                    color: quiet,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('${teamName(r, r.away)} ${away ?? '—'}'),
                      if (tie != null && tie > 0) Text('tie $tie'),
                      Text('${home ?? '—'} ${teamName(r, r.home)}'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Row(
            spacing: 8,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (likely != null)
                Expanded(
                  child: tile(
                    'Likely score',
                    Text(likely, style: type.score),
                    .6,
                  ),
                ),
              Expanded(
                child: tile(
                  'Total points',
                  Text.rich(
                    TextSpan(
                      text: '${total ?? '—'}',
                      children: [
                        if (line != null)
                          TextSpan(
                            text: '  line ${_line(line)}',
                            style: type.caption.copyWith(color: quiet),
                          ),
                      ],
                    ),
                    style: type.score,
                  ),
                  .7,
                ),
              ),
            ],
          ),
        ),
    ];
    final strongest = <Widget>[
        if (calls.isNotEmpty) ...[
          Padding(
            // Beside the numbers, its kicker on the line of theirs.
            padding: EdgeInsets.fromLTRB(16, beside ? 18 : 16, 16, 4),
            child: Semantics(
              header: true,
              child: Text(
                started
                    ? 'Strongest calls · Before kickoff'
                    : 'Strongest calls',
                style: type.kicker.copyWith(color: quiet),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, p) in calls.indexed)
                  rise(
                    step(.9 + i * .1, 1.4 + i * .1),
                    _Call(
                      prop: p,
                      onTap: onCall == null ? null : () => onCall!(p),
                    ),
                  ),
              ],
            ),
          ),
        ],
    ];
    // The card's foot keeps its room; the footnote is gone (owner 2026-10-05:
    // "remove this").
    const foot = SizedBox(height: 10);
    if (beside && strongest.isNotEmpty) {
      return Row(
        // The two kickers on one line: who wins sits down with its figure.
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [...numbers, foot],
            ),
          ),
          SizedBox(width: context.qlSpacing.horizontal(QSpace.base)),
          Expanded(
            flex: 7,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [...strongest, foot],
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [...numbers, ...strongest, foot],
    );
  }
}

/// The card while the game is in play ("Live: the card the live app shows,
/// moving", 4b): the live clock and when the sims last reran, who wins now
/// against the pregame count, and what the last play did to the chance.
/// The only motion is the figure rolling to its new value and the bar
/// sliding; each rerun says what moved it.
class _LiveReading extends StatelessWidget {
  const _LiveReading({
    required this.reading,
    required this.live,
    required this.summary,
    this.calls = true,
    this.onCall,
  });
  final GameReading reading;
  final LiveNow live;
  final LiveSummary summary;
  final bool calls;
  final ValueChanged<ReadingProp>? onCall;

  /// The figure's roll and the bar's slide.
  static const _move = Duration(milliseconds: 700);

  @override
  Widget build(BuildContext context) {
    final r = reading, s = summary, type = context.qlType;
    final scheme = context.qlScheme;
    final ink = QuantlayReadingColors.of(context);
    final quiet = scheme.onSurfaceVariant;
    final still = MediaQuery.disableAnimationsOf(context);
    final away = s.winAway, home = s.winHome, tie = s.tie;
    final known = home != null && away != null;
    final homeLeads = !known || home >= away;
    final leader = homeLeads ? r.home : r.away;
    final lead = known ? (homeLeads ? home : away) : null;
    final pregame = homeLeads ? s.pregame?.winHome : s.pregame?.winAway;
    final (awayInk, homeInk) = TeamSplitBar.colors(r.away, r.home);
    final calls = this.calls ? HeroGameCard.calls(r) : const <ReadingProp>[];
    final at = s.updatedAt?.toLocal();
    final rerun = at == null
        ? null
        : '${at.hour % 12 == 0 ? 12 : at.hour % 12}:${at.minute.toString().padLeft(2, '0')}';

    // What the last rerun did to the chance: the engine's own words for it
    // ("Raiders win 57 → 53"), under the play that moved it.
    final moved = s.since?.changes
        .where((c) => c.label.endsWith(' win'))
        .firstOrNull;
    final play = s.state.lastPlay?.trim().replaceAll(RegExp(r'\.$'), '');
    final kickoff = !s.isMarginal && s.history.length <= 1 && moved == null;
    final fell = moved != null && moved.to < moved.from;
    final note = kickoff
        ? ('Kickoff. Pregame reading holds.', '${teamName(r, leader)} win $lead in 100')
        : (
            play ?? 'The sims reran from the spot.',
            moved == null
                ? lead == null ? '—' : '${teamName(r, leader)} win $lead in 100'
                : '${moved.label} ${moved.from} → ${moved.to}',
          );
    final noteMark = kickoff || moved == null
        ? '●'
        : leanArrow(fell ? LeanSide.under : LeanSide.over);
    final noteInk = kickoff || moved == null
        ? quiet
        : (fell ? ink.under : ink.over);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Row(
            spacing: 8,
            children: [
              LivePip(color: ink.under),
              Expanded(
                child: Text(
                  'Live · ${live.clock}',
                  key: const ValueKey('hero-live-clock'),
                  style: type.kicker.copyWith(color: ink.under),
                ),
              ),
              if (rerun != null)
                Text(
                  'Rerun $rerun',
                  style: type.kicker.copyWith(color: quiet),
                ),
            ],
          ),
          DemoAnchor(
            id: 'hero-count',
            child: Semantics(
            container: true,
            label:
                'Who wins now: ${lead == null ? 'unavailable' : '${teamName(r, leader)}, $lead in 100'}'
                '${pregame == null ? '' : ', $pregame before kickoff'}',
            child: ExcludeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text(
                          'Who wins now',
                          style: type.kicker.copyWith(color: quiet),
                        ),
                        Text(lead == null ? '—' : teamName(r, leader), style: type.finding),
                      ],
                    ),
                  ),
                  if (lead == null)
                    Text('—', key: const ValueKey('hero-live-win'),
                      style: type.dataLarge.copyWith(fontSize: 56, color: ink.over))
                  else TweenAnimationBuilder<double>(
                    tween: Tween(end: lead.toDouble()),
                    duration: still ? Duration.zero : _move,
                    curve: Curves.easeOutCubic,
                    builder: (context, v, _) => Text(
                      '${v.round()}',
                      key: const ValueKey('hero-live-win'),
                      style: type.dataLarge.copyWith(
                        fontSize: 56,
                        color: ink.over,
                      ),
                    ),
                  ),
                  Text(' in 100', style: type.caption.copyWith(color: quiet)),
                ],
              ),
            ),
          ),
          ),
          ExcludeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: [
                if (away == null || home == null || tie == null)
                  SizedBox(height: QuantlayBarTokens.of(context).pill)
                else TweenAnimationBuilder<Offset>(
                  tween: Tween(
                    end: Offset(away.toDouble(), home.toDouble()),
                  ),
                  duration: still ? Duration.zero : _move,
                  curve: Easing.emphasizedDecelerate,
                  builder: (context, v, _) => TeamSplitBar(
                    away: v.dx,
                    home: v.dy,
                    tie: tie,
                    awayColor: awayInk,
                    homeColor: homeInk,
                  ),
                ),
                DefaultTextStyle(
                  style: type.data.copyWith(
                    fontWeight: FontWeight.w500,
                    fontSize: 12,
                    color: quiet,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('${teamName(r, r.away)} ${away ?? '—'}'),
                      Text(
                        '${home ?? '—'} ${teamName(r, r.home)}'
                        '${pregame == null ? '' : ' · pregame $pregame'}',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // What the last play did, in one line (owner 2026-10-05: the
          // live card lists three things as the others do, not one).
          Text.rich(
            key: ValueKey('hero-live-note-${s.stateRevision}'),
            TextSpan(
              children: [
                TextSpan(
                  text: '$noteMark ',
                  style: TextStyle(color: noteInk),
                ),
                TextSpan(text: note.$1),
                TextSpan(
                  text: ' · ${note.$2}',
                  style: TextStyle(color: quiet),
                ),
              ],
            ),
            style: type.caption,
          ),
          if (calls.isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Strongest calls · Live',
                    style: type.kicker.copyWith(color: quiet),
                  ),
                ),
                for (final p in calls)
                  _Call(
                    prop: p,
                    onTap: onCall == null ? null : () => onCall!(p),
                    now: switch (s.props[p.id]) {
                      final lp? => p.lean?.side == LeanSide.over
                          ? lp.over
                          : lp.under,
                      null => null,
                    },
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Call extends StatelessWidget {
  const _Call({
    required this.prop,
    this.now,
    this.onTap,
  });
  final ReadingProp prop;

  /// Opens the call's line; none leaves the row still (the landing's card).
  final VoidCallback? onTap;

  /// The call's side counted in the live reruns, the pregame count beside
  /// it; none before kickoff (or for a line the live box can't count).
  final int? now;

  @override
  Widget build(BuildContext context) {
    final row = _row(context);
    if (onTap == null) return row;
    // The card's paper stands over the page's material; the ink needs its own.
    return Material(
      type: MaterialType.transparency,
      child: InkWell(onTap: onTap, child: row),
    );
  }

  Widget _row(BuildContext context) {
    final p = prop, type = context.qlType, scheme = context.qlScheme;
    final lean = p.lean;
    if (lean == null) {
      return Container(
        key: ValueKey('hero-card-call-${p.id}'),
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(spacing: 12, children: [
          Expanded(child: Text('${HeroGameCard.surname(p.player.name)} ${p.words}',
            maxLines: 2, overflow: TextOverflow.ellipsis, style: type.body.copyWith(fontSize: 14))),
          Text((lean?.per100 ?? p.per100) != null ? '${lean?.per100 ?? p.per100} in 100' : _line(p.range?.middle), style: type.score),
        ]),
      );
    }
    final over = lean.side == LeanSide.over;
    final close = lean.close;
    final side = over ? 'over' : 'under';
    final name = HeroGameCard.surname(p.player.name);
    return Semantics(
      container: true,
      label:
          '${p.player.name} $side ${_line(p.line)} ${p.words}: '
          '${now == null ? '' : '$now in 100 now, '}'
          '${lean.per100} in 100${now == null ? '' : ' before kickoff'}'
          '${close ? ', a close call' : ''}',
      child: ExcludeSemantics(
        child: Container(
          key: ValueKey('hero-card-call-${p.id}'),
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            spacing: 12,
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: name,
                    children: [
                      TextSpan(
                        text: ' $side ${_line(p.line)} ${p.words}',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: type.body.copyWith(fontSize: 14),
                ),
              ),
              if (now case final n?)
                Text.rich(
                  TextSpan(
                    text: '${leanArrow(lean.side, close: close)} $n',
                    children: [
                      TextSpan(
                        text: '  was ${lean.per100}',
                        style: type.caption.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  style: type.score.copyWith(
                    color: leanInk(context, lean.side, close: close),
                  ),
                )
              else if (lean.words.isNotEmpty)
                // The lean's badge, its words, side and count (owner
                // 2026-10-15: "a strong under lean and a strong over lean
                // not the x in 100").
                LeanMark(lean)
              else
                // A lean without its words (an older forecast's file) reads
                // as its count.
                Text('${lean.per100} in 100', style: type.score),
            ],
          ),
        ),
      ),
    );
  }
}

String _line(double? v) => v == null ? '—' :
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

