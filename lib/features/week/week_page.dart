import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../demo/demo_panel.dart' show DemoAnchor;
import '../../layout/compact_layout.dart'
    show QCompact, QCompactBleed, QCompactInfoButton, QCompactPageHeader, showQuantlayGuide;
import '../../layout/spacing.dart';
import '../venue/game_hero_header.dart';
import '../venue/game_horizon.dart'
    show GameHorizon, GameWeatherBuilder, HorizonScene;
import '../venue/scene_turns.dart';
import '../venue/scene_caption.dart' show SceneCaption;
import '../venue/weather_motion.dart' show WeatherMotion;
import '../state/words_text.dart' show sentenceCase;
import '../../theme.dart';
import '../../widgets/glass_surface.dart' show QGlassSurface;
import '../../widgets/pigment_game_card.dart' show GameCardPigment;
import '../../widgets/scene_sky.dart'
    show PageBandNotifier, QPageBand, QSceneSky, SceneBand, SceneSky;
import '../../widgets/team_crest.dart' show QCrestMark;
import '../explorer/explorer_bundle.dart' show ExplorerMember;
import '../homepage/slate_schedule.dart';
import '../live/live_feed.dart';
import '../live/live_game.dart';
import '../live/live_now.dart';
import '../published_week/published_week.dart';
import '../reading/alternates_heat.dart' show AlternatesHeatMap;
import '../reading/game_reading.dart';
import '../reading/game_reading_repository.dart';
import '../reading/reading_marks.dart' show LivePip, leanArrow;
import '../reading/reading_sections.dart'
    show EdgeList, TippingPoints;
import '../../widgets/tactile_finish.dart' show TactileSegmentedButton;
import 'week_board.dart';
import 'week_field.dart';
import 'week_widget_snapshot.dart';
import '../../widgets/reveal.dart';

/// The week the page shows: its season and number, its featured game and
/// its games, from the published week.
@immutable
class WeekOnPage {
  const WeekOnPage({
    required this.season,
    required this.week,
    required this.featured,
    required this.members,
  });
  final int season, week;
  final String featured;
  final List<ExplorerMember> members;

  static WeekOnPage? of(PublishedWeek? w) => w == null
      ? null
      : WeekOnPage(
          season: w.season,
          week: w.week,
          featured: w.featuredGameId,
          members: w.members,
        );
}

/// When a game kicks off, as the week places it: the feed's kickoff, else the
/// schedule's. A game under way or over keeps its place on the week (owner
/// 2026-10-18's screen: the live and the final ones had gone from it).
DateTime? _kickoffOf(SlateGame g) => g.kickoff ?? g.member.kickoff;

/// Which games the week shows.
enum WeekFilter {
  all('All'),
  live('Live'),
  next('Next'),
  finals('Final');

  const WeekFilter(this.label);
  final String label;
}

/// This week (owner 2026-10-05, the board's "This week: the games feed",
/// 2a, with 2b's live rail merged in while games are in play): every game of
/// the week on one scroll, no pager. The week and a status filter; while
/// games are live, a rail of them and what moved; the Game of the week with
/// quick access to where its edge is and its tipping points; then every
/// game by kickoff, one number each, opening in place to the same two.
class WeekPage extends StatefulWidget {
  const WeekPage({
    super.key,
    required this.week,
    required this.readings,
    required this.onOpenGame,
    this.onPastWeeks,
    this.assets,
    this.onRetry,
  });
  final WeekOnPage? week;
  final GameReadingRepository readings;
  final ValueChanged<String> onOpenGame;

  /// With no [week]: the published week's read failed, and this asks again.
  /// None, and no week is published yet.
  final VoidCallback? onRetry;

  /// Where the Game of the week's scene reads its weather; the app's own
  /// bundle without.
  final AssetBundle? assets;

  /// The sheet of every week's games, for the weeks before this one.
  final VoidCallback? onPastWeeks;

  @override
  State<WeekPage> createState() => _WeekPageState();
}

class _WeekPageState extends State<WeekPage> {
  late final board = WeekBoard(readings: widget.readings);
  WeekFilter filter = WeekFilter.all;

  /// The games opened in place, and which of their two panels; the Game of
  /// the week's card keeps its own (`<id>#week`) beside its row's.
  final open = <String, _Quick>{};

  /// Where the reader is among the week's kickoffs as the page scrolls:
  /// the field measures it, the pinned band's ruler shows it.
  final place = ValueNotifier<double>(0);

  @override
  void initState() {
    super.initState();
    board.addListener(_publish);
    _publish();
  }

  @override
  void didUpdateWidget(WeekPage old) {
    super.didUpdateWidget(old);
    if (old.week != widget.week) _publish();
  }

  /// The week for the iOS widgets, as its board reads each game.
  void _publish() {
    if (widget.week case final week?) {
      unawaited(WeekWidgetSnapshot.publish(week, board.of));
    }
  }

  @override
  void dispose() {
    board.removeListener(_publish);
    board.dispose();
    place.dispose();
    super.dispose();
  }

  void _toggle(String id, _Quick q) => setState(() {
    if (open[id] == q) {
      open.remove(id);
    } else {
      open[id] = q;
    }
  });

  @override
  Widget build(BuildContext context) {
    final week = widget.week;
    if (week == null) {
      // The shell holds the page's placeholder until the published week has
      // answered (owner 2026-10-21: "the old UI shows until the new loads"):
      // with none, its read failed, or none is published yet.
      final retry = widget.onRetry;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              retry != null
                  ? 'This week has not arrived.'
                  : 'The week opens once its forecasts are saved.',
              style: context.qlType.body,
            ),
            if (retry != null)
              TextButton(
                onPressed: retry,
                child: const Text('Retry this week'),
              ),
          ],
        ),
      );
    }
    final feed = QuantlayLiveScope.maybeOf(context);
    final schedule = SlateSchedule.members(
      week.members,
      feed?.scores ?? const [],
      finals: feed?.finals ?? const {},
    );
    final games = [...schedule.games]
      ..sort(
        (a, b) => (_kickoffOf(a) ?? DateTime(9999)).compareTo(
          _kickoffOf(b) ?? DateTime(9999),
        ),
      );
    bool live(SlateGame g) => g.live || (feed?.liveFor(g.id)?.inPlay ?? false);
    bool done(SlateGame g) =>
        !live(g) && g.score?.phase == GamePhase.finalScore;
    final counts = {
      WeekFilter.all: games.length,
      WeekFilter.live: games.where(live).length,
      WeekFilter.next: games.where((g) => !live(g) && !done(g)).length,
      WeekFilter.finals: games.where(done).length,
    };
    board.want([week.featured, ...games.map((g) => g.id)]);

    final shown = switch (filter) {
      WeekFilter.all => games,
      WeekFilter.live => games.where(live).toList(),
      WeekFilter.next => games.where((g) => !live(g) && !done(g)).toList(),
      WeekFilter.finals => games.where(done).toList(),
    };
    final liveGames = games.where(live).toList();
    final rail =
        liveGames.isNotEmpty &&
        (filter == WeekFilter.all || filter == WeekFilter.live);

    return ListenableBuilder(
      listenable: board,
      builder: (context, _) {
        // Every game is a row by kickoff, the featured one among them (owner
        // 2026-10-15: "remove the game of the week make it the same as the
        // others"); the live ones ride the rail, never the same game twice
        // (owner 2026-10-06).
        final listed = [
          for (final g in shown)
            if (!(rail && live(g))) g,
        ];
        // A game's row, the demo's step on the week lighting the first.
        Widget rowFor(SlateGame g) {
          final row = _WeekRow(
            game: g,
            summary: board.of(g.id),
            missing: board.missing(g.id),
            assets: widget.assets ?? DefaultAssetBundle.of(context),
            open: open[g.id],
            onToggle: (q) => _toggle(g.id, q),
            onOpen: () => widget.onOpenGame(g.id),
            panel: switch (open[g.id]) {
              final q? => _QuickAccess(
                gameId: g.id,
                readings: widget.readings,
                show: q,
                expanded: true,
                onOpen: () => widget.onOpenGame(g.id),
                onChange: (next) => setState(() {
                  if (next == null) {
                    open.remove(g.id);
                  } else {
                    open[g.id] = next;
                  }
                }),
              ),
              null => null,
            },
          );
          return identical(g, listed.firstOrNull)
              ? DemoAnchor(id: 'week-first-row', child: row)
              : row;
        }

        final compact = QCompact.of(context);
        // The games by kickoff, whatever the filter holds, the live ones
        // among them for the field's line (their rows ride the rail).
        final byKickoff = <String, List<SlateGame>>{};
        for (final g in shown) {
          byKickoff
              .putIfAbsent(SlateSchedule.slotLabel(_kickoffOf(g)), () => [])
              .add(g);
        }
        final timed = [
          for (final e in byKickoff.entries)
            if (_kickoffOf(e.value.first) != null) e,
        ];
        final untimed = [
          for (final e in byKickoff.entries)
            if (_kickoffOf(e.value.first) == null) e,
        ];
        // The band the week pins once its head has scrolled away: the
        // field's own kickoffs on its ruler, sliding as the page scrolls
        // through them ([place]); at every width (owner 2026-10-22: the
        // redesign "was for both mobile and desktop").
        final band = timed.isEmpty
            ? null
            : WeekField.band([
                for (final e in timed)
                  WeekFieldSlot(
                    kickoff: _kickoffOf(e.value.first)!,
                    games: e.value.length,
                    over: e.value.every(done),
                    live: e.value.any(live),
                  ),
              ], at: place, title: 'Week ${week.week}');
        Widget listFor(_Skies skies) {
          final empty = shown.isEmpty
              ? Text(
                  'No ${filter.label.toLowerCase()} games this week.',
                  style: context.qlType.body,
                )
              : null;
          // The week is a timeline: the kickoffs down a rail, their games
          // hanging off them; on a phone edge to edge, wider within the
          // page's column, the games side by side ([WeekField]).
          final field = timed.isEmpty
              ? null
              : WeekField(
                      position: place,
                      slots: [
                        for (final e in timed)
                          WeekFieldSlot(
                            kickoff: _kickoffOf(e.value.first)!,
                            games: e.value.length,
                            rows: [
                              for (final g in e.value)
                                if (!(rail && live(g))) rowFor(g),
                            ],
                            wet: skies.wet.contains(e.key),
                            snow: skies.snow.contains(e.key),
                            over: e.value.every(done),
                            live: e.value.any(live),
                          ),
                      ],
                    );
          return QColumn(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            gap: QSpace.roomy,
            children: [
              if (field != null) compact ? QCompactBleed(child: field) : field,
              for (final e in untimed)
                QColumn(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  gap: QSpace.tight,
                  children: [
                    _SlotHeading(label: e.key, count: e.value.length),
                    WeekField.games(context, [for (final g in e.value) rowFor(g)]),
                  ],
                ),
              ?empty,
            ],
          );
        }

        Widget page(_Skies skies) => QColumn(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          gap: QSpace.roomy,
          children: [
            _WeekHead(
              band: band,
              child: _Header(
                week: week,
                live: counts[WeekFilter.live]!,
                onPastWeeks: widget.onPastWeeks,
                below: skies.words == null
                    ? null
                    : Builder(
                        builder: (context) => Text(
                          skies.words!,
                          key: const ValueKey('week-words'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.qlType.caption.copyWith(
                            color: context.qlScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
              ),
            ),
            // The status pills only while games are in play (owner
            // 2026-10-06: "if nothing is live we do not need the pills").
            if (counts[WeekFilter.live]! > 0)
              _Filter(
                value: filter,
                counts: counts,
                onChanged: (f) => setState(() => filter = f),
              ),
            if (rail) ...[
              _LiveRail(games: liveGames, onOpen: widget.onOpenGame),
              _WhatMoved(games: liveGames),
            ],
            // Another filter's games crossfade in for the last's, fading
            // only (owner 2026-10-17: rows vanished and appeared at once):
            // the peers' beat, the leaving list gone first.
            QSwap(
              glide: false,
              inDuration: QuantlayMotion.peer,
              outDuration: QuantlayMotion.peerOut,
              child: KeyedSubtree(key: ValueKey(filter), child: listFor(skies)),
            ),
          ],
        );

        // The week's weather, which the header and the field say.
        return _WeekSky(
          games: games,
          assets: widget.assets ?? DefaultAssetBundle.of(context),
          builder: (context, skies) => page(skies),
        );
      },
    );
  }
}

/// The week's head in the iOS app (owner 2026-10-21: "keep the liquid glass
/// top nav consistent … remove the ground … a light bleed of the end zone,
/// nothing major or visually dramatic"): the faintest wash of the brand's
/// colour behind the header, fading into the page before the week begins.
/// The chrome above takes it as its ground, as it takes a game's sky, so its
/// tray clears and the strip's tiles are glass over it as they are over a
/// game's; as the page scrolls the head away the chrome's own ground returns.
/// Once the head has scrolled away, the week's [band] is pinned in its place
/// (owner 2026-10-21: the pinned header "is weak compared to the game page …
/// match the energy not the design"), behind the status bar and under the
/// collapsed title, as a game's scene in miniature is over its scoreboard.
/// Elsewhere (the web, Android, Increase Contrast) the header is as it was.
class _WeekHead extends StatefulWidget {
  const _WeekHead({required this.child, this.band});
  final Widget child;
  final SceneBand? band;

  @override
  State<_WeekHead> createState() => _WeekHeadState();
}

class _WeekHeadState extends State<_WeekHead> {
  ScrollPosition? scroll;
  ValueNotifier<SceneSky?>? backdrop;

  /// Where the band is pinned with no sky to carry it ([QPageBand]).
  PageBandNotifier? pinned;
  SceneSky? sky;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    backdrop = QGlassSurface.on(context) ? QSceneSky.maybeOf(context) : null;
    pinned = backdrop == null ? QPageBand.maybeOf(context) : null;
    final next = Scrollable.maybeOf(context)?.position;
    if (next == scroll) return;
    scroll?.removeListener(report);
    scroll = next?..addListener(report);
  }

  @override
  void dispose() {
    scroll?.removeListener(report);
    final pinned = this.pinned, band = widget.band;
    // Unpinned after the frame: the shell's bar is mid-build as a page goes.
    if (pinned != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!pinned.gone && pinned.value == band) pinned.value = null;
      });
    }
    super.dispose();
  }

  /// Pins the band where no sky carries it, after the frame (the shell's
  /// bar listens).
  void pin() {
    final pinned = this.pinned, band = widget.band;
    if (pinned == null || pinned.value == band) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !pinned.gone && this.pinned == pinned && widget.band == band) {
        pinned.value = band;
      }
    });
  }

  /// How much of the head still shows below the status bar, as the page
  /// scrolls it away.
  void report() {
    final sky = this.sky, backdrop = this.backdrop;
    final box = context.findRenderObject();
    if (sky == null || backdrop == null || !mounted) return;
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final height = box.size.height;
    final foot = box.localToGlobal(Offset(0, height)).dy;
    final under = MediaQuery.viewPaddingOf(context).top;
    final shown = sky.showing(((foot - under) / height).clamp(0.0, 1.0));
    if (backdrop.value != shown) backdrop.value = shown;
  }

  @override
  Widget build(BuildContext context) {
    if (backdrop == null) {
      pin();
      return widget.child;
    }
    final s = context.qlScheme;
    // The brand's colour, barely: a light from above, not a ground.
    final light = Color.lerp(
      s.surface,
      s.primary,
      s.brightness == Brightness.light ? .07 : .12,
    )!;
    sky = SceneSky(
      top: [light, light],
      shown: 1,
      band: widget.band,
      drawn: 'week',
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => report());
    return QCompactBleed(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [light, s.surface],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: QCompact.margin),
          child: widget.child,
        ),
      ),
    );
  }
}

/// What the week's weather says to the page: the line under its title, and
/// the kickoffs it rains or snows at.
@immutable
class _Skies {
  const _Skies({this.words, this.wet = const {}, this.snow = const {}});
  final String? words;
  final Set<String> wet, snow;
}

/// The week's weather: every game's at kickoff, read as its row reads its own,
/// grouped by kickoff; and what the week holds, for under its title.
class _WeekSky extends StatefulWidget {
  const _WeekSky({
    required this.games,
    required this.assets,
    required this.builder,
  });

  /// The week's games in kickoff order.
  final List<SlateGame> games;
  final AssetBundle assets;
  final Widget Function(BuildContext context, _Skies skies) builder;

  @override
  State<_WeekSky> createState() => _WeekSkyState();
}

class _WeekSkyState extends State<_WeekSky> {
  Future<Map<String, GameHorizon>>? skies;
  Object? asked;

  /// Every game's sky as last read this session, by game and kickoff: a
  /// week the reader comes back to stands under its skies at once, and a
  /// fresh read replaces them when it lands.
  static final _kept = <String, GameHorizon>{};
  static String _key(SlateGame g) => '${g.id}|${kickoffOf(g)}';

  /// When a game kicks off, as the week's scene places it: the feed's
  /// kickoff, else the schedule's. A game under way or over keeps its slot
  /// on the week (owner 2026-10-18's screen: the live and the final ones
  /// had gone from the timeline).
  static DateTime? kickoffOf(SlateGame g) => _kickoffOf(g);

  /// The week's skies already kept, when every game's is.
  Map<String, GameHorizon>? get kept {
    final known = {
      for (final g in widget.games)
        if (_kept[_key(g)] case final sky?) g.id: sky,
    };
    return known.length == widget.games.length ? known : null;
  }

  void read() {
    final feed = QuantlayLiveScope.maybeOf(context);
    final key = (
      [for (final g in widget.games) g.id].join(','),
      widget.assets,
      feed,
    );
    if (key == asked) return;
    asked = key;
    skies = Future.wait([
      for (final g in widget.games)
        SceneTurns.horizon(
          ScheduledGameIdentity(g.member),
          widget.assets,
          feed,
        ).then<MapEntry<String, GameHorizon>?>(
          (sky) {
            _kept[_key(g)] = sky;
            return MapEntry(g.id, sky);
          },
          // A sky that cannot be read is one not known.
          onError: (Object _) => null,
        ),
    ]).then((read) => Map.fromEntries(read.nonNulls));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    read();
  }

  @override
  void didUpdateWidget(_WeekSky old) {
    super.didUpdateWidget(old);
    read();
  }

  /// Snow, rather than rain, falls at the kickoff or in the game.
  static bool snowy(GameHorizon sky) =>
      sky.scene == HorizonScene.snow ||
      SceneCaption.of(sky).quarters.any((q) => q.snow);

  /// Rain or snow falls at the kickoff or in the game.
  static bool wet(GameHorizon? sky) =>
      sky != null &&
      (sky.scene == HorizonScene.rain ||
          sky.scene == HorizonScene.snow ||
          SceneCaption.of(sky).quarters.any((q) => q.wet));

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, GameHorizon>>(
    future: skies,
    initialData: kept,
    builder: (context, snapshot) {
      final read = snapshot.data ?? const {};
      final kickoffs = <String, List<SlateGame>>{};
      for (final g in widget.games) {
        final at = kickoffOf(g);
        if (at == null) continue;
        kickoffs.putIfAbsent(SlateSchedule.slotLabel(at), () => []).add(g);
      }
      final n = widget.games.length;
      final falling = [
        for (final g in widget.games)
          if (read[g.id] case final sky? when wet(sky)) sky,
      ];
      final snow = falling.where(snowy).length;
      final roofs = read.values
          .where((sky) => sky.scene == HorizonScene.dome)
          .length;
      final words = [
        '$n ${n == 1 ? 'game' : 'games'}',
        if (falling.length > snow) 'rain in ${falling.length - snow}',
        if (snow > 0) 'snow in $snow',
        if (roofs > 0) '$roofs indoors',
      ].join(' · ');
      return widget.builder(
        context,
        _Skies(
          words: words,
          wet: {
            for (final e in kickoffs.entries)
              if (e.value.any((g) => wet(read[g.id]))) e.key,
          },
          snow: {
            for (final e in kickoffs.entries)
              if (e.value.any((g) {
                final sky = read[g.id];
                return sky != null && snowy(sky);
              }))
                e.key,
          },
        ),
      );
    },
  );
}

/// The week's title as every page has one (owner 2026-10-06: "the header"
/// was its own): on a phone the site's page header, its kicker the way to
/// earlier weeks as a game page's "WEEK 5" is, and the help; wider, the
/// same kicker over the title in the editorial face.
class _Header extends StatelessWidget {
  const _Header({
    required this.week,
    required this.live,
    this.onPastWeeks,
    this.below,
  });
  final WeekOnPage week;
  final int live;
  final VoidCallback? onPastWeeks;

  /// On the week's scene, the line under the title: what the week holds.
  final Widget? below;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType, ink = QuantlayReadingColors.of(context);
    final title = live > 0 ? 'Week ${week.week}, as it plays' : 'Week ${week.week}';
    final words = live > 0 ? 'Live · $live in play' : 'NFL ${week.season}';
    final back = onPastWeeks;
    final kicker = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: context.qlSpacing.horizontal(QSpace.hair),
      children: [
        if (live > 0) LivePip(color: ink.under),
        // The words give way before the row would overflow (a larger text
        // size, a game in play's longer words).
        Flexible(
          child: Text(
            words,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: type.kicker.copyWith(color: live > 0 ? ink.under : null),
          ),
        ),
        if (back != null) ...[
          Flexible(
            child: Text(
              ' · Earlier weeks',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: type.kicker,
            ),
          ),
          Icon(
            Icons.expand_more,
            size: 18,
            color: context.qlScheme.onSurfaceVariant,
          ),
        ],
      ],
    );
    final control = back == null
        ? kicker
        : Semantics(
            button: true,
            label: 'Week ${week.week}. Open an earlier week.',
            excludeSemantics: true,
            child: InkWell(
              key: const ValueKey('week-earlier'),
              onTap: back,
              borderRadius: BorderRadius.circular(context.qlShapes.sm),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 32),
                child: kicker,
              ),
            ),
          );
    if (QCompact.of(context)) {
      return QCompactPageHeader(
        title: title,
        eyebrow: back == null ? words : '$words · Earlier weeks',
        eyebrowOverlay: control,
        onHelp: () => showQuantlayGuide(context),
        below: below,
      );
    }
    // Wider, the title in the editorial face, with the same weather line and
    // help the phone's has (owner 2026-10-22: "for both mobile and desktop").
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.start,
            gap: QSpace.hair,
            children: [
              control,
              Semantics(
                header: true,
                child: Text(title, style: type.displayMedium),
              ),
              ?below,
            ],
          ),
        ),
        QCompactInfoButton(onPressed: () => showQuantlayGuide(context)),
      ],
    );
  }
}

/// All, Live, Next and Final with their counts: M3's segmented button; the
/// live pip is the one thing that breathes.
class _Filter extends StatelessWidget {
  const _Filter({
    required this.value,
    required this.counts,
    required this.onChanged,
  });
  final WeekFilter value;
  final Map<WeekFilter, int> counts;
  final ValueChanged<WeekFilter> onChanged;
  @override
  Widget build(BuildContext context) {
    final ink = QuantlayReadingColors.of(context);
    return SegmentedButton<WeekFilter>(
      key: const ValueKey('week-filter'),
      showSelectedIcon: false,
      style: const ButtonStyle(visualDensity: VisualDensity.compact),
      segments: [
        for (final f in WeekFilter.values)
          ButtonSegment(
            value: f,
            enabled: f == WeekFilter.all || counts[f]! > 0,
            icon: f == WeekFilter.live && counts[f]! > 0 && value != f
                ? LivePip(color: ink.under)
                : null,
            label: Text(
              '${f.label} ${counts[f]}',
              maxLines: 1,
              softWrap: false,
            ),
          ),
      ],
      selected: {value},
      onSelectionChanged: (s) => onChanged(s.first),
    );
  }
}

class _SlotHeading extends StatelessWidget {
  const _SlotHeading({required this.label, required this.count});
  final String label;
  final int count;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    return Semantics(
      header: true,
      child: Row(
        children: [
          Expanded(child: Text(label, style: type.kicker)),
          // The count says what it counts.
          Text(
            '$count ${count == 1 ? 'game' : 'games'}',
            style: type.kicker.copyWith(
              color: context.qlScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// The two halves of a game's team colours, the row's mark.
enum _Quick { edge, tipping, lines }

/// The two quick ways into a game from the week: where its edge is and its
/// tipping points, as its Overview shows them. The site's selector pill, the
/// joined segmented control the matchup's offences use (owner 2026-10-15:
/// "use the same formatin[g]"), centred. [open] is the look that is shown;
/// none while the section is folded, when either opens it, and the chosen one
/// again folds it.
class _QuickChips extends StatelessWidget {
  const _QuickChips({required this.open, required this.onChange});
  final _Quick? open;
  final ValueChanged<_Quick?> onChange;
  @override
  Widget build(BuildContext context) => Center(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: TactileSegmentedButton<_Quick>(
        key: const ValueKey('week-quick-switch'),
        showSelectedIcon: false,
        emptySelectionAllowed: true,
        segments: const [
          ButtonSegment(
            value: _Quick.edge,
            label: Text('Where the edge is', key: ValueKey('week-quick-edge')),
          ),
          ButtonSegment(
            value: _Quick.tipping,
            label: Text('Tipping points', key: ValueKey('week-quick-tipping')),
          ),
          // The game's props at their other lines, as a heat map (owner
          // 2026-10-18).
          ButtonSegment(
            value: _Quick.lines,
            label: Text('Lines', key: ValueKey('week-quick-lines')),
          ),
        ],
        selected: {?open},
        onSelectionChanged: (v) => onChange(v.isEmpty ? null : v.first),
      ),
    ),
  );
}

/// A quick look: the toggle and the look it chooses, on the card of the game
/// they are of, under a hairline (owner 2026-10-15: "the toggle should be in
/// the card with the thing", "the collapse looks like a disconnected piece
/// … make the look more connected"). It opens folded ("make collapse on
/// load"); the way into the game is an icon at the head of it, not a link
/// at the foot ("move open game to top as only an icon").
class _QuickAccess extends StatelessWidget {
  const _QuickAccess({
    required this.gameId,
    required this.readings,
    required this.show,
    required this.expanded,
    required this.onOpen,
    required this.onChange,
  });
  final String gameId;
  final GameReadingRepository readings;

  /// The look that is chosen, and whether it is shown or the section folded.
  final _Quick show;
  final bool expanded;
  final VoidCallback onOpen;

  /// A look chosen (it opens), or none: folded.
  final ValueChanged<_Quick?> onChange;
  @override
  Widget build(BuildContext context) {
    final quiet = context.qlScheme.onSurfaceVariant;
    final head = Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('week-quick-fold'),
            tooltip: expanded ? 'Fold the look' : 'Open the look',
            onPressed: () => onChange(expanded ? null : show),
            icon: AnimatedRotation(
              turns: expanded ? .5 : 0,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : QuantlayMotion.reveal,
              curve: QuantlayMotion.standardCurve,
              child: Icon(Icons.expand_more, color: quiet),
            ),
          ),
          Expanded(
            child: _QuickChips(open: expanded ? show : null, onChange: onChange),
          ),
          IconButton(
            key: const ValueKey('week-quick-open'),
            tooltip: 'Open the game',
            onPressed: onOpen,
            icon: Icon(Icons.arrow_outward, color: quiet),
          ),
        ],
      ),
    );
    // The look opens under its head as the chevron turns, and folds back
    // with it (owner 2026-10-17: the panel snapped while its chevron turned).
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        head,
        QReveal(
          open: expanded,
          child: FutureBuilder<GameReading>(
            future: readings.load(gameId),
            builder: (context, snap) {
              final r = snap.data;
              final type = context.qlType;
              final Widget look = r == null
                  ? Text(
                      snap.hasError
                          ? 'This game’s reading is not published yet.'
                          : 'Reading the game…',
                      style: type.caption,
                    )
                  : show == _Quick.edge
                  ? EdgeList(reading: r, card: false)
                  : show == _Quick.lines
                  ? AlternatesHeatMap(reading: r)
                  : TippingPoints.rows(r).isEmpty && !r.isMarginal
                  ? Text(
                      'Nothing tips this game either way tonight.',
                      style: type.body,
                    )
                  : TippingPoints(reading: r, card: false);
              // The other look, or the reading arriving, crossfades in place.
              final body = QSwap(
                child: Padding(
                  key: ValueKey('week-quick-$gameId-${show.name}-${r != null}'),
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
                  child: KeyedSubtree(
                    key: ValueKey('week-quick-$gameId-${show.name}'),
                    child: look,
                  ),
                ),
              );
              // The quick look's bars wear the game's two teams' colours, as
              // its game page's do (owner 2026-10-08: "same here match team
              // color token").
              return r == null
                  ? body
                  : QuantlayBarTokens.scope(
                      context,
                      away: r.away,
                      home: r.home,
                      child: body,
                    );
            },
          ),
        ),
      ],
    );
  }
}

/// The weather at a game's foot, only when it bears on the game (owner
/// 2026-10-17, the polish pass: the quarter strip "can go"): rain or snow
/// in the game, or wind strong enough to move the ball, in one line on the
/// well's tone. A calm, dry game or one under a roof says nothing.
class _RowWeather extends StatelessWidget {
  const _RowWeather({required this.member, required this.assets});
  final ExplorerMember member;
  final AssetBundle assets;

  /// Wind, in mph, from which a kick or a deep ball moves in the air.
  static const windy = 15.0;

  @override
  Widget build(BuildContext context) => GameWeatherBuilder(
    bundle: ScheduledGameIdentity(member),
    assets: assets,
    builder: (context, weather) {
      if (weather.scene == HorizonScene.dome) return const SizedBox.shrink();
      final caption = SceneCaption.of(weather);
      final motion = WeatherMotion(weather);
      final wind = motion.mph('windSpeed');
      final bearing = motion.number('windDirection');
      final wet = caption.quarters.where((q) => q.wet).toList();
      final snow = wet.any((q) => q.snow);
      final falling = caption.change != null || wet.isNotEmpty;
      final windy = wind != null && wind >= _RowWeather.windy;
      if (!falling && !windy) return const SizedBox.shrink();
      final notes = [
        if (caption.change case final change?)
          sentenceCase(change.toLowerCase())
        else if (wet.isNotEmpty)
          snow ? 'Snow in the game' : 'Rain in the game',
        if (windy)
          [
            'Wind ${wind.round()} mph',
            if (bearing != null) SceneCaption.compass(bearing),
          ].join(' '),
      ];
      final type = context.qlType, quiet = context.qlScheme.onSurfaceVariant;
      return ColoredBox(
        key: ValueKey('week-weather-${member.gameId}'),
        color: QuantlaySurfaces.of(context).well,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            spacing: 8,
            children: [
              Icon(
                !falling
                    ? Icons.air
                    : snow
                    ? Icons.ac_unit
                    : Icons.umbrella_outlined,
                size: 16,
                color: quiet,
              ),
              Expanded(
                child: Text(
                  notes.join(' · '),
                  style: type.data.copyWith(color: quiet),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// One game of the week as a row (owner 2026-10-21: the week "needs
/// overhauling, not the same design"): the two teams with their crests, the
/// side the sims favour on a bar split in the two teams' colours, and under
/// it the two numbers, the favourite's in bold: each side's win in 100 before
/// the game, its points once it is on, with the clock, or the receipt of a
/// final, between them. Live, the bar is the win chance as it stands and the
/// move since kickoff. Opening it in place shows its quick ways in.
class _WeekRow extends StatelessWidget {
  const _WeekRow({
    required this.game,
    required this.summary,
    required this.missing,
    required this.assets,
    required this.open,
    required this.onToggle,
    required this.onOpen,
    this.panel,
  });
  final SlateGame game;
  final WeekGameSummary? summary;
  final bool missing;
  final AssetBundle assets;

  /// The quick look it has open, on the tile's own card.
  final Widget? panel;
  final _Quick? open;
  final ValueChanged<_Quick> onToggle;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final m = game.member, s = summary, type = context.qlType;
    final quiet = context.qlScheme.onSurfaceVariant;
    final ink = QuantlayReadingColors.of(context);
    final corner = BorderRadius.circular(
      QuantlaySurfaces.of(context).radius(QSurfaceRole.sheet),
    );
    final score = game.score;
    final final_ = score?.phase == GamePhase.finalScore;
    final scored =
        score != null &&
        score.awayScore != null &&
        score.homeScore != null &&
        score.phase != GamePhase.pregame;
    final title = scored
        ? '${m.awayCode} ${score.awayScore} – ${m.homeCode} ${score.homeScore}'
        : '${m.away} at ${m.home}';
    // A final's receipt: whether the side the sims had came through.
    bool? landed;
    if (final_ && s != null && score!.homeScore != score.awayScore) {
      final won = score.homeScore! > score.awayScore! ? m.homeCode : m.awayCode;
      landed = won == s.favourite;
    }
    final subtitle = final_
        ? (score!.homeScore == score.awayScore ? 'Final · tie' : 'Final')
        : SlateSchedule.kickoffLabel(game.kickoff ?? m.issueAt);
    final bars = QuantlayBarTokens.of(context);
    // Each side of the bar in its team's colour, kept apart where the two
    // would read as one.
    final teams = s == null
        ? bars
        : bars.forGame(
            s.away,
            s.home,
            ground: QuantlaySurfaces.of(context).sheet,
          );

    Widget team(String code, {required bool end}) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        if (!end) QCrestMark(code, size: 30),
        Text(code, style: type.label),
        if (end) QCrestMark(code, size: 30),
      ],
    );

    // One side of the bar, rounded at its outer end.
    Widget side(String code, int flex, {required bool end}) => Expanded(
      flex: flex,
      child: SizedBox(
        height: bars.thin + 4,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: teams.teamBar(code, bars.lead),
            borderRadius: BorderRadius.horizontal(
              left: Radius.circular(end ? 1.5 : 4),
              right: Radius.circular(end ? 4 : 1.5),
            ),
          ),
        ),
      ),
    );

    // The row from what is known of the game now: its two sides' counts
    // (win in 100, or points), the bar's split, and what the middle says.
    Widget face(LiveNow? now) {
      var away = s?.win[m.awayCode], home = s?.win[m.homeCode];
      int? move;
      String? leader;
      if (game.live && s != null && !s.isMarginal) {
        final live = now?.summary;
        if (live?.winHome != null && live?.winAway != null) {
          away = live!.winAway;
          home = live.winHome;
          final homeLeads = home! >= away!;
          leader = homeLeads ? s.home : s.away;
          move = (homeLeads ? home : away) - s.win[leader]!;
        }
      }
      final leads = away == null || home == null
          ? null
          : away == home
          ? null
          : away > home
          ? m.awayCode
          : m.homeCode;
      // Points once the game is on; otherwise the win in 100.
      final left = scored ? score.awayScore : away;
      final right = scored ? score.homeScore : home;
      final ahead = scored
          ? (score.awayScore == score.homeScore
                ? null
                : score.awayScore! > score.homeScore!
                ? m.awayCode
                : m.homeCode)
          : leads;
      Widget count(String code, int? n) => Text(
        '${n ?? '—'}',
        style: ahead == code
            ? type.dataStrong
            : type.data.copyWith(color: quiet),
      );
      final line = s?.line, total = s?.total;
      final Widget middle = game.live && now != null
          ? Text.rich(
              TextSpan(
                text: '● ${now.clock}',
                style: type.caption.copyWith(color: ink.under),
                children: [
                  if (leader != null)
                    TextSpan(
                      text:
                          '  $leader ${leader == m.homeCode ? home : away}'
                          '${move == null || move == 0 ? '' : ' ${leanArrow(move > 0 ? LeanSide.over : LeanSide.under)}${move.abs()}'}',
                      style: type.caption.copyWith(color: quiet),
                    ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            )
          : final_
          ? Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                Text(subtitle, style: type.caption.copyWith(color: quiet)),
                if (landed != null)
                  Icon(
                    landed ? Icons.check : Icons.close,
                    size: 15,
                    color: landed ? ink.over : ink.under,
                  ),
              ],
            )
          : Text(
              total == null
                  ? subtitle
                  : 'Total ${total.round()}'
                        '${line == null ? '' : ' · line ${line % 1 == 0 ? line.round() : line.toStringAsFixed(1)}'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: type.caption.copyWith(color: quiet),
            );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 9,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              team(m.awayCode, end: false),
              team(m.homeCode, end: true),
            ],
          ),
          if (away == null || home == null)
            SizedBox(
              height: bars.thin + 4,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: bars.track,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            )
          else
            Row(
              spacing: 3,
              children: [
                side(m.awayCode, math.max(4, away), end: false),
                side(m.homeCode, math.max(4, home), end: true),
              ],
            ),
          Row(
            spacing: 8,
            children: [
              count(m.awayCode, left),
              Expanded(child: Center(child: middle)),
              count(m.homeCode, right),
            ],
          ),
        ],
      );
    }

    final tile = Semantics(
      container: true,
      button: true,
      expanded: open != null,
      label:
          '$title. $subtitle'
          '${s == null || s.favourite == null ? '' : s.isMarginal ? '. ${s.favourite} ${s.favouriteWin}/100' : '. The sims had ${s.favourite} ${s.favouriteWin} in 100'}'
          '${landed == null
              ? ''
              : landed
              ? ', and it came through'
              : ', and it missed'}'
          '. Opens a quick look.',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => onToggle(open ?? _Quick.edge),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Row(
                spacing: 4,
                children: [
                  Expanded(
                    child: game.live && !(s?.isMarginal ?? false)
                        ? LiveNowBuilder(
                            gameId: game.id,
                            builder: (context, now) => face(now),
                          )
                        : face(null),
                  ),
                  AnimatedRotation(
                    turns: open == null ? 0 : .5,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    child: Icon(Icons.expand_more, size: 20, color: quiet),
                  ),
                ],
              ),
            ),
            _RowWeather(member: m, assets: assets),
          ],
        ),
      ),
    );
    // The quick look opens inside the tile's own card, set apart by space
    // alone (owner 2026-10-17: the hairline "can go"), so the two read as one
    // piece (owner: "the collapse looks like a disconnected piece … make the
    // look more connected").
    return DecoratedBox(
      key: ValueKey('week-row-${game.id}'),
      decoration: BoxDecoration(
        color: QuantlaySurfaces.of(context).sheet,
        borderRadius: corner,
      ),
      child: ClipRRect(
        borderRadius: corner,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [tile, ?panel],
        ),
      ),
    );
  }
}

/// While games are in play: a snap rail of them, each with its score on the
/// team fields, its clock and down, when the sims last reran, the win
/// chance's trace since kickoff and where it stands against the pregame.
class _LiveRail extends StatelessWidget {
  const _LiveRail({required this.games, required this.onOpen});
  final List<SlateGame> games;
  final ValueChanged<String> onOpen;
  @override
  Widget build(BuildContext context) {
    final width = math.min(320.0, MediaQuery.sizeOf(context).width * .82);
    return SizedBox(
      height: 206,
      child: ListView.separated(
        key: const ValueKey('week-live-rail'),
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: games.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) => SizedBox(
          width: width,
          child: LiveNowBuilder(
            gameId: games[i].id,
            builder: (context, live) => _LiveCard(
              game: games[i],
              live: live,
              onOpen: () => onOpen(games[i].id),
            ),
          ),
        ),
      ),
    );
  }
}

class _LiveCard extends StatelessWidget {
  const _LiveCard({
    required this.game,
    required this.live,
    required this.onOpen,
  });
  final SlateGame game;
  final LiveNow? live;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) {
    final m = game.member, type = context.qlType;
    final ink = QuantlayReadingColors.of(context);
    final quiet = context.qlScheme.onSurfaceVariant;
    final s = live?.summary;
    final corner = BorderRadius.circular(QuantlaySurfaces.cardRadius);
    final away = s?.state.away ?? game.score?.awayScore;
    final home = s?.state.home ?? game.score?.homeScore;
    Widget side(String code, int? points, {required bool home}) {
      final pigment = GameCardPigment.forCode(code);
      final words = [
        Text(
          code,
          style: type.label.copyWith(fontSize: 16, color: pigment.ink),
        ),
        const Spacer(),
        if (points != null)
          Text(
            '$points',
            style: type.dataLarge.copyWith(
              fontSize: 28,
              height: 1,
              color: pigment.ink,
            ),
          ),
      ];
      return ColoredBox(
        color: pigment.field,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(children: home ? words.reversed.toList() : words),
        ),
      );
    }

    String? down;
    final st = s?.state;
    if (st != null) {
      final offense = possessionTeam(
        st.possession,
        home: m.homeCode,
        away: m.awayCode,
      );
      final defense = offense == m.homeCode ? m.awayCode : m.homeCode;
      final d = offense == null
          ? null
          : downWords(
              down: st.down,
              toGo: st.toGo,
              yardline100: st.yardline100,
              offense: offense,
              defense: defense,
            );
      down = offense == null ? null : '$offense ball${d == null ? '' : ', $d'}';
    }
    final at = s?.updatedAt?.toLocal();
    final rerun = at == null
        ? null
        : 'Rerun ${at.hour % 12 == 0 ? 12 : at.hour % 12}:${at.minute.toString().padLeft(2, '0')}';
    final known = s?.winHome != null && s?.winAway != null;
    final homeLeads = !known || s!.winHome! >= s.winAway!;
    final leader = homeLeads ? m.homeCode : m.awayCode;
    final leaderName = homeLeads ? m.home : m.away;
    final win = !known ? null : (homeLeads ? s!.winHome : s.winAway);
    final pregame = s?.pregame == null
        ? null
        : (homeLeads ? s!.pregame!.winHome : s.pregame!.winAway);
    final move = win == null || pregame == null ? null : win - pregame;
    // The leader's count at each rerun (the history keeps the home side's).
    final trace = [
      for (final h in s?.history ?? const <LiveHistoryPoint>[])
        if (homeLeads || (!s.isMarginal && s.tie != null))
          (homeLeads ? h.home : 100 - h.home - s.tie!).toDouble(),
    ];

    return Semantics(
      container: true,
      button: true,
      label:
          '${m.awayCode} ${away ?? ''}, ${m.homeCode} ${home ?? ''}. '
          '${live?.clock ?? 'Live'}. ${win == null ? '' : '$leaderName win $win in 100'}',
      excludeSemantics: true,
      child: Material(
        color: QuantlaySurfaces.of(context).sheet,
        shape: RoundedRectangleBorder(borderRadius: corner),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('week-live-${game.id}'),
          onTap: onOpen,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 52,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: side(m.awayCode, away, home: false)),
                    Expanded(child: side(m.homeCode, home, home: true)),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        spacing: 8,
                        children: [
                          Expanded(
                            child: Text(
                              '● ${live?.clock ?? 'Live'}${down == null ? '' : ' · $down'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: type.caption.copyWith(color: ink.under),
                            ),
                          ),
                          if (rerun != null)
                            Text(
                              rerun,
                              style: type.caption.copyWith(color: quiet),
                            ),
                        ],
                      ),
                      Expanded(
                        child: trace.length < 2
                            ? const SizedBox.shrink()
                            : CustomPaint(
                                painter: _TracePainter(
                                  points: trace,
                                  base: pregame?.toDouble(),
                                  line: QuantlayBarTokens.of(context).lead,
                                  rule: context.qlScheme.outlineVariant,
                                ),
                              ),
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Expanded(
                            child: Text(
                              win == null
                                  ? s?.isMarginal == true ? '—' : 'Waiting for the first rerun'
                                  : '$leaderName win',
                              style: type.body.copyWith(fontSize: 14),
                            ),
                          ),
                          if (win != null)
                            Text.rich(
                              TextSpan(
                                text: '$win',
                                style: type.dataLarge.copyWith(fontSize: 30),
                                children: [
                                  TextSpan(
                                    text: s?.isMarginal == true ? '/100' : ' in 100',
                                    style: type.caption.copyWith(color: quiet),
                                  ),
                                  if (move != null && move != 0)
                                    TextSpan(
                                      text:
                                          ' ${leanArrow(move > 0 ? LeanSide.over : LeanSide.under)}${move.abs()}',
                                      style: type.caption.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: move > 0 ? ink.over : ink.under,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      if (leader.isEmpty) const SizedBox.shrink(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The leader's win count across the reruns, against the pregame count.
class _TracePainter extends CustomPainter {
  _TracePainter({
    required this.points,
    this.base,
    required this.line,
    required this.rule,
  });
  final List<double> points;
  final double? base;
  final Color line, rule;
  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2 || size.height <= 0) return;
    final lo = [...points, ?base].reduce(math.min) - 4;
    final hi = [...points, ?base].reduce(math.max) + 4;
    double y(double v) => size.height - (v - lo) / (hi - lo) * size.height;
    if (base != null) {
      final paint = Paint()
        ..color = rule
        ..strokeWidth = 1;
      for (var x = 0.0; x < size.width; x += 6) {
        canvas.drawLine(Offset(x, y(base!)), Offset(x + 3, y(base!)), paint);
      }
    }
    final path = Path();
    for (final (i, v) in points.indexed) {
      final x = i / (points.length - 1) * size.width;
      if (i == 0) {
        path.moveTo(x, y(v));
      } else {
        path.lineTo(x, y(v));
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(
      Offset(size.width, y(points.last)),
      3.5,
      Paint()..color = line,
    );
  }

  @override
  bool shouldRepaint(_TracePainter old) =>
      old.points != points ||
      old.base != base ||
      old.line != line ||
      old.rule != rule;
}

/// What moved: each live game's last rerun, newest first, saying what the
/// play did to the numbers; that is what makes it research and not a
/// scoreboard.
class _WhatMoved extends StatelessWidget {
  const _WhatMoved({required this.games});
  final List<SlateGame> games;
  @override
  Widget build(BuildContext context) {
    final feed = QuantlayLiveScope.maybeOf(context);
    if (feed == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: feed.liveSummaries,
      builder: (context, _) {
        final type = context.qlType, ink = QuantlayReadingColors.of(context);
        final quiet = context.qlScheme.onSurfaceVariant;
        final now = feed.clock();
        final moves = <(DateTime, ExplorerMember, LiveSummary)>[];
        for (final g in games) {
          final s = liveNowOf(context, g.id)?.summary;
          if (s == null || s.since == null) continue;
          moves.add((s.updatedAt ?? now, g.member, s));
        }
        if (moves.isEmpty) return const SizedBox.shrink();
        moves.sort((a, b) => b.$1.compareTo(a.$1));
        final checked = now.toLocal();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Row(
              children: [
                Expanded(child: Text('What moved', style: type.kicker)),
                Text(
                  'Checked ${checked.hour % 12 == 0 ? 12 : checked.hour % 12}:${checked.minute.toString().padLeft(2, '0')}',
                  style: type.caption.copyWith(color: quiet),
                ),
              ],
            ),
            for (final (at, m, s) in moves)
              Builder(
                builder: (context) {
                  final win = s.since!.changes
                      .where((c) => c.label.endsWith(' win'))
                      .firstOrNull;
                  final prop = s.since!.changes
                      .where((c) => !c.label.endsWith(' win'))
                      .firstOrNull;
                  final up = win != null && win.to > win.from;
                  final dot = win == null ? quiet : (up ? ink.over : ink.under);
                  final ago = now.difference(at).inMinutes;
                  final play = s.state.lastPlay?.trim().replaceAll(
                    RegExp(r'\.$'),
                    '',
                  );
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: dot,
                            shape: BoxShape.circle,
                          ),
                          child: const SizedBox.square(dimension: 10),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 2,
                          children: [
                            Text(
                              '${m.awayCode} ${s.state.away}–${s.state.home} ${m.homeCode}'
                              '${play == null ? '' : ' · $play'}',
                              style: type.label,
                            ),
                            Text(
                              [
                                if (win != null)
                                  '${win.label} ${win.from} → ${win.to}',
                                if (prop != null)
                                  '${prop.label} ${_num(prop.from)} → ${_num(prop.to)}',
                              ].join(' · '),
                              style: type.caption.copyWith(color: quiet),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        ago < 1 ? 'now' : '${ago}m',
                        style: type.caption.copyWith(color: quiet),
                      ),
                    ],
                  );
                },
              ),
          ],
        );
      },
    );
  }
}

String _num(num v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
