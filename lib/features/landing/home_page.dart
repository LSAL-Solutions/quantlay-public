import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:intl/intl.dart' show DateFormat, NumberFormat;

import '../demo/demo_controller.dart';
import '../demo/demo_panel.dart' show DemoAnchor;
import '../../layout/compact_layout.dart';
import '../../layout/page_format.dart';
import '../../layout/spacing.dart';
import '../../platform/device.dart' show QPageWidth;
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/quantlay_footer.dart';
import '../../widgets/reveal_expansion.dart';
import '../../widgets/scroll_field.dart' show QScrollPolicy;
import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_controller.dart';
import '../homepage/slate_schedule.dart';
import 'hero_card.dart';
import 'hero_call_card.dart';
import '../venue/game_hero_header.dart' show GameHeroHeaderRotation, ScheduledGameIdentity;
import '../live/game_result.dart';
import '../live/live_feed.dart';
import '../loading/loading_surface.dart';
import '../published_week/published_week.dart';
import '../picks/picks.dart';
import '../reading/game_reading.dart';
import '../reading/game_reading_repository.dart';
import '../reading/player_avatar.dart';
import '../reading/reading_charts.dart';
import '../reading/reading_marks.dart';
import '../reading/reading_sections.dart';

/// The front door at `/`: the Home board (Home · mobile and desktop).
/// The featured game from the players up, what a reader gets (the call, the
/// why, the matchup, what if), how it works, what is covered, the held-out
/// season, answers, and the game again. Every number is the featured game's reading
/// (QuantlayGameReadingV1) or its board count; its scene is the game's own
/// weather and sky. Nothing here is an example. Motion follows the canvas's
/// motion board: sections rise as they arrive, the win chance counts up,
/// the dots reveal, the edge knobs and tipping bars grow, the live dot
/// breathes; under reduced motion everything stands at its end.
///
/// The board's pricing (placeholders only) is left out until it exists.
class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.explorer,
    required this.week,
    required this.readings,
    required this.onOpenGame,
    required this.onWhatIf,
    required this.onWeek,
    required this.onTrackRecord,
  });
  final ExplorerController explorer;
  final PublishedWeekController? week;
  final GameReadingRepository readings;

  /// The game page on the given game (the week's featured one).
  final ValueChanged<String?> onOpenGame;

  /// The game page on the given game with its What if… sheet open.
  final ValueChanged<String?> onWhatIf;

  /// This week's games.
  final VoidCallback onWeek;

  /// The model's track record.
  final VoidCallback onTrackRecord;

  @override
  State<HomePage> createState() => _HomePageState();
}

/// The coverage grid: what each part of a forecast is. The marginal engine
/// has no tipping points or joint outcomes, and says so for them.
@visibleForTesting
List<(IconData, String, String)> landingCoverageItems({required bool marginal}) => [
  (Icons.stacked_line_chart, 'Game flow', 'The published range for each game horizon.'),
  (
    Icons.call_split,
    'Tipping points',
    marginal ? _unavailable : 'The moments that swing a game, and how often each side wins when they happen.',
  ),
  (
    Icons.link,
    'Together',
    marginal ? _unavailable : 'How often two outcomes land in the same game, against how often they would if unrelated.',
  ),
  (Icons.groups_outlined, 'Teams', 'Each team’s published points and touchdowns.'),
  (Icons.insights_outlined, 'Players', 'Player forecasts with supported ranges and chances.'),
  (Icons.wb_cloudy_outlined, 'Venue & weather', 'Roof, temperature and conditions for every kickoff.'),
];

/// What a row or a coverage item says when this forecast has nothing to show
/// for it. A feature's words say what it is; this says it is not here.
const _unavailable = 'Not available for this forecast.';

/// The hero's line under the headline. With the held-out season's record on
/// the page, the proof rides with the claim ("checked on all of 2025, a season
/// the model never saw") instead of waiting for the Proof section; without it
/// the claim stands alone and asserts nothing the page cannot show.
@visibleForTesting
String landingLede({int? heldOut}) =>
    'See how likely every player line is and where both teams should land. Plain numbers, read from the rosters, their units and their coaches'
    '${heldOut == null ? '.' : ', checked on all of $heldOut, a season the model never saw.'}';

/// The other games one turning shows beside the featured one: three on a
/// phone, five wider.
int _turnOthers(BuildContext context) => QCompact.of(context) ? 3 : 5;

class _HomePageState extends State<HomePage> {
  /// The game the hero card is on, which the call card follows.
  final heroGame = ValueNotifier<GameReading?>(null);

  final scroll = ScrollController();
  final how = GlobalKey();
  String? featuredId;

  /// What the page chooses from: the games with a published reading and
  /// the schedule's kickoffs, read once per published week.
  late Future<_Choices> choices = _choose();

  /// The featured game's saved bundle (its identity and scene; never the
  /// population) and its reading, each read once per game.
  Future<GameIdentity?>? scene;
  Future<GameReading?>? reading;

  /// How long the page waits for the week's first answer before it chooses
  /// tonight's game with what it has.
  static const _weekHold = Duration(seconds: 3);
  Timer? _weekTimer;
  bool _weekWaited = false;

  /// The week has not answered yet (neither a week nor an error), and the
  /// hold has not run out. What the page can read sooner may be an earlier
  /// week's, and would stand as "tonight" until the week lands: so the page
  /// chooses no game yet, the hero stands as it does while a reading loads,
  /// and "Open tonight's game" has no game to open.
  bool get _weekPending {
    final week = widget.week;
    return week != null &&
        week.value == null &&
        week.error == null &&
        !_weekWaited;
  }

  void _holdForWeek() {
    _weekTimer?.cancel();
    _weekTimer = null;
    if (!_weekPending) return;
    _weekTimer = Timer(_weekHold, () {
      if (mounted) setState(() => _weekWaited = true);
    });
  }

  @override
  void initState() {
    super.initState();
    widget.week?.addListener(weekChanged);
    _holdForWeek();
  }

  @override
  void didUpdateWidget(covariant HomePage old) {
    super.didUpdateWidget(old);
    if (old.week != widget.week) {
      old.week?.removeListener(weekChanged);
      widget.week?.addListener(weekChanged);
      _weekWaited = false;
      _holdForWeek();
      weekChanged();
    }
  }

  @override
  void dispose() {
    _weekTimer?.cancel();
    heroGame.dispose();
    widget.week?.removeListener(weekChanged);
    scroll.dispose();
    super.dispose();
  }

  /// A new published week may publish new readings: choose again.
  void weekChanged() {
    if (!mounted) return;
    if (!_weekPending) {
      _weekTimer?.cancel();
      _weekTimer = null;
    }
    setState(() {
      choices = _choose();
    });
  }

  Future<_Choices> _choose() async {
    Set<String> published;
    List<ScheduleGame> schedule;
    try {
      published = await widget.readings.published();
    } catch (_) {
      published = const {};
    }
    try {
      schedule = await widget.explorer.repository.schedule();
    } catch (_) {
      schedule = const [];
    }
    return _Choices(published, {for (final g in schedule) g.gameId: g.kickoff});
  }

  /// Tonight's game: the one in play, else the next to kick off, else the
  /// week's featured game, else the latest final; only a game with a
  /// published reading, so the page never features one it cannot read.
  String? pick(_Choices c, LiveFeedRepository? feed) {
    final now = DateTime.now().toUtc();
    final games = [
      for (final id in c.published)
        if (c.kickoffs[id] != null) (id: id, at: c.kickoffs[id]!),
    ];
    for (final g in games) {
      if (GameResult.of(feed, g.id).live) return g.id;
    }
    final next = [
      for (final g in games)
        // A game that should have started but the feed has not called
        // stays next for a few hours: the feed may lag its kickoff.
        if (!GameResult.of(feed, g.id).over &&
            g.at.isAfter(now.subtract(const Duration(hours: 4))))
          g,
    ]..sort((a, b) => a.at.compareTo(b.at));
    if (next.isNotEmpty) return next.first.id;
    final featured = widget.week?.value?.featuredGameId;
    if (featured != null && c.published.contains(featured)) return featured;
    games.sort((a, b) => b.at.compareTo(a.at));
    return games.firstOrNull?.id ?? featured;
  }

  /// Follows the chosen game: a new game is read once, in the build that
  /// chose it.
  void follow(String? id) {
    if (id == featuredId) return;
    featuredId = id;
    // The call card follows the game the hero stands on, which the turning
    // hero tells it after each frame. The game it last told is not this one:
    // until the hero tells it again (or, a hero that does not turn, never),
    // the call card keeps to the featured reading.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) heroGame.value = null;
    });
    scene = id == null ? null : _scene(id);
    reading = id == null
        ? null
        : widget.readings
              .load(id)
              .then<GameReading?>((r) => r, onError: (_) => null);
  }

  Future<GameIdentity?> _scene(String id) async {
    try {
      final repo = widget.explorer.repository;
      if (await repo.marginalSource(id) != null) {
        final member = widget.explorer.publishedMember(id) ??
            (await repo.schedule()).where((g) => g.gameId == id)
                .map((g) => ExplorerMember.scheduled(g, currentMatchup: true)).firstOrNull;
        return member == null ? null : ScheduledGameIdentity(member);
      }
      return await repo.load(id);
    } catch (_) {
      return null;
    }
  }

  /// How many viewports past the view the page builds while "See how it
  /// works" travels (null: the list's own cache).
  double? reach;

  /// "See how it works": the page is a lazy list, so on a phone the section
  /// is not built yet when the hero's button is pressed, and there was
  /// nothing to scroll to (owner 2026-09-29: "when I hit the button nothing
  /// happens"). The list builds further, twice as far each frame, until
  /// the section exists; the page then travels to it in one motion and the
  /// list goes back to building only what it shows.
  Future<void> seeHow() async {
    final motion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : context.qlMotion;
    if (!scroll.hasClients) return;
    for (var step = 1; how.currentContext == null && step <= 6; step++) {
      setState(() => reach = (1 << step).toDouble());
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    final target = how.currentContext;
    if (target != null && target.mounted) {
      await Scrollable.ensureVisible(
        target,
        duration: motion,
        curve: Curves.easeOutCubic,
      );
    }
    if (mounted && reach != null) setState(() => reach = null);
  }

  /// The games the hero turns to after its own (owner 2026-10-05, "they
  /// should flip between teams"): the others in play; else the rest of its
  /// kickoff, or the next one; else the week's others, latest first, so the
  /// card always has games to turn to. A phone keeps three, a desktop five.
  List<ExplorerMember> _turns(BuildContext context, _Home h) {
    final members = widget.week?.value?.members ?? const <ExplorerMember>[];
    final feed = QuantlayLiveScope.maybeOf(context);
    // Twice what a turning shows (three others on a phone, five wider),
    // so a scene seen twice, or a roof, can give way to the next (owner
    // 2026-10-06: "at least 3 to show the different scenes").
    final cap = 2 * _turnOthers(context);
    final now = DateTime.now();
    bool inPlay(ExplorerMember m) =>
        (feed?.live[m.gameId]?.inPlay ?? false) ||
        GameResult.of(feed, m.gameId).live;
    bool over(ExplorerMember m) => GameResult.of(feed, m.gameId).over;
    final others = [
      for (final m in members)
        if (m.gameId != h.gameId) m,
    ];
    final live = others.where(inPlay).toList();
    final ahead =
        others
            .where(
              (m) =>
                  !over(m) &&
                  !inPlay(m) &&
                  (m.kickoff?.isAfter(now) ?? false),
            )
            .toList()
          ..sort((a, b) => a.kickoff!.compareTo(b.kickoff!));
    final played = others.where(over).toList()
      ..sort(
        (a, b) => (b.kickoff ?? DateTime(0)).compareTo(a.kickoff ?? DateTime(0)),
      );
    // In play first, then what is ahead by kickoff, then the week's finals.
    return [...live, ...ahead, ...played].take(cap).toList();
  }

  @override
  Widget build(BuildContext context) {
    // The feed decides what is live or over: the page chooses again as it
    // reports.
    final feed = QuantlayLiveScope.maybeOf(context);
    return FutureBuilder<_Choices>(
      future: choices,
      builder: (context, chosen) {
        final c = chosen.data;
        final pending = _weekPending;
        if (c != null && !pending) follow(pick(c, feed));
        return FutureBuilder<GameReading?>(
          future: reading,
          builder: (context, read) => FutureBuilder<GameIdentity?>(
            future: scene,
            builder: (context, bundle) {
              final home = _Home(
                reading: read.data,
                bundle: bundle.data,
                // Still choosing (or waiting for the week to say which
                // week it is) or reading, as against read and absent.
                waiting:
                    c == null ||
                    pending ||
                    (featuredId != null &&
                        read.connectionState != ConnectionState.done),
                gameId: featuredId,
                kickoff: featuredId == null ? null : c?.kickoffs[featuredId],
              );
              return _page(context, home);
            },
          ),
        );
      },
    );
  }

  Widget _page(BuildContext context, _Home h) {
    final space = context.qlSpacing;
    void open() => widget.onOpenGame(h.gameId);
    final sections = <Widget>[
      _Hero(
        home: h,
        explorer: widget.explorer,
        onOpen: open,
        onHow: widget.onWeek,
        others: _turns(context, h),
        readings: widget.readings,
        shown: heroGame,
      ),
      _Band(child: _Board(home: h)),
      _WhatYouGet(
        home: h,
        onWhatIf: () => widget.onWhatIf(h.gameId),
        follow: heroGame,
      ),
      // The evidence stands right after the claims it backs (a reader who
      // doubts the numbers should not scroll past the picks and the method
      // to find the held-out season); the bands alternate down the page.
      _Band(
        child: _Proof(
          record: h.reading?.record,
          onTrackRecord: widget.onTrackRecord,
        ),
      ),
      _YourPicks(home: h),
      _Band(
        key: how,
        child: _HowItWorks(home: h),
      ),
      _Coverage(
        onWeek: widget.onWeek,
        marginal: h.reading?.isMarginal == true,
      ),
      _Band(child: _Answers(home: h)),
      _Again(
        home: h,
        explorer: widget.explorer,
        onOpen: open,
        others: _turns(context, h),
      ),
      // The foot keeps the page's edges, as every other section's content
      // does.
      QPageFrame(child: QuantlayFooter(onExplorer: open)),
      SizedBox(height: QCompactScrollViewport.tail(context)),
    ];
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: QCompactScrollViewport(
        child: CustomScrollView(
          key: const ValueKey('home-scroll'),
          controller: scroll,
          scrollCacheExtent: switch (reach) {
            final r? => ScrollCacheExtent.viewport(r),
            null => null,
          },
          slivers: [
            // Built as they come into view: a phone lays out only what it
            // shows.
            SliverList.separated(
              itemCount: sections.length,
              separatorBuilder: (context, i) => SizedBox(
                height: i >= sections.length - 3
                    ? 0
                    : space.vertical(QSpace.hair),
              ),
              itemBuilder: (context, i) => sections[i],
            ),
          ],
        ),
      ),
    );
  }
}

/// The games with a published reading, and every scheduled kickoff.
class _Choices {
  const _Choices(this.published, this.kickoffs);
  final Set<String> published;
  final Map<String, DateTime> kickoffs;
}

/// What the page knows of the featured game: its reading, its saved bundle
/// and whether either is still on its way.
class _Home {
  const _Home({
    required this.reading,
    required this.bundle,
    required this.waiting,
    required this.gameId,
    this.kickoff,
  });
  final GameReading? reading;
  final GameIdentity? bundle;
  final bool waiting;
  final String? gameId;

  /// The schedule's kickoff.
  final DateTime? kickoff;

  bool get isMarginal => reading?.isMarginal == true;

  /// Players with a book line tonight, from the forecast's summary; 0 until
  /// a summary that counts them is read.
  int get playersWithProps => reading?.lineCoverage?.players ?? 0;

  /// The headline's second line in words (the hero counts its figure up):
  /// "from 38 players up." once the players with props are known, else
  /// "from the players up." (owner 2026-10-11: the figure is the players
  /// who play, "more familiar to the users' expectations").
  String get headline => playersWithProps == 0
      ? 'from the players up.'
      : 'from ${_thousands(playersWithProps)} '
            '${_plural(playersWithProps, 'player', 'players')} up.';

  ReadingProp? get featured {
    final r = reading;
    if (r == null) return null;
    for (final id in r.game.featured) {
      final p = r.prop(id);
      if (p != null && !p.binary) return p;
    }
    return r.props.where((p) => !p.binary).firstOrNull;
  }

  /// The prop whose last games and tonight's sims disagree most: "same prop,
  /// two answers".
  ReadingProp? get disagreement {
    final r = reading;
    if (r == null) return null;
    ReadingProp? best;
    var gap = 0.0;
    for (final p in r.props) {
      final past = p.past;
      if (past == null || past.window < 8 || p.binary || p.lean == null) continue;
      final d = (past.over / past.window - p.lean!.over / 100).abs();
      if (d > gap) {
        gap = d;
        best = p;
      }
    }
    return best;
  }

  /// The game's day by its kickoff on the reader's clock, as a sentence
  /// says it: "tonight", "today", its weekday within the week ahead, else
  /// "this week" (owner 2026-10-17: a 9:30 AM game read "tonight").
  String get day {
    final at = kickoff;
    if (at == null) return 'this week';
    final local = SlateSchedule.local(at);
    final now = SlateSchedule.local(DateTime.now());
    final today =
        local.year == now.year &&
        local.month == now.month &&
        local.day == now.day;
    if (today) return local.hour >= 17 ? 'tonight' : 'today';
    if (local.isBefore(now) || local.difference(now).inDays >= 6) {
      return 'this week';
    }
    return DateFormat.EEEE().format(local);
  }

  /// "Tonight's game", "Sunday's game": the game opening a sentence.
  String get when => '${day[0].toUpperCase()}${day.substring(1)}’s game';

  /// The same within one: "Open tonight's game", "Open Sunday's game".
  String get whenInline => '$day’s game';
}

String _plural(int n, String one, String many) => n == 1 ? one : many;

String _thousands(int? n) =>
    n == null ? '—' : NumberFormat.decimalPattern().format(n);

String _fmt(double? v) => v == null ? '—' :
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

/// A section of the page: its own vertical room, on the page's frame.
class _Section extends StatelessWidget {
  const _Section({required this.child, this.top, this.bottom});
  final Widget child;
  final QSpace? top, bottom;
  @override
  Widget build(BuildContext context) {
    final space = context.qlSpacing;
    return QPageFrame(
      top: space.vertical(top ?? QSpace.section),
      bottom: space.vertical(bottom ?? QSpace.section),
      child: child,
    );
  }
}

/// Your picks, as the front door shows them: the sides a reader keeps across
/// games, each with the count it was picked at and its state once the game
/// settles; two of tonight's strongest leans stand in as examples. Reading a
/// ticket photo and live tracking are marked as coming, never as working.
class _YourPicks extends StatelessWidget {
  const _YourPicks({required this.home});
  final _Home home;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType, scheme = context.qlScheme;
    final accent = QuantlayLandingTokens.of(context).copper;
    final r = home.reading;
    final examples = r == null || r.isMarginal
        ? const <ReadingProp>[]
        : ([...r.props.where((p) => p.lean != null && p.line != null)]..sort((a, b) => b.lean!.per100.compareTo(a.lean!.per100)))
              .take(2)
              .toList();
    final ways = [
      (
        Icons.touch_app_outlined,
        'Pick a side',
        'Over or under on any prop, in one tap. Your picks stay on this device.',
        false,
      ),
      (
        Icons.document_scanner_outlined,
        'Bring your ticket',
        'A photo of your ticket, read into its legs and matched to their lines.',
        true,
      ),
      (
        Icons.timeline,
        'Track the legs together',
        'See how the legs of a ticket move together, and how often they all land.',
        true,
      ),
    ];
    Widget way(IconData icon, String title, String body, bool coming) => _Rise(
      child: ReadingCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: context.qlSpacing.horizontal(QSpace.snug),
          children: [
            _Mark(child: Icon(icon, size: 18, color: accent)),
            Expanded(
              child: QColumn(
                crossAxisAlignment: CrossAxisAlignment.start,
                gap: QSpace.hair,
                children: [
                  Row(
                    spacing: 8,
                    children: [
                      Flexible(child: Text(title, style: type.label)),
                      if (coming)
                        Text(
                          'Coming',
                          style: type.kicker.copyWith(color: accent),
                        ),
                    ],
                  ),
                  Text(
                    body,
                    style: type.body.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return _Section(
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.roomy,
        children: [
          const _Head(
            title: 'Pick it. Track it. Settle it.',
            body: 'Keep the sides you like across every game. Each pick keeps the count it was picked at and settles with the box score: won, lost, push or void. Never a price.',
          ),
          // A wide page sets the example beside the ways in (owner
          // 2026-10-05, "better formatting for wide screen and desktop");
          // narrower, one above the other.
          Builder(
            builder: (context) {
              final example = r != null && examples.isNotEmpty
                  ? _Rise(
              child: ReadingCard(
                child: QColumn(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  gap: QSpace.snug,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text('Your picks', style: type.kicker)),
                        Text('Example', style: type.caption),
                      ],
                    ),
                    for (final p in examples)
                      Builder(
                        builder: (context) {
                          final pick = Pick.of(
                            r,
                            p,
                            p.lean!.side == LeanSide.over
                                ? PickSide.over
                                : PickSide.under,
                          );
                          return Row(
                            spacing: 8,
                            children: [
                              Expanded(
                                child: QColumn(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  gap: QSpace.hair,
                                  children: [
                                    Text(pick.label, style: type.body),
                                    Text(
                                      '${r.away} at ${r.home} · picked at ${pick.chance} in 100',
                                      style: type.caption,
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                r.settlement == null ? 'Open' : 'Settled',
                                style: type.label.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                  ],
                ),
              ),
            )
                  : null;
              final ways_ = QColumn(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.base,
                children: [
                  for (final (icon, title, body, coming) in ways)
                    way(icon, title, body, coming),
                  Text(
                    'Reading a ticket photo and live tracking are coming to Pro, \$9.99.',
                    style: type.caption,
                  ),
                ],
              );
              if (_stacked(context) || example == null) {
                return QColumn(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  gap: QSpace.roomy,
                  children: [?example, ways_],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: context.qlSpacing.horizontal(QSpace.section),
                children: [
                  Expanded(flex: 5, child: example),
                  Expanded(flex: 4, child: ways_),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// A banded section: the band step of the surface ladder, set apart by its
/// tone alone (owner 2026-10-16: "separate it without lines").
class _Band extends StatelessWidget {
  const _Band({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      ColoredBox(color: QuantlaySurfaces.of(context).band, child: child);
}

/// A section head on the page's left edge: the title says what the section
/// is, with no label above it, and an optional line under it.
class _Head extends StatelessWidget {
  const _Head({required this.title, this.body});
  final String title;
  final String? body;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType, compact = QCompact.of(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: type.measure),
        child: QColumn(
          crossAxisAlignment: CrossAxisAlignment.start,
          gap: QSpace.tight,
          children: [
            Semantics(
              header: true,
              headingLevel: 2,
              child: Text(
                title,
                style: compact ? type.compactTitle : type.displayMedium,
              ),
            ),
            if (body case final b?)
              Text(
                b,
                style: (compact ? type.compactBody : type.bodyLarge).copyWith(
                  color: context.qlScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A round mark for a step or a way in: filled in the landing's accent on
/// the well's tone, never outlined.
class _Mark extends StatelessWidget {
  const _Mark({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 36,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: QuantlaySurfaces.of(context).well,
    ),
    child: child,
  );
}

/// Waiting for the reading, or the reading cannot come.
class _Waiting extends StatelessWidget {
  const _Waiting({required this.home, required this.label});
  final _Home home;
  final String label;
  @override
  Widget build(BuildContext context) {
    if (home.waiting) {
      return LoadingSurface(
        label: label,
        height: 160,
        layout: SkeletonLayout.rows,
      );
    }
    return ReadingCard(
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.start,
        gap: QSpace.hair,
        children: [
          Text('Waiting', style: context.qlType.label),
          Text(
            'This game’s reading is not published yet. It follows the game’s saved forecast.',
            style: context.qlType.body,
          ),
        ],
      ),
    );
  }
}

/// A card rises 16 px into place the first time it scrolls into view
/// (300 ms, emphasized decelerate), within its own room: a transform, never
/// a fade (the CanvasKit rule). Under reduced motion it stands in place.
class _Rise extends StatefulWidget {
  const _Rise({required this.child});
  final Widget child;
  @override
  State<_Rise> createState() => _RiseState();
}

class _RiseState extends State<_Rise> with SingleTickerProviderStateMixin {
  late final rise = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );
  ScrollPosition? position;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      rise.value = 1;
      _stopWatching();
      return;
    }
    final next = Scrollable.maybeOf(context)?.position;
    if (next != position && rise.value == 0) {
      _stopWatching();
      position = next?..addListener(check);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => check());
  }

  void _stopWatching() {
    position?.removeListener(check);
    position = null;
  }

  /// Rises once its top is on screen, then stops watching the scroll.
  void check() {
    if (!mounted || rise.value > 0 || rise.isAnimating) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero).dy;
    if (top < MediaQuery.sizeOf(context).height * .92) {
      _stopWatching();
      rise.forward();
    }
  }

  @override
  void dispose() {
    _stopWatching();
    rise.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: rise,
    child: widget.child,
    builder: (context, child) => Transform.translate(
      offset: Offset(
        0,
        16 * (1 - Easing.emphasizedDecelerate.transform(rise.value)),
      ),
      child: child,
    ),
  );
}

// ------------------------------------------------------------------ hero

class _Hero extends StatefulWidget {
  const _Hero({
    required this.home,
    required this.explorer,
    required this.onOpen,
    required this.onHow,
    this.others = const [],
    this.readings,
    this.shown,
  });
  final _Home home;
  final ExplorerController explorer;
  final VoidCallback onOpen, onHow;

  /// The game the card is on, for the call card below.
  final ValueNotifier<GameReading?>? shown;

  /// The games the card turns to after its own.
  final List<ExplorerMember> others;
  final GameReadingRepository? readings;

  @override
  State<_Hero> createState() => _HeroState();
}

/// The hero's entrance ("Landing", 1a): the status rises, the headline's
/// two lines slide up out of their own line boxes, the players with props
/// count up in the headline, the lede and the actions rise after it, and the
/// figures count.
/// It plays once a session; under reduced motion the hero stands at its end.
class _HeroState extends State<_Hero> with SingleTickerProviderStateMixin {
  static bool _shown = false;

  /// The board's timing, in seconds from load.
  static const _length = 1.9;
  late final entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
    value: 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_shown) {
      _shown = true;
      if (!MediaQuery.disableAnimationsOf(context)) entrance.forward(from: 0);
    }
  }

  @override
  void initState() {
    super.initState();
    widget.shown?.addListener(_turned);
  }

  @override
  void didUpdateWidget(covariant _Hero old) {
    super.didUpdateWidget(old);
    if (old.shown != widget.shown) {
      old.shown?.removeListener(_turned);
      widget.shown?.addListener(_turned);
    }
  }

  /// The card turned: its game's numbers roll in.
  void _turned() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.shown?.removeListener(_turned);
    entrance.dispose();
    super.dispose();
  }

  Animation<double> at(
    double start,
    double end, [
    Curve curve = Easing.emphasizedDecelerate,
  ]) => CurvedAnimation(
    parent: entrance,
    curve: Interval(start / _length, end / _length, curve: curve),
  );

  /// The board's rise: 16 pixels up, no fade.
  Widget rise(Animation<double> t, Widget child) => AnimatedBuilder(
    animation: t,
    child: child,
    builder: (context, child) => Transform.translate(
      offset: Offset(0, 16 * (1 - t.value)),
      child: child,
    ),
  );

  /// A headline line sliding up out of its own line box.
  Widget line(Animation<double> t, Widget child) => ClipRect(
    child: AnimatedBuilder(
      animation: t,
      child: child,
      builder: (context, child) => FractionalTranslation(
        translation: Offset(0, 1.05 * (1 - t.value)),
        child: child,
      ),
    ),
  );

  /// A figure counting up to [value], held at the width of its end so the
  /// words around it never move.
  ///
  /// When the value changes (the card turned to another game) it rolls to
  /// the new one.
  Widget count(int value, Animation<double> t, TextStyle style) =>
      TweenAnimationBuilder<double>(
        tween: Tween(end: value.toDouble()),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : HeroRotation.turn + const Duration(milliseconds: 240),
        curve: Easing.emphasizedDecelerate,
        builder: (context, v, _) => Stack(
          alignment: AlignmentDirectional.centerEnd,
          children: [
            Opacity(opacity: 0, child: Text(_thousands(value), style: style)),
            AnimatedBuilder(
              animation: t,
              builder: (context, _) =>
                  Text(_thousands((v * t.value).round()), style: style),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final home = widget.home, explorer = widget.explorer;
    final onOpen = widget.onOpen, onHow = widget.onHow;
    final type = context.qlType, scheme = context.qlScheme;
    final compact = QCompact.of(context);
    final result = GameResult.read(context, home.gameId);
    final r = home.reading;
    final week = r?.week ?? home.bundle?.week;
    // When and where, at the second size under the headline: the visitor's
    // first question is answered in words, not in a tag above it.
    final status = rise(
      at(.25, .75),
      _Status(home: home, result: result, week: week),
    );
    // The engine's figure in the headline, counting up (owner 2026-10-11:
    // "from the players up is correct because we replaced the engine
    // however we need the same formatting"): the players with props for
    // the game. Until a summary counts them the line reads without one; the
    // simulator's "played 8,192 times" is gone, never shown while loading.
    final n = home.playersWithProps;
    // The two lines the board sets: they share a line when it is wide
    // enough, and each slides up out of its own box. A line never breaks
    // (two lines at every width): too long for the column, both lines step
    // down together, to no less than [_fitFloor] of their size; past that,
    // as enlarged text can take them, they wrap rather than shrink further.
    final title = LayoutBuilder(
      builder: (context, box) {
        var heading = compact ? type.compactTitle : type.displayLarge;
        final second = n == 0
            ? home.headline
            : 'from ${_thousands(n)} ${_plural(n, 'player', 'players')} up.';
        double width(String text) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: heading),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          )..layout();
          final w = painter.width;
          painter.dispose();
          return w;
        }

        final widest = math.max(width('${home.when},'), width(second));
        if (widest > box.maxWidth) {
          final fit = math.max(_fitFloor, box.maxWidth / widest);
          heading = heading.copyWith(fontSize: heading.fontSize! * fit);
        }
        final figure = heading.copyWith(
          color: QuantlayReadingColors.of(context).over,
        );
        return Semantics(
          header: true,
          headingLevel: 1,
          label: '${home.when}, ${home.headline}',
          child: ExcludeSemantics(
            child: Wrap(
              spacing: heading.fontSize! * .25,
              children: [
                line(at(.1, .8), Text('${home.when},', style: heading)),
                line(
                  at(.22, .92),
                  n == 0
                      ? Text(home.headline, style: heading)
                      : Text.rich(
                          TextSpan(
                            children: [
                              const TextSpan(text: 'from '),
                              WidgetSpan(
                                alignment: PlaceholderAlignment.baseline,
                                baseline: TextBaseline.alphabetic,
                                child: count(
                                  n,
                                  at(.22, 1.62, Curves.easeOutCubic),
                                  figure,
                                ),
                              ),
                              TextSpan(
                                text: ' ${_plural(n, 'player', 'players')} up.',
                              ),
                            ],
                          ),
                          style: heading,
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
    final lede = rise(
      at(.35, .95),
      Text(
        // The engine's own terms: a forecast for every player line and
        // both teams, read from the rosters, their units and coaches; no
        // sims, so nothing "hits" or "flips".
        landingLede(heldOut: r?.record?.season),
        style: (compact ? type.compactBody : type.bodyLarge).copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
    // A visitor sent for the guided demo (docs/demo/README.md) is offered
    // it first; tonight's game stays one tap away, and the tour covers the
    // week.
    final demo = DemoScope.maybeOf(context);
    final actions = [
      if (demo != null && demo.offered)
        QAction(
          key: const ValueKey('landing-start-demo'),
          label: 'Start demo',
          icon: Icons.play_arrow_rounded,
          onPressed: demo.start,
        ),
      QAction(
        label: result.over ? 'See how it landed' : 'Open ${home.whenInline}',
        role: demo != null && demo.offered
            ? QActionRole.dismiss
            : QActionRole.primary,
        onPressed: home.gameId == null ? null : onOpen,
      ),
      // The week's page, the way on from tonight's game (owner
      // 2026-10-05: "explore the week and go to the week page").
      if (demo == null || !demo.offered)
        QAction(
          label: 'Explore the week',
          role: QActionRole.dismiss,
          trailingIcon: Icons.arrow_forward,
          onPressed: onHow,
        ),
    ];
    // The numbers are the game on the card (owner 2026-10-06: "only the
    // numbers … they animate to match the card scene"): they roll as it
    // turns; the words stay the featured game's.
    final onCard = widget.shown?.value ?? r;
    // The figures count as they rise, as the board's do.
    final counting = at(.5, 1.9, Curves.easeOutCubic);
    // The engine's figures, each a count and what it counts, read the same
    // by the eye and the screen reader: the players with props and the book
    // lines answered once the summary counts them, else its player
    // forecasts. Findings only: how many periods it reads is a feature, not
    // a figure. Nothing while the reading loads.
    final lines = onCard?.lineCoverage;
    final marginal = onCard?.isMarginal == true;
    final figuresOf = <(int, String)>[
      if (lines != null && lines.players > 0) ...[
        (
          lines.players,
          _plural(lines.players, 'player with props', 'players with props'),
        ),
        (
          lines.props,
          _plural(lines.props, 'book line answered', 'book lines answered'),
        ),
      ] else if (marginal)
        (onCard!.propsCount ?? onCard.props.length, 'player forecasts'),
    ];
    final stats = [
      for (final (n, words) in figuresOf) (count(n, counting, type.dataMedium), words),
    ];
    final figures = rise(
      at(.5, .8),
      Semantics(
        container: true,
        label: [
          for (final (n, words) in figuresOf) '${_thousands(n)} $words',
        ].join(', '),
        child: ExcludeSemantics(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: context.qlSpacing.horizontal(
              compact ? QSpace.snug : QSpace.section,
            ),
            children: [
              for (final (n, label) in stats)
                Flexible(
                  child: QColumn(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    gap: QSpace.hair,
                    children: [
                      // A figure wider than its column scales down to it,
                      // never over the next (5,964 / 6,513 beside 2025).
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: n,
                      ),
                      Text(
                        label,
                        style: type.caption.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    final words = QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.base,
      children: [
        title,
        Align(alignment: AlignmentDirectional.centerStart, child: status),
        lede,
        rise(
          at(.45, 1.05),
          compact
              ? QColumn(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  gap: QSpace.base,
                  children: actions,
                )
              : Wrap(
                  spacing: context.qlSpacing.horizontal(QSpace.snug),
                  runSpacing: context.qlSpacing.vertical(QSpace.snug),
                  children: actions,
                ),
        ),
        figures,
      ],
    );
    // The phone-in-a-phone is gone (owner 2026-10-05): the board's card
    // stands in its place, who wins before kickoff and live in play (4a,
    // 4b). The turning call (4c) is the call's example under What you get.
    final turning = widget.readings != null && widget.others.isNotEmpty;
    // Only a turning card tells the call card which game it is on. One that
    // does not turn (a week with no other game to turn to) leaves what a
    // turning card last said stale: the call card then keeps to the
    // featured reading, as it does without a hero to follow.
    if (!turning && widget.shown?.value != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.shown?.value = null;
      });
    }
    final card = !turning
        ? HeroGameCard(
            reading: home.reading,
            bundle: home.bundle,
            assets: explorer.repository.assets,
            waiting: home.waiting,
            started: result.live || result.over,
          )
        : HeroRotation(
            reading: home.reading,
            bundle: home.bundle,
            assets: explorer.repository.assets,
            waiting: home.waiting,
            started: result.live || result.over,
            others: widget.others,
            readings: widget.readings!,
            shown: widget.shown,
            most: _turnOthers(context) + 1,
          );
    // The demo's first steps point here.
    final art = DemoAnchor(id: 'hero', child: card);
    return _Section(
      top: QSpace.roomy,
      child: _stacked(context)
          ? QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.section,
              children: [words, art],
            )
          // Side by side from the top: the words do not float beside the
          // card's middle.
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: context.qlSpacing.horizontal(QSpace.section) * 2,
              children: [
                Expanded(child: words),
                SizedBox(width: 520, child: art),
              ],
            ),
    );
  }
}

/// The least a headline steps down to keep to its two lines.
const _fitFloor = .72;

/// The page's pairs, words beside their thing, stand side by side only on
/// the desktop; from 820 to 1100 they stack, as every page does
/// ([QPageWidth]).
bool _stacked(BuildContext context) =>
    QPageWidth.of(context) != QPageWidth.desktop;

/// The game's state as a status tag: live (with the pip, the one thing that
/// breathes), final with its score, or its week and kickoff to come.
class _Status extends StatelessWidget {
  const _Status({required this.home, required this.result, this.week});
  final _Home home;
  final GameResult result;
  final int? week;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final ink = QuantlayReadingColors.of(context);
    final r = home.reading;
    final kickoff = home.kickoff;
    final words = switch (result) {
      _ when result.live => 'Live now · NFL Week ${week ?? ''}'.trim(),
      _ when result.over && r != null =>
        'Final · ${r.away} ${result.away} – ${r.home} ${result.home}',
      _ when kickoff != null =>
        'NFL Week ${week ?? ''} · ${SlateSchedule.kickoffLabel(kickoff)}',
      _ => week == null ? 'NFL' : 'NFL Week $week',
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        if (result.live) LivePip(color: ink.over),
        Flexible(child: Text(words, style: type.bodyEmphasis)),
      ],
    );
  }
}

// ------------------------------------------------------------------ the board

class _Board extends StatelessWidget {
  const _Board({required this.home});
  final _Home home;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final compact = QCompact.of(context);
    final coverage = home.reading?.coverage;
    // The phone's row scrolls ("Landing", 1a), so it holds every family;
    // the wide page sets its twelve on one line.
    final families = compact
        ? coverage?.families.toList()
        : coverage?.families.take(12).toList();
    return _Section(
      top: QSpace.roomy,
      bottom: QSpace.roomy,
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: [
          // The band's claim as its heading, the books it reads under it.
          Semantics(
            header: true,
            headingLevel: 2,
            child: Text(
              'Every line on the board, answered',
              style: compact ? type.compactHeadline : type.headline,
            ),
          ),
          if (coverage != null)
            Text(
              'Lines from ${coverage.books} '
              '${_plural(coverage.books, 'book', 'books')}, each family '
              'with its count.',
              style: type.body.copyWith(
                color: context.qlScheme.onSurfaceVariant,
              ),
            ),
          if (families == null || families.isEmpty)
            Text(
              home.waiting
                  ? 'Reading the board…'
                  : 'This game’s board is not published yet.',
              style: type.caption,
            )
          else if (compact)
            // One row that scrolls sideways and fades at the right edge, so
            // the board reads as more than fits, never as a stack of rows.
            ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => const LinearGradient(
                colors: [Colors.white, Colors.white, Colors.transparent],
                stops: [0, .85, 1],
              ).createShader(bounds),
              // The fade says there is more; a scrollbar would say it twice.
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context)
                    .copyWith(scrollbars: false),
                child: SingleChildScrollView(
                  key: const ValueKey('board-families'),
                  scrollDirection: Axis.horizontal,
                  // The last chip can scroll clear of the fade.
                  padding: const EdgeInsetsDirectional.only(end: 56),
                  child: Row(
                    spacing: 8,
                    children: [for (final f in families) _family(context, f)],
                  ),
                ),
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final f in families) _family(context, f)],
            ),
        ],
      ),
    );
  }

  /// A family of lines and how many the board answers, on the sheet's tone
  /// over the band's: set apart by tone, never outlined.
  Widget _family(BuildContext context, ({String label, int lines}) f) {
    final type = context.qlType;
    return Semantics(
      label: '${f.label}, ${_thousands(f.lines)} lines',
      child: ExcludeSemantics(
        child: Container(
          padding: context.qlSpacing.chipPadding,
          decoration: BoxDecoration(
            color: QuantlaySurfaces.of(context).sheet,
            borderRadius: BorderRadius.circular(
              QuantlayActionTokens.chipCorner,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Text(f.label, style: type.labelMedium),
              Text(
                _thousands(f.lines),
                style: type.labelMedium.copyWith(
                  color: context.qlScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ what you get

class _WhatYouGet extends StatelessWidget {
  const _WhatYouGet({
    required this.home,
    required this.onWhatIf,
    this.follow,
  });
  final _Home home;
  final VoidCallback onWhatIf;

  /// The hero card's game, which the call's example follows.
  final ValueNotifier<GameReading?>? follow;
  @override
  Widget build(BuildContext context) {
    final p = home.featured, d = home.disagreement;
    final r = home.reading;
    // Loading: each thing keeps its place as a still skeleton. Absent (no
    // reading for the game): one note for the section, and the four things
    // as words alone, never four identical waiting cards.
    final absent = r == null && !home.waiting;
    Widget? example(String label, Widget? Function() build) => home.waiting
        ? LoadingSurface(label: label, height: 160, layout: SkeletonLayout.rows)
        : build();
    final features = [
      _Feature(
        title: 'The call: how often it hits',
        body: 'See each player’s forecast and its published range. Available chances are shown as a number in 100.',
        // The strongest calls one at a time (4c, owner 2026-10-05: "the top
        // replaces the bottom"); the featured prop alone when the reading
        // has no calls to turn.
        card: example(
          'The call',
          () => r != null && HeroGameCard.calls(r).isNotEmpty
              ? HeroCallCard(reading: r, follow: follow)
              : p == null
              ? null
              : _PropCall(prop: p),
        ),
      ),
      _Feature(
        title: 'The why: history and the forecast',
        body: 'A player’s recent games beside what this game’s forecast expects, with the reason when the two disagree.',
        card: example('The why', () => d == null ? null : _Why(prop: d)),
        unavailable: _unavailable,
        flip: true,
      ),
      _Feature(
        title: 'The matchup: the edge, layer by layer',
        body: 'The layers where one team leans on the other, each a bar toward a side, with the numbers behind it.',
        card: example(
          'The matchup',
          () => r == null ? null : _Matchup(reading: r),
        ),
        unavailable: _unavailable,
      ),
      _Feature(
        title: 'What if: pick a scene, watch the call move',
        body: 'Scenes such as a workload or who leads at half, and how often the call lands in each.',
        card: example(
          'What if…',
          () => p == null || r == null
              ? null
              : _Scenes(reading: r, prop: p, onWhatIf: onWhatIf),
        ),
        unavailable: _unavailable,
        flip: true,
      ),
    ];
    return _Section(
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.section,
        children: [
          const _Head(title: 'More than a hit rate'),
          if (absent)
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: _Waiting(home: home, label: 'What you get'),
              ),
            ),
          ...features,
        ],
      ),
    );
  }
}

/// One thing a reader gets: its words, and the thing itself from the game's
/// reading. Side by side on the desktop, alternating sides, from the top.
class _Feature extends StatelessWidget {
  const _Feature({
    required this.title,
    required this.body,
    required this.card,
    this.unavailable,
    this.flip = false,
  });
  final String title, body;

  /// The thing itself; without one the words stand alone.
  final Widget? card;

  /// What the words add when there is no card: the row says what the feature
  /// is, and with nothing to show for this forecast, that it is not here.
  /// (A card that is there carries its own waiting and unavailable states.)
  final String? unavailable;
  final bool flip;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final compact = QCompact.of(context);
    final words = QColumn(
      crossAxisAlignment: CrossAxisAlignment.start,
      gap: QSpace.snug,
      children: [
        Semantics(
          header: true,
          headingLevel: 3,
          child: Text(
            title,
            style: compact ? type.compactHeadline : type.headline,
          ),
        ),
        Text(
          body,
          style: (compact ? type.compactBody : type.bodyLarge).copyWith(
            color: context.qlScheme.onSurfaceVariant,
          ),
        ),
        if (card == null && unavailable != null)
          Text(
            unavailable!,
            style: type.body.copyWith(
              color: context.qlScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
    final thing = card;
    if (thing == null) {
      // Words alone, at a reading width.
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: words,
        ),
      );
    }
    final risen = _Rise(child: thing);
    if (_stacked(context)) {
      return QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.base,
        children: [words, risen],
      );
    }
    final pair = [Expanded(child: words), Expanded(child: risen)];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: context.qlSpacing.horizontal(QSpace.section) * 2,
      children: flip ? pair.reversed.toList() : pair,
    );
  }
}

/// The call: a prop's lean, its number and its twenty dots.
class _PropCall extends StatelessWidget {
  const _PropCall({required this.prop});
  final ReadingProp prop;
  @override
  Widget build(BuildContext context) {
    final p = prop, type = context.qlType, scheme = context.qlScheme;
    if (p.isMarginal) return PropCard(prop: p, onOpen: () {});
    final who = [?p.player.position, p.player.team, p.words].join(' · ');
    final list = QuantlayListTheme.of(context);
    return ReadingCard(
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: [
          // The player as the game page shows him (owner 2026-09-29): his
          // headshot in his position's shape, M3's 40 dp list avatar, 16 dp
          // to the words.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: list.gap,
            children: [
              PlayerAvatar(player: p.player, size: list.avatar),
              Expanded(
                child: QColumn(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  gap: QSpace.hair,
                  children: [
                    Text(p.player.name, style: type.label),
                    Text(
                      who,
                      style: type.caption.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: context.qlSpacing.chipPadding,
                decoration: BoxDecoration(
                  color: QuantlaySurfaces.of(context).well,
                  borderRadius: BorderRadius.circular(
                    QuantlayActionTokens.chipCorner,
                  ),
                ),
                child: Text(_fmt(p.line), style: type.dataStrong),
              ),
            ],
          ),
          // The call and its count share a line while they fit, else the
          // count takes the next one: never past the card's edge.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 12,
            runSpacing: 4,
            children: [
              LeanMark(p.lean!),
              InHundred(
                p.lean!.per100,
                style: type.dataLarge,
                unit: 'in 100 sims',
              ),
            ],
          ),
          DotStrip(under: p.lean!.under, size: 11),
          Text(
            'Each dot is 5 of 100 simulated games',
            style: type.caption.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

/// The why: his last games against the line beside tonight's sims, and the
/// reason they disagree.
class _Why extends StatelessWidget {
  const _Why({required this.prop});
  final ReadingProp prop;
  @override
  Widget build(BuildContext context) {
    final p = prop;
    if (p.isMarginal || p.past == null || p.lean == null) return const SizedBox.shrink();
    final past = p.past!;
    final type = context.qlType, scheme = context.qlScheme;
    final ink = QuantlayReadingColors.of(context);
    final history = past.over * 2 >= past.window ? 'over' : 'under';
    final tonight = p.lean!.side == LeanSide.over ? 'over' : 'under';
    Widget tile(
      String kicker,
      String figure,
      String unit,
      String note, {
      bool lit = false,
      Color? noteInk,
    }) => Container(
      padding: context.qlSpacing.controlPadding,
      // The lit tile in a wash of the landing's copper over the well's tone:
      // told by its tone, never an outline.
      decoration: BoxDecoration(
        color: lit
            ? Color.alphaBlend(
                QuantlayLandingTokens.of(context).copper.withValues(alpha: .14),
                QuantlaySurfaces.of(context).well,
              )
            : QuantlaySurfaces.of(context).well,
        borderRadius: BorderRadius.circular(context.qlShapes.md),
      ),
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.start,
        gap: QSpace.hair,
        children: [
          Text(kicker, style: type.kicker),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: figure, style: type.dataMedium),
                TextSpan(text: ' $unit', style: type.label),
              ],
            ),
          ),
          Text(note, style: type.caption.copyWith(color: noteInk)),
        ],
      ),
    );
    return ReadingCard(
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: [
          Text(
            '${p.player.name} · ${p.words} · line ${_fmt(p.line)}',
            style: type.label,
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Expanded(
                child: tile(
                  'Last ${past.window} games',
                  '${history == 'over' ? past.over : past.window - past.over}',
                  history,
                  'looks like an $history',
                ),
              ),
              Expanded(
                child: tile(
                  'The forecast',
                  '${p.lean!.over}',
                  'in 100 over',
                  'leans $tonight',
                  lit: true,
                  noteInk: p.lean!.side == LeanSide.over ? ink.over : ink.under,
                ),
              ),
            ],
          ),
          if (p.reasons.firstOrNull case final reason?)
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: 'Why: ', style: type.label),
                  TextSpan(
                    text: reason.text,
                    style: type.body.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The matchup: the two layers that lean hardest, each a bar toward the
/// side it favours, with the number behind it.
class _Matchup extends StatelessWidget {
  const _Matchup({required this.reading});
  final GameReading reading;
  @override
  Widget build(BuildContext context) {
    final r = reading, type = context.qlType;
    final edges = [
      for (final e in r.game.edges)
        if (!e.neutral) e,
    ]..sort((a, b) => b.strength.compareTo(a.strength));
    final shown = edges.take(2).toList();
    final leader = r.game.win[r.away]! > r.game.win[r.home]! ? r.away : r.home;
    return ReadingCard(
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '◀ ${teamName(r, r.away)}',
                  style: type.kicker,
                ),
              ),
              Text(
                '${teamName(r, r.home)} ▶',
                style: type.kicker,
              ),
            ],
          ),
          if (shown.isEmpty)
            Text('No layer leans either way in this game.', style: type.body)
          else
            for (final e in shown)
              QColumn(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.hair,
                children: [
                  Text(e.name, style: type.label),
                  EdgeMeter(
                    towardAway: e.side == r.away
                        ? true
                        : e.side == r.home
                        ? false
                        : null,
                    strength: e.strength,
                    // The leader's side teal, the other mineral, as on the
                    // game page.
                    color: QuantlayBarTokens.of(
                      context,
                    ).forSide(e.side, leader),
                  ),
                  Text(
                    e.text,
                    style: type.body.copyWith(
                      color: context.qlScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
        ],
      ),
    );
  }
}

/// What if: the featured prop's scenes from tonight's sims (a workload, a
/// halftime script), each with where the call goes; choosing one says it.
class _Scenes extends StatefulWidget {
  const _Scenes({
    required this.reading,
    required this.prop,
    required this.onWhatIf,
  });
  final GameReading reading;
  final ReadingProp prop;
  final VoidCallback onWhatIf;
  @override
  State<_Scenes> createState() => _ScenesState();
}

class _ScenesState extends State<_Scenes> {
  int chosen = 0;

  /// Each scene: what it asks, how the reader says it, and the over's
  /// chance in it.
  List<({String label, String sentence, int over})> get scenes {
    final r = widget.reading, p = widget.prop;
    String script(String key) => switch (key) {
      'away_lead_half' => '${teamName(r, r.away)} lead at half',
      'home_lead_half' => '${teamName(r, r.home)} lead at half',
      'close_half' => 'Close at half',
      _ => key,
    };
    return [
      for (final f in p.flip)
        (label: f.scene, sentence: 'he gets ${f.scene}', over: f.over),
      for (final e in p.byScript.entries)
        (
          label: script(e.key),
          sentence: e.key == 'close_half'
              ? 'it is close at half'
              : 'the ${script(e.key).replaceFirst(' lead at half', '')} lead at half',
          over: e.value,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.prop, type = context.qlType;
    if (widget.reading.isMarginal) {
      return ReadingCard(child: Text(
        'Conditional outcomes are not available for this forecast.', style: type.body));
    }
    final ink = QuantlayReadingColors.of(context);
    final all = scenes;
    if (all.isEmpty) {
      return ReadingCard(
        child: QColumn(
          crossAxisAlignment: CrossAxisAlignment.start,
          gap: QSpace.snug,
          children: [
            Text(
              'This game’s forecast holds no scene that moves this call yet.',
              style: type.body,
            ),
            QAction(
              label: 'Build your own',
              role: QActionRole.dismiss,
              onPressed: widget.onWhatIf,
            ),
          ],
        ),
      );
    }
    final pick = all[chosen.clamp(0, all.length - 1)];
    final base = p.lean!.over;
    return ReadingCard(
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: [
          Text(
            '${p.player.name} · ${p.words} over ${_fmt(p.line)}',
            style: type.label,
          ),
          // One row that scrolls sideways (owner 2026-10-06: "horizontal
          // scroll those filters"), as the Players tab's positions do.
          QScrollPolicy(
            kind: QScrollKind.custom,
            child: SizedBox(
              width: double.infinity,
              child: SingleChildScrollView(
                key: const ValueKey('whatif-scenarios'),
                scrollDirection: Axis.horizontal,
                child: Row(
                  spacing: context.qlSpacing.horizontal(QSpace.tight),
                  children: [
                    for (final (i, s) in all.take(4).indexed)
                      QChip(
                        s.label,
                        readout: '${s.over}',
                        selected: i == chosen,
                        onTap: () => setState(() => chosen = i),
                      ),
                  ],
                ),
              ),
            ),
          ),
          Semantics(
            liveRegion: true,
            label:
                'If ${pick.sentence}, the over goes from $base to ${pick.over} in 100.',
            excludeSemantics: true,
            // The one number that changed counts to its new value (300 ms).
            child: TweenAnimationBuilder<int>(
              tween: IntTween(begin: base, end: pick.over),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 300),
              curve: Easing.standard,
              builder: (context, shown, _) => Text.rich(
                TextSpan(
                  style: type.body,
                  children: [
                    TextSpan(text: 'If ${pick.sentence}, the over goes from '),
                    TextSpan(text: '$base', style: type.dataStrong),
                    const TextSpan(text: ' to '),
                    TextSpan(
                      text: '$shown',
                      style: type.dataStrong.copyWith(
                        color: pick.over >= base ? ink.over : ink.under,
                      ),
                    ),
                    const TextSpan(text: ' in 100.'),
                  ],
                ),
              ),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: QAction(
              label: 'Build your own',
              role: QActionRole.dismiss,
              onPressed: widget.onWhatIf,
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ how it works

class _HowItWorks extends StatelessWidget {
  const _HowItWorks({required this.home});
  final _Home home;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType, scheme = context.qlScheme;
    final accent = QuantlayLandingTokens.of(context).copper;
    final steps = [
      (
        'Every player’s usual',
        'Workload, yards per touch, big plays, from every snap he’s played.',
      ),
      (
        'The game’s matchup',
        'The defense he faces, both coaching staffs, the quarterback who starts.',
      ),
      (
        'One connected forecast',
        'The player and unit graph predicts each available outcome and its range.',
      ),
    ];
    Widget step(int n, String title, String body) => _Rise(
      child: ReadingCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: context.qlSpacing.horizontal(QSpace.snug),
          children: [
            _Mark(
              child: Text('$n', style: type.dataStrong.copyWith(color: accent)),
            ),
            Expanded(
              child: QColumn(
                crossAxisAlignment: CrossAxisAlignment.start,
                gap: QSpace.hair,
                children: [
                  Text(title, style: type.label),
                  Text(
                    body,
                    style: type.body.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return _Section(
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.roomy,
        children: [
          const _Head(title: 'Built from the players up'),
          Builder(
            builder: (context) => _stacked(context)
                ? QColumn(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    gap: QSpace.snug,
                    children: [
                      for (final (i, s) in steps.indexed)
                        step(i + 1, s.$1, s.$2),
                    ],
                  )
                : IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: context.qlSpacing.horizontal(QSpace.base),
                      children: [
                        for (final (i, s) in steps.indexed)
                          Expanded(child: step(i + 1, s.$1, s.$2)),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ coverage

class _Coverage extends StatelessWidget {
  const _Coverage({required this.onWeek, required this.marginal});
  final VoidCallback onWeek;

  /// The reading on the page is the marginal engine's, which has no tipping
  /// points or joint outcomes.
  final bool marginal;
  List<(IconData, String, String)> get _items => landingCoverageItems(marginal: marginal);
  @override
  Widget build(BuildContext context) {
    final type = context.qlType, scheme = context.qlScheme;
    final accent = QuantlayLandingTokens.of(context).copper;
    return _Section(
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.roomy,
        children: [
          const _Head(
            title: 'Every NFL game, every week',
            body: 'Available forecasts are published by game and horizon.',
          ),
          LayoutBuilder(
            builder: (context, box) {
              final columns = box.maxWidth < 600 ? 2 : 3;
              final gap = context.qlSpacing.horizontal(QSpace.base);
              final width = (box.maxWidth - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: context.qlSpacing.vertical(QSpace.roomy),
                children: [
                  for (final (icon, title, body) in _items)
                    SizedBox(
                      width: width,
                      child: QColumn(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        gap: QSpace.tight,
                        children: [
                          Icon(icon, size: 22, color: accent),
                          Text(title, style: type.label),
                          Text(
                            body,
                            style: type.body.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
          Center(
            child: QAction(
              label: 'See this week’s games',
              role: QActionRole.dismiss,
              onPressed: onWeek,
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ proof

class _Proof extends StatelessWidget {
  const _Proof({required this.record, required this.onTrackRecord});
  final ReadingRecord? record;
  final VoidCallback onTrackRecord;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType, scheme = context.qlScheme;
    final ink = QuantlayReadingColors.of(context);
    final compact = QCompact.of(context);
    final r = record;
    final season = r?.season;
    final checks = r?.checks ?? const <ReadingCheck>[];
    // A figure never wraps: it scales down inside its room instead.
    Widget figure(String n, String label) => QColumn(
      crossAxisAlignment: CrossAxisAlignment.start,
      gap: QSpace.hair,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(n, style: type.dataMedium, maxLines: 1),
        ),
        Text(
          label,
          style: type.caption.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );
    final figures = [
      figure('${r?.games ?? '—'}', 'games checked'),
      figure(r?.playerWorkloads ?? '—', 'player workloads checked'),
    ];
    Widget check(ReadingCheck c) => _Rise(
      child: ReadingCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: context.qlSpacing.horizontal(QSpace.snug),
          children: [
            Semantics(
              label: c.ok ? 'Held' : 'Missed',
              child: ExcludeSemantics(
                child: Text(
                  c.ok ? '✓' : '!',
                  style: type.label.copyWith(
                    color: c.ok ? ink.over : ink.under,
                  ),
                ),
              ),
            ),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: c.ok ? '${c.subject} ' : '${c.subject}: ',
                      style: type.label,
                    ),
                    TextSpan(
                      text: c.ok ? c.text : '${c.text} We show our misses too.',
                      style: type.body.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final list = QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.snug,
      children: [
        if (checks.isEmpty)
          ReadingCard(
            child: Text(
              r?.summary ?? 'Validation results are not published for this forecast.',
              style: type.body,
            ),
          )
        else
          for (final c in checks) check(c),
      ],
    );
    final link = QAction(
      label: 'See the full track record',
      role: QActionRole.dismiss,
      trailingIcon: Icons.arrow_forward,
      onPressed: onTrackRecord,
    );
    final title = r == null ? 'Track record' : 'Tested on a season it never saw';
    final body = r == null ? 'Validation results appear here when they are published.' : 'We held out all of $season, built the model without it, then checked every game.';
    return _Section(
      child: Builder(
        builder: (context) {
          if (_stacked(context)) {
            return QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.roomy,
              children: [
                _Head(title: title, body: body),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: context.qlSpacing.horizontal(QSpace.snug),
                  children: [
                    for (final f in figures)
                      Expanded(child: ReadingCard(child: f)),
                  ],
                ),
                list,
                Center(child: link),
              ],
            );
          }
          // As the desktop board sets it: the claim, its two figures and the
          // way to the record on the left; what held and what missed on the
          // right.
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: context.qlSpacing.horizontal(QSpace.section) * 2,
            children: [
              SizedBox(
                width: 460,
                child: QColumn(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  gap: QSpace.base,
                  children: [
                    Semantics(
                      header: true,
                      headingLevel: 2,
                      child: Text(
                        title,
                        style: compact ? type.compactTitle : type.displayMedium,
                      ),
                    ),
                    Text(
                      body,
                      style: type.bodyLarge.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: context.qlSpacing.horizontal(QSpace.roomy),
                      children: [for (final f in figures) Flexible(child: f)],
                    ),
                    link,
                  ],
                ),
              ),
              Expanded(child: list),
            ],
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------------ answers

class _Answers extends StatelessWidget {
  const _Answers({required this.home});
  final _Home home;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType, scheme = context.qlScheme;
    final r = home.reading;
    final record = r?.record;
    final answers = [
      (
        'Does Quantlay give picks?',
        'No. Each outcome gets a number or a range, and what you do with it is yours. A pick you save stays on your device.',
      ),
      (
        'What does “70 in 100” mean?',
        'A 70% chance, said as a count: in 100 games like this one, the outcome happens in 70. Every number keeps its source and method.',
      ),
      (
        'How is this different from hit rates?',
        'A hit rate summarizes recorded games. This forecast uses player, unit and opponent information for the selected matchup.',
      ),
      (
        'How do you know it works?',
        record == null ? 'Validation results are not published for this forecast.' : 'We held out the whole ${record.season} season, built the model without it, then checked every game: ${record.games} games and ${record.playerWorkloads} player workloads. Where it missed, we say so.',
      ),
      (
        'Which games are covered?',
        'Every NFL game, as its forecast publishes each week. The week page lists the games and how far ahead each is forecast.',
      ),
      (
        'Is it free?',
        'Yes. Reading the forecasts is free, with nothing to install and no account. Pro is \$9.99; ticket reading and live tracking are coming to it.',
      ),
    ];
    return _Section(
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.roomy,
        children: [
          const _Head(title: 'Questions, answered'),
          LayoutBuilder(
            builder: (context, box) {
              final wide = !_stacked(context);
              final gap = context.qlSpacing.horizontal(QSpace.base);
              final width = wide ? (box.maxWidth - gap) / 2 : box.maxWidth;
              return Wrap(
                spacing: gap,
                runSpacing: context.qlSpacing.vertical(QSpace.snug),
                children: [
                  for (final (i, (q, a)) in answers.indexed)
                    SizedBox(
                      width: width,
                      child: _Rise(
                        child: ReadingCard(
                          child: QExpansionTile(
                            initiallyExpanded: i == 0,
                            tilePadding: EdgeInsets.zero,
                            childrenPadding: EdgeInsets.zero,
                            expandedAlignment: Alignment.centerLeft,
                            title: Text(q, style: type.label),
                            children: [
                              Text(
                                a,
                                style: type.body.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ the close

/// The game again at the page's foot: its scene, its headline and the way
/// in.
class _Again extends StatelessWidget {
  const _Again({
    required this.home,
    required this.explorer,
    required this.onOpen,
    this.others = const [],
  });
  final _Home home;
  final ExplorerController explorer;
  final VoidCallback onOpen;

  /// The games its scene turns through after its own.
  final List<ExplorerMember> others;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType, scheme = context.qlScheme;
    final compact = QCompact.of(context);
    final r = home.reading, b = home.bundle;
    final result = GameResult.read(context, home.gameId);
    final lead = r == null || r.game.win[r.away] == null || r.game.win[r.home] == null
        ? null
        : (r.game.win[r.away]! >= r.game.win[r.home]! ? r.away : r.home);
    final line = r == null || lead == null
        ? 'No install needed.'
        : result.over
        ? 'Final: ${r.away} ${result.away} – ${r.home} ${result.home} · see where it landed'
        : '${teamName(r, lead)} ${r.game.win[lead]} in 100 · no install needed';
    final scene = b == null
        ? const LoadingSurface(
            label: 'The game',
            height: 180,
            layout: SkeletonLayout.scene,
          )
        // The top's header, scene and teams, turning slowly through the
        // games (owner 2026-10-05).
        : GameHeroHeaderRotation(
            first: b,
            others: others,
            assets: explorer.repository.assets,
            most: _turnOthers(context) + 1,
          );
    final words = QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.base,
      children: [
        Semantics(
          header: true,
          headingLevel: 2,
          child: Text(
            '${home.when}, ${home.headline}',
            style: compact ? type.compactTitle : type.displayMedium,
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: QAction(
            label: result.over
                ? 'See how it landed'
                : 'Open ${home.whenInline}',
            onPressed: home.gameId == null ? null : onOpen,
          ),
        ),
        Text(
          line,
          style: type.caption.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );
    final disclaimer = Text(
      '21+ where applicable. Forecasts are not guarantees. If gambling stops being fun, call 1-800-GAMBLER.',
      style: type.caption.copyWith(color: scheme.onSurfaceVariant),
    );
    return _Section(
      bottom: QSpace.roomy,
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.section,
        children: [
          Builder(
            builder: (context) => _stacked(context)
                ? QColumn(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    gap: QSpace.roomy,
                    children: [
                      words,
                      _Rise(child: scene),
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: context.qlSpacing.horizontal(QSpace.section) * 2,
                    children: [
                      Expanded(child: words),
                      SizedBox(width: 520, child: _Rise(child: scene)),
                    ],
                  ),
          ),
          disclaimer,
        ],
      ),
    );
  }
}
