import 'dart:async';
import 'dart:math' as math;
import '../layout/compact_layout.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassContainer, LiquidRoundedRectangle, LiquidRoundedSuperellipse;
import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:flutter/services.dart';

import '../features/explorer/explorer_bundle.dart';
import '../features/homepage/slate_schedule.dart';
import '../features/live/live_feed.dart';
import '../features/venue/venue.dart' show Venues;
import '../features/reading/reading_marks.dart' show LivePip;
import '../features/homepage/rail_lookup.dart';
import '../model/team_media.dart';
import '../theme.dart';
import 'scene_sky.dart' show QSkyGlass;
import 'network_mark.dart';
import 'team_crest.dart';
import 'final_score.dart';
import 'scroll_field.dart';

/// The week's games above a page, at every width (owner 2026-10-13: "they
/// all adopt the new rail"): M3's multi-browse carousel sized by the carousel
/// theme's strip tokens ([_CompactFinder]); the top bar's search mark opens
/// the week as a list grouped by kickoff ([_FinderSheet]). Live games lead
/// their kickoff.
class SlateRail extends StatefulWidget {
  const SlateRail({
    super.key,
    required this.bundles,
    required this.onOpen,
    this.selectedGameId,
    this.enabled = true,
  }) : members = null,
       onSelectMember = null;
  const SlateRail.members({
    super.key,
    required this.members,
    required this.onSelectMember,
    this.selectedGameId,
    this.enabled = true,
  }) : bundles = const [],
       onOpen = null;
  final List<ExplorerMember>? members;
  final ValueChanged<ExplorerMember>? onSelectMember;
  final List<ExplorerBundle> bundles;
  final ValueChanged<ExplorerBundle>? onOpen;
  final String? selectedGameId;
  final bool enabled;

  /// The strip's height: its tiles a touch target tall at the reader's text
  /// size, the selected one the band's half margin taller, and their
  /// shadows' room above and below, which the band's padding gives up.
  static double height(BuildContext context) =>
      QCompact.ticker *
          MediaQuery.textScalerOf(context)
              .scale(1)
              .clamp(1.0, double.infinity) -
      QCompact.margin +
      QuantlaySurfaces.of(context).tileLiftRoom.vertical;

  @override
  State<SlateRail> createState() => _SlateRailState();
}

/// The strip before its games are read (owner 2026-10-21: "the old UI shows
/// until the new loads … no old layouts or things should be displayed"): its
/// own tiles standing empty at its height and its sizes (the large games,
/// then a medium and a small one, by the carousel theme's weights), each on
/// a game still to be played's ground and in its shape, glass where the
/// strip rides a sky, so the strip lands in place without moving the chrome.
class SlateRailPlaceholder extends StatelessWidget {
  const SlateRailPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    final surfaces = QuantlaySurfaces.of(context);
    final gap = context.qlSpacing.horizontal(QSpace.tight);
    final hair = context.qlSpacing.horizontal(QSpace.hair);
    return SizedBox(
      height: SlateRail.height(context),
      child: LayoutBuilder(
        builder: (context, box) => Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final weight in QuantlayCarouselTheme.stripWeights(
              box.maxWidth,
            ))
              Expanded(
                flex: weight,
                child: Padding(
                  // The carousel's gap after each game, and the room each
                  // keeps for its shadow and its step down from the selected.
                  padding:
                      EdgeInsets.only(right: gap) +
                      surfaces.tileLiftRoom +
                      EdgeInsets.symmetric(vertical: hair / 2),
                  child: _TileGround(
                    duration: Duration.zero,
                    ground: surfaces.tile,
                    // A pill, the small game an oval.
                    shape: weight == QuantlayCarouselTheme.stripSmallWeight
                        ? context.qlShapes.oval
                        : context.qlShapes.pill,
                    selected: false,
                    lift: surfaces.tileLift,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SlateRailState extends State<SlateRail> {
  @override
  void initState() {
    super.initState();
    TeamMedia.load()
        .then((_) {
          if (mounted) setState(() {});
        })
        .catchError((Object _) {});
  }

  // The calendar is rebuilt only when its inputs change identity: the members
  // or bundles list, and the feed's scores and kept finals. Parent rebuilds
  // reuse it, and its slots with it.
  (
    List<ExplorerMember>?,
    List<ExplorerBundle>,
    List<LiveScore>,
    Map<String, LiveScore>,
  )?
  scheduleKey;
  SlateSchedule? cachedSchedule;
  List<SlateSlot> cachedSlots = const [];

  SlateSchedule scheduleFor(
    List<LiveScore> scores,
    Map<String, LiveScore> finals,
  ) {
    final key = (widget.members, widget.bundles, scores, finals);
    if (cachedSchedule == null || key != scheduleKey) {
      scheduleKey = key;
      final schedule = cachedSchedule = widget.members != null
          ? SlateSchedule.members(widget.members!, scores, finals: finals)
          : SlateSchedule(widget.bundles, scores, finals: finals);
      cachedSlots = schedule.slots();
    }
    return cachedSchedule!;
  }

  void _open(SlateGame game) {
    if (widget.onSelectMember != null) {
      widget.onSelectMember!(game.member);
    } else if (game.bundle != null) {
      widget.onOpen!(game.bundle!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final feed = QuantlayLiveScope.maybeOf(context);
    final scores = feed?.preview == true
        ? const <LiveScore>[]
        : feed?.scores ?? const <LiveScore>[];
    // An earlier week's games read their kept finals (What happened shows
    // past weeks on the rail); this week's read the scoreboard as before.
    final finals = feed?.preview == true
        ? const <String, LiveScore>{}
        : feed?.finals ?? const <String, LiveScore>{};
    final schedule = scheduleFor(scores, finals);
    if (schedule.games.isEmpty) return const SizedBox.shrink();
    return _CompactFinder(
      schedule: schedule,
      slots: cachedSlots,
      // Only a game that is open is marked: with none, none is (the leading
      // game still leads the rail's order).
      selectedId: widget.selectedGameId,
      enabled: widget.enabled,
      onOpen: _open,
    );
  }
}

/// The games a typed lookup reaches, and the line that says what it found.
class _RailMatch {
  const _RailMatch(this.ids, this.hint);
  final Set<String> ids;
  final String? hint;

  /// Match on whatever a fan holds: a club's code, city or nickname, a
  /// player's name, or a kickoff time. An exact club code names that club
  /// alone, so "car" is Carolina and not the Cardinals as well; players are
  /// read from three letters, so a two-letter club never picks up a name.
  static _RailMatch of(String q, List<SlateGame> games, RailLookup? lookup) {
    final words = RegExp(r"[\s.'\-]+");
    bool starts(String text) {
      final lower = text.toLowerCase();
      return lower.startsWith(q) ||
          lower.split(words).any((w) => w.isNotEmpty && w.startsWith(q));
    }

    final cities = <String, String>{};
    for (final g in games) {
      cities[g.member.awayCode] = g.member.away;
      cities[g.member.homeCode] = g.member.home;
    }
    final exact = {
      for (final code in cities.keys)
        if (code.toLowerCase() == q) code,
    };
    final teams = <String>{...exact};
    final players = <(String, String)>{};
    if (exact.isEmpty) {
      for (final code in cities.keys) {
        final team = lookup?.teams[code];
        if (starts(code) ||
            starts(cities[code]!) ||
            (team != null && (starts(team.name) || starts(team.nick)))) {
          teams.add(code);
        }
      }
      if (q.length >= 3 && lookup != null) {
        for (final code in cities.keys) {
          for (final name in lookup.players[code] ?? const <String>[]) {
            if (starts(name)) players.add((name, code));
          }
        }
      }
    }
    // A kickoff is found by its time or its day, as its jump would be.
    final byTime =
        RegExp(r'\d').hasMatch(q) ||
        (q.length >= 3 &&
            SlateSchedule.days.any((d) => d.toLowerCase().startsWith(q)));
    bool plays(String code) =>
        teams.contains(code) || players.any((p) => p.$2 == code);
    final ids = {
      for (final g in games)
        if (plays(g.member.awayCode) ||
            plays(g.member.homeCode) ||
            (byTime &&
                SlateSchedule.slotLabel(g.kickoff).toLowerCase().contains(q)))
          g.id,
    };
    String count(int n) => n == 1 ? '1 game this week' : '$n games this week';
    final hint = players.length == 1 && teams.isEmpty
        ? '${players.first.$1} · ${players.first.$2} · ${count(ids.length)}'
        : teams.length == 1 && players.isEmpty && ids.isNotEmpty
        ? '${lookup?.teams[teams.first]?.name ?? cities[teams.first]} · ${count(ids.length)}'
        : null;
    return _RailMatch(ids, hint);
  }
}

/// The lookup's row above the strip: the kickoff slots as jumps, how many
/// Compact: every game of the week, in kickoff order, as a multi-browse
/// carousel (large, medium, small); the reader's own game is lifted (owner
/// 2026-10-12, "i do not want the live or tbc i just want the teams to show"
/// - no more jumping to a kickoff time first to see who is playing then). The top bar's search mark still opens the week as a list grouped under its
/// kickoff headers, narrowing as the reader types.
class _CompactFinder extends StatefulWidget {
  const _CompactFinder({
    required this.schedule,
    required this.slots,
    required this.selectedId,
    required this.enabled,
    required this.onOpen,
  });
  final SlateSchedule schedule;
  final List<SlateSlot> slots;
  final String? selectedId;
  final bool enabled;
  final ValueChanged<SlateGame> onOpen;

  @override
  State<_CompactFinder> createState() => _CompactFinderState();
}

class _CompactFinderState extends State<_CompactFinder> {
  /// The strip's carousel, and a focus for each game, so a keyboard moves
  /// along it as the desktop rail it replaced did: the arrows a game at a
  /// time, Shift with them a kickoff at a time, Enter opening the game; a
  /// move never opens one.
  final carousel = CarouselController();
  final nodes = <String, FocusNode>{};

  /// The game leading the strip: its kickoff is the stretch the large
  /// games show.
  int lead = 0;

  /// Which place from the lead holds the large share: the game the reader
  /// tapped opens to its full tile where it stands, and the others give way
  /// (owner 2026-10-15: "when a game is clicked it should expand and show the
  /// full tile depending on the position it should effect the visible tiles
  /// differently"). 0 is the strip as it was, its large games first.
  int focus = 0;

  /// The week's games as the strip was last built with them.
  List<SlateGame> games = const [];

  /// How far a finger's drag moves the strip: the first place's share of the
  /// line against what it is with the large games first. The carousel steps
  /// a game at a time by that share, so a small first place would make a
  /// swipe fly past four games where one was meant; scaled by it, a swipe
  /// moves as many games wherever the large share stands.
  double pace = 1;
  double currentPace() => pace;

  /// The strip's weights for a line [width] wide, the large share at [focus].
  List<int> weights(double width, int focus) => QuantlayCarouselTheme.stripFocus(
    QuantlayCarouselTheme.stripWeights(width, stretch: stretch(games)),
    focus,
  );

  /// The carousel's report of its leading game. A change of weights makes one
  /// too, while the tree is building, when the strip may not be touched: then
  /// the lead is read after the frame.
  void led(int index) {
    if (WidgetsBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !carousel.hasClients) return;
        final at = carousel.leadingItem;
        if (at != lead) setState(() => lead = at);
      });
    } else if (index != lead) {
      setState(() => lead = index);
    }
  }

  /// A tap on game [index]: its tile opens to the large share where it
  /// stands, then the game opens.
  void expand(int index) {
    if (!carousel.hasClients) return;
    final width = carousel.position.viewportDimension;
    final now = weights(width, focus);
    final slot = index - lead;
    if (slot < 0 || slot >= now.length || now[slot] == now.reduce(math.max)) {
      return;
    }
    refocus(slot);
  }

  /// Whether the strip is being moved by [refocus], not by the reader, and
  /// whether the reader has a scroll of it going.
  bool adjusting = false, touched = false;

  /// Gives the large share to [slot], the games shown staying the games shown.
  ///
  /// The carousel holds the game in its largest slot where the shares change,
  /// so the game that will stand in the new one is put there first, in this
  /// event, before a frame is drawn.
  void refocus(int slot) {
    if (!carousel.hasClients) return;
    final position = carousel.position;
    final width = position.viewportDimension;
    final now = weights(width, focus);
    final next = weights(width, slot);
    if (listEquals(next, now)) return;
    final anchor = next.indexOf(next.reduce(math.max)), stay = lead;
    adjusting = true;
    try {
      position.jumpTo(
        (stay + anchor) * width * now.first / now.reduce((a, b) => a + b),
      );
    } finally {
      adjusting = false;
    }
    setState(() {
      focus = slot;
      lead = stay;
    });
  }

  /// A scroll that has come to rest puts the strip back as it was. With the
  /// large share further along, the line is as long as its small first place
  /// makes it, and the last games of the week would be out of reach; so the
  /// tile stays open until the reader scrolls.
  bool scrolled(ScrollNotification notification) {
    // Only a scroll the reader began, a finger on the strip: the snap that
    // follows a refocus ends too.
    if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      touched = true;
      return false;
    }
    if (notification is! ScrollEndNotification || adjusting || !touched) {
      return false;
    }
    touched = false;
    if (focus == 0) return false;
    void settle() {
      if (!mounted || focus == 0 || !carousel.hasClients) return;
      lead = carousel.leadingItem;
      refocus(0);
    }

    if (WidgetsBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => settle());
    } else {
      settle();
    }
    return false;
  }

  /// How many games of the leading game's kickoff are left from it on.
  int stretch(List<SlateGame> games) {
    if (games.isEmpty) return 1;
    final at = lead.clamp(0, games.length - 1);
    for (final slot in widget.slots) {
      final i = slot.games.indexOf(games[at]);
      if (i >= 0) return slot.games.length - i;
    }
    return 1;
  }
  FocusNode node(String id) =>
      nodes.putIfAbsent(id, () => FocusNode(debugLabel: 'slate-$id'));

  KeyEventResult key(List<SlateGame> games, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final forward = event.logicalKey == LogicalKeyboardKey.arrowRight;
    if (!forward && event.logicalKey != LogicalKeyboardKey.arrowLeft) {
      return KeyEventResult.ignored;
    }
    final at = games.indexWhere((g) => nodes[g.id]?.hasFocus ?? false);
    if (at < 0) return KeyEventResult.ignored;
    var to = at + (forward ? 1 : -1);
    if (HardwareKeyboard.instance.isShiftPressed) {
      // A kickoff at a time: the first game of the next slot, or of this
      // one's predecessor.
      final slots = [
        for (final slot in widget.slots)
          [for (final g in slot.games) games.indexOf(g)]..removeWhere(
            (i) => i < 0,
          ),
      ]..removeWhere((s) => s.isEmpty);
      final here = slots.indexWhere((s) => s.contains(at));
      final next = here + (forward ? 1 : -1);
      if (here < 0 || next < 0 || next >= slots.length) {
        return KeyEventResult.handled;
      }
      to = slots[next].first;
    }
    if (to < 0 || to >= games.length) return KeyEventResult.handled;
    final target = node(games[to].id);
    unawaited(
      carousel
          .animateToItem(
            to,
            // The carousel takes no zero duration: under reduced motion it
            // moves at once, in a millisecond.
            duration: MediaQuery.disableAnimationsOf(context)
                ? const Duration(milliseconds: 1)
                : QuantlayCarouselTheme.duration,
            curve: Curves.easeOut,
          )
          .then((_) {
            if (mounted) target.requestFocus();
          }),
    );
    return KeyEventResult.handled;
  }
  /// The week's crests, warmed once the rail is up, so the list draws every
  /// pair at once instead of a few at a time.
  void warmCrests() => QCrestMark.precache(context, [
    for (final g in widget.schedule.games) ...[
      g.member.awayCode,
      g.member.homeCode,
    ],
  ]);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      warmCrests();
      final chosen = widget.selectedId;
      if (chosen != null) bringIn(chosen);
    });
  }

  /// The game the reader has open takes the large share wherever it was
  /// chosen, a tap on the strip or not (owner 2026-10-22: "you removed the
  /// selection expansion"). One in view opens where it stands, the games
  /// shown staying the games shown (owner 2026-10-21: the nav must not
  /// start over); one off the strip's line comes into view, leading it.
  void bringIn(String id) {
    if (!mounted || !carousel.hasClients) return;
    final at = games.indexWhere((g) => g.id == id);
    if (at < 0) return;
    final width = carousel.position.viewportDimension;
    final shown = weights(width, focus).length - 1;
    if (at >= lead && at < lead + shown) {
      expand(at);
      return;
    }
    unawaited(
      carousel
          .animateToItem(
            at,
            // The carousel takes no zero duration: under reduced motion it
            // moves at once, in a millisecond.
            duration: MediaQuery.disableAnimationsOf(context)
                ? const Duration(milliseconds: 1)
                : QuantlayCarouselTheme.duration,
            curve: Curves.easeOut,
          )
          .then((_) {
            if (!mounted || !carousel.hasClients) return;
            lead = carousel.leadingItem;
            expand(at);
          }),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    claim();
  }

  /// A game chosen from elsewhere (a week's row, a link) opens on the strip
  /// as a tapped one does ([bringIn]).
  @override
  void didUpdateWidget(_CompactFinder old) {
    super.didUpdateWidget(old);
    final chosen = widget.selectedId;
    if (chosen == null || chosen == old.selectedId) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => bringIn(chosen));
  }

  /// Whether this finder holds the top bar's search mark: it does while its
  /// page ticks. A page covered by a full-screen route or offstage (the
  /// guild) does not; a sheet over it (the finder's own) leaves the mark.
  /// The landing page hides the rail but keeps the mark
  /// ([QCompactFinderKeep]).
  bool claimed = false;
  void claim() {
    final front =
        TickerMode.valuesOf(context).enabled || QCompactFinderKeep.of(context);
    if (front == claimed) return;
    claimed = front;
    // After the frame: the top bar listens and may already have built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || claimed != front) return;
      if (front) {
        QCompactFinder.open.value = find;
      } else if (QCompactFinder.open.value == find) {
        QCompactFinder.open.value = null;
      }
    });
  }

  @override
  void dispose() {
    carousel.dispose();
    for (final n in nodes.values) {
      n.dispose();
    }
    // The mark leaves with the finder, after the frame: the tree is locked
    // while it unmounts.
    final mine = find;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (QCompactFinder.open.value == mine) QCompactFinder.open.value = null;
    });
    super.dispose();
  }

  /// The week as a list, opened by the top bar's search mark.
  Future<void> find() async {
    if (!mounted) return;
    warmCrests();
    final picked = await showQCompactSheet<SlateGame>(
      context,
      tall: true,
      scroll: false,
      label: 'Find a game this week',
      child: _FinderSheet(
        schedule: widget.schedule,
        slots: widget.slots,
        selectedId: widget.selectedId,
        enabled: widget.enabled,
      ),
    );
    if (picked != null) widget.onOpen(picked);
  }

  @override
  Widget build(BuildContext context) {
    // Every game of the week, kickoff order, no time jumps to tap through
    // first (owner 2026-10-12, "i do not want the live or tbc i just want
    // the teams to show"): the week's slots still group and order the
    // games (live first when the reader prefers that), this just stops
    // gating them behind a chosen time.
    // The reader's own game stays in it, marked as selected (owner
    // 2026-10-13: "bring the team that is selected back").
    final games = this.games = [for (final slot in widget.slots) ...slot.games];
    bool openable(SlateGame g) => widget.enabled && g.member.openable;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'This week’s games.',
      child: games.isEmpty
          ? const SizedBox.shrink()
          : QScrollPolicy(
              kind: QScrollKind.custom,
              // M3's multi-browse carousel (owner 2026-10-13: Flutter's
              // CarouselView): large games, then a medium and a small one,
              // by the carousel theme's strip tokens, snapping to the first.
              // A large one holds the matchup, the kickoff and the network
              // on one line; a medium one only its crests.
              // Each game is a control on a tile's ground; the carousel
              // draws the ground, the corner and the press.
              child: LayoutBuilder(
                builder: (context, box) {
                  final gap = context.qlSpacing.horizontal(QSpace.tight);
                  // The line's weights for its width (the carousel theme's
                  // strip tokens), and what each size of game is as wide
                  // as, less the gap the carousel keeps beside it.
                  final weights = this.weights(box.maxWidth, focus);
                  pace = weights.first / weights.reduce(math.max);
                  final unit =
                      box.maxWidth / weights.fold<int>(0, (a, w) => a + w);
                  final sizes = (
                    small:
                        unit * QuantlayCarouselTheme.stripSmallWeight - gap,
                    medium:
                        unit * QuantlayCarouselTheme.stripMediumWeight - gap,
                    large:
                        unit * QuantlayCarouselTheme.stripLargeWeight - gap,
                  );
                  // The strip grows with the reader's text, as its loading
                  // and empty states do: a tile never clips its words.
                  return ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(
                      physics: _PacedPhysics(
                        currentPace,
                        parent: ScrollConfiguration.of(
                          context,
                        ).getScrollPhysics(context),
                      ),
                    ),
                    child: SizedBox(
                    height: SlateRail.height(context),
                    child: Focus(
                      canRequestFocus: false,
                      skipTraversal: true,
                      onKeyEvent: (_, event) => key(games, event),
                      child: NotificationListener<ScrollNotification>(
                        onNotification: scrolled,
                        child: CarouselView.weighted(
                        key: const ValueKey('slate-finder-games'),
                        controller: carousel,
                        // The stretch follows the reader along the week.
                        onIndexChanged: led,
                        flexWeights: weights,
                        itemSnapping: true,
                        shrinkExtent: QCompact.touch,
                        padding: EdgeInsets.only(right: gap),
                        backgroundColor: Colors.transparent,
                        elevation: 0,
                        // Each game draws its own corners and press (the selected
                        // one a panel's and taller), so the slot is square,
                        // and unclipped: each game's shadow falls past it.
                        shape: const RoundedRectangleBorder(),
                        itemClipBehavior: Clip.none,
                        enableSplash: false,
                        children: [
                          for (final g in games)
                            _SlotGame(
                              game: g,
                              selected: g.id == widget.selectedId,
                              onTap: openable(g)
                                  ? () {
                                      expand(games.indexOf(g));
                                      widget.onOpen(g);
                                    }
                                  : null,
                              sizes: sizes,
                              lead: identical(g, games.first),
                              focusNode: node(g.id),
                              // Every game carries its day (owner
                              // 2026-10-15: "add day of week to all"), shown
                              // from the medium tile up, so a tile reads
                              // alone wherever the strip is scrolled to.
                              day: g.local == null
                                  ? null
                                  : SlateSchedule.days[g.local!.weekday - 1]
                                        .toUpperCase(),
                            ),
                        ],
                      ),
                      ),
                    ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

/// A strip's drag, scaled by [pace] (see [_CompactFinderState.pace]); every
/// other thing it does is its parent's. Equal where the pace is read from
/// the same place, so the scroll position is not rebuilt as it changes.
class _PacedPhysics extends ScrollPhysics {
  const _PacedPhysics(this.pace, {super.parent});
  final double Function() pace;

  @override
  _PacedPhysics applyTo(ScrollPhysics? ancestor) =>
      _PacedPhysics(pace, parent: buildParent(ancestor));

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) =>
      super.applyPhysicsToUserOffset(position, offset * pace());

  @override
  bool operator ==(Object other) =>
      other is _PacedPhysics && other.pace == pace && other.parent == parent;

  @override
  int get hashCode => Object.hash(pace, parent);
}

/// One game of the week's strip, an item of its carousel (owner 2026-10-13:
/// "add distinct formatting to each size as a morph as it scrolls"). It is
/// what its width allows, and as the carousel grows or shrinks it the parts
/// reveal and compact, either way:
///
///  * small: the two teams' initials, stacked;
///  * medium: the two crests round an "@", then the weather at kickoff;
///  * large: the crests, the kickoff time, then the weather.
///
/// A final reads its points beside each crest and carries no time or weather.
/// The item paints its own ground on the tile; the game the reader is on
/// is a step lighter and edged in the site's accent (owner 2026-10-13: "a
/// selected effect that matches its new form"); the carousel gives the
/// control corner and the press.
class _SlotGame extends StatefulWidget {
  const _SlotGame({
    required this.game,
    required this.selected,
    required this.onTap,
    required this.sizes,
    this.lead = false,
    this.focusNode,
    this.day,
  });
  final SlateGame game;
  final bool selected;

  /// The strip's focus for this game (the keyboard's way along it).
  final FocusNode? focusNode;

  /// The day this game opens ("SUN"), when it is the first of its day
  /// along the strip: the strip's day marker (owner 2026-10-13: "add a day
  /// marker in the rail as well to separate them").
  final String? day;

  /// The week's first game: the one a debug build's "in play" puts live.
  final bool lead;

  /// Opens the game; none when it cannot be opened.
  final VoidCallback? onTap;

  /// The widths the carousel gives a small, a medium and a large game.
  final ({double small, double medium, double large}) sizes;

  @override
  State<_SlotGame> createState() => _SlotGameState();
}

class _SlotGameState extends State<_SlotGame> {
  /// [t] from [from] to [to], eased to 0..1: a part of the morph that waits
  /// for the item to be partway between two sizes.
  static double ramp(double t, double from, double to) =>
      Curves.easeInOut.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) => kDebugMode
      ? ListenableBuilder(
          listenable: Listenable.merge([
            weekStateOverride,
            gamesPostponedOverride,
          ]),
          builder: (context, _) => _build(context, _fixture),
        )
      : _build(context, null);

  /// FIXTURE, debug builds only: the state the theme menu's dev section
  /// puts this tile in; null shows the game as it is.
  GamePhase? get _fixture {
    if (gamesPostponedOverride.value) return GamePhase.postponed;
    return switch (weekStateOverride.value) {
      null => null,
      WeekPageState.ahead || WeekPageState.nextWeekUp => GamePhase.pregame,
      WeekPageState.inPlay => widget.lead ? GamePhase.live : GamePhase.pregame,
      WeekPageState.settled => GamePhase.finalScore,
    };
  }

  /// The tile in its game's state (owner 2026-10-13, the board's M3 state
  /// styles), or in [fixture]'s with the fixture's own numbers:
  ///
  ///  * upcoming: the tile's container with muted ink, the kickoff and the
  ///    weather then;
  ///  * live: the error container, the live pip beside the clock, the score
  ///    in place of the kickoff;
  ///  * final: the low container, the score with FINAL, the losing crest at
  ///    M3's inactive opacity (.38) so the eye goes to the winner;
  ///  * postponed or delayed: the inverse surface, a warning mark and the
  ///    state in bold capitals.
  Widget _build(BuildContext context, GamePhase? fixture) {
    final game = widget.game, m = game.member;
    final type = context.qlType;
    final scheme = context.qlScheme;
    final surfaces = QuantlaySurfaces.of(context);
    final real = game.score;
    final phase = fixture ?? real?.phase ?? GamePhase.pregame;
    final (int? away, int? home, String status) = switch (phase) {
      GamePhase.live when fixture != null => (14, 7, 'Q2 · 4:12'),
      GamePhase.finalScore when fixture != null => (24, 17, 'Final'),
      GamePhase.postponed when fixture != null => (null, null, 'Postponed'),
      _ => (real?.awayScore, real?.homeScore, real?.status ?? ''),
    };
    // The ground is the state's container. An upcoming game the reader is
    // on is one step up the tonal ladder, which is how the site raises a
    // surface (no shadow shell, by ruling of 23 September). The selected
    // game is told by its shape, its size and its lift, never a drawn edge
    // (owner 2026-10-17, the polish pass: "they can go"); the carousel's edge
    // stays as clear room, so the tile keeps one geometry.
    // Riding a scene's sky, the chosen game still to be played is the
    // strip's brightest pane, the bone of the brand with the carbon on it,
    // so it reads chosen on any sky ([QSkyGlass]); glass still, the sky
    // showing through it as through the others (owner 2026-10-22: "keep the
    // liquid glass effect just make it less opaque").
    final paneChosen =
        QSkyGlass.of(context) &&
        widget.selected &&
        phase == GamePhase.pregame;
    final (Color ground, Color onGround) = paneChosen
        ? (QuantlayColors.bone, QuantlayColors.carbon)
        : switch (phase) {
      GamePhase.live => (scheme.errorContainer, scheme.onErrorContainer),
      GamePhase.finalScore => (scheme.surfaceContainerLow, scheme.onSurface),
      GamePhase.postponed => (
        scheme.inverseSurface,
        scheme.onInverseSurface,
      ),
      GamePhase.pregame => (
        widget.selected
            ? scheme.brightness == Brightness.light
                  ? surfaces.sheet
                  : scheme.surfaceContainerHigh
            : surfaces.tile,
        scheme.onSurfaceVariant,
      ),
    };
    final ink = type.caption.copyWith(color: onGround);
    final mark = type.kicker.copyWith(color: onGround);
    // Each game's broadcasters, national TV first, as ESPN's scoreboard
    // lists them (the backend reads them when the schedule cuts over).
    final networks = game.score?.networks ?? const <String>[];
    final at = game.local;
    final hair = context.qlSpacing.horizontal(QSpace.hair);
    final tight = context.qlSpacing.horizontal(QSpace.tight);
    final lost = phase == GamePhase.finalScore && away != null && home != null
        ? away < home
              ? m.awayCode
              : home < away
              ? m.homeCode
              : null
        : null;
    // The selected game fills the slot with a panel's corners, on the sky's
    // glass and off it (owner 2026-10-23: the strip "is not showing the new
    // rounded edges"); the others sit a hair smaller inside it as pills,
    // M3's full corner, rounding to an oval as they shrink to the small game
    // (owner 2026-10-13: "make the non selected tiles pills … then oval for
    // the small one").
    const edge = BorderSide(
      color: Colors.transparent,
      width: QuantlayCarouselTheme.edgeWidth,
    );
    ShapeBorder shapeAt(double width) {
      if (widget.selected) return context.qlShapes.panel.copyWith(side: edge);
      final toMedium =
          ((width - widget.sizes.small) /
                  (widget.sizes.medium - widget.sizes.small))
              .clamp(0.0, 1.0);
      return ShapeBorder.lerp(
        context.qlShapes.oval.copyWith(side: edge),
        context.qlShapes.pill.copyWith(side: edge),
        toMedium,
      )!;
    }
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : QuantlayCarouselTheme.duration;
    final scoreLine = away == null || home == null
        ? null
        : Text.rich(
            QFinalScoreText.span(
              context,
              '$away–$home',
              // Only a final weighs its points.
              away: phase == GamePhase.finalScore ? away : null,
              home: phase == GamePhase.finalScore ? home : null,
              style: type.dataStrong.copyWith(color: onGround),
            ),
          );
    return Semantics(
      key: ValueKey('slate-finder-slot-game-${game.id}'),
      button: widget.onTap != null,
      selected: widget.selected,
      label: 'Open ${m.title}',
      onTap: widget.onTap,
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, slot) {
          final shape = shapeAt(slot.maxWidth);
          final surfaces = QuantlaySurfaces.of(context);
          return AnimatedPadding(
            duration: duration,
            curve: Curves.easeOut,
            // The slot keeps its shadow's room clear (the carousel clips).
            padding:
                surfaces.tileLiftRoom +
                EdgeInsets.symmetric(vertical: widget.selected ? 0 : hair / 2),
            child: _TileGround(
              duration: duration,
              ground: ground,
              shape: shape,
              selected: widget.selected,
              lift: surfaces.tileLift,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  focusNode: widget.focusNode,
                  onTap: widget.onTap,
                  customBorder: shape,
                  child: LayoutBuilder(
                    builder: (context, box) {
                      // The tile's own width: the edge, clear at rest, is always
                      // there and takes its width from inside.
                      final w = box.maxWidth + 2 * QuantlayCarouselTheme.edgeWidth;
                      // How far the item has grown from its smallest toward its
                      // medium, and from its medium toward its large.
                      final toMedium =
                          ((w - widget.sizes.small) /
                                  (widget.sizes.medium - widget.sizes.small))
                              .clamp(0.0, 1.0);
                      final toLarge =
                          ((w - widget.sizes.medium) /
                                  (widget.sizes.large - widget.sizes.medium))
                              .clamp(0.0, 1.0);
                      final initials = 1 - ramp(toMedium, 0, .6);
                      final crests = ramp(toMedium, .4, 1);
                      final medium = ramp(toMedium, .5, 1);
                      final content = OverflowBox(
                        alignment: AlignmentDirectional.centerStart,
                        minWidth: box.maxWidth,
                        maxWidth: double.infinity,
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: tight),
                          child: Opacity(
                            opacity: widget.onTap != null ? 1 : .5,
                            child: Builder(
                              builder: (context) {
                                // The end of the tile, by state: what a medium
                                // tile shows, and what a large one adds.
                                final trailing = <(double, Widget)>[
                                  ...switch (phase) {
                                    // The kickoff and where it airs, on one
                                    // line (owner 2026-10-13), on a large tile;
                                    // a medium one keeps its crests.
                                    GamePhase.pregame => [
                                      if (at != null || networks.isNotEmpty)
                                        (
                                          toLarge,
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            spacing: hair,
                                            children: [
                                              if (at != null)
                                                Text(
                                                  SlateSchedule.timeLabel(at),
                                                  style: ink,
                                                ),
                                              if (networks.isNotEmpty)
                                                NetworkMark(
                                                  networks: networks,
                                                  ink: onGround,
                                                  ground: ground,
                                                ),
                                            ],
                                          ),
                                        ),
                                    ],
                                    // A score over its state, as a scoreboard
                                    // stacks them: the live clock with its pip,
                                    // or FINAL. A medium tile keeps only the
                                    // state's cue (the pip; a final's faded
                                    // loser).
                                    GamePhase.live => [
                                      (medium, LivePip(color: scheme.error)),
                                      if (scoreLine != null)
                                        (
                                          toLarge,
                                          Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.end,
                                            children: [
                                              scoreLine,
                                              if (status.isNotEmpty)
                                                Text(status, style: mark),
                                            ],
                                          ),
                                        ),
                                    ],
                                    GamePhase.finalScore => [
                                      if (scoreLine != null)
                                        (
                                          toLarge,
                                          Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.end,
                                            children: [
                                              scoreLine,
                                              Text('FINAL', style: mark),
                                            ],
                                          ),
                                        ),
                                    ],
                                    GamePhase.postponed => [
                                      (
                                        medium,
                                        Icon(
                                          Icons.warning_amber_rounded,
                                          size: QuantlayActionLanguage.of(
                                            context,
                                          ).iconSize,
                                          color: onGround,
                                        ),
                                      ),
                                      (
                                        toLarge,
                                        Text(
                                          status.toLowerCase().contains('delay')
                                              ? 'DELAYED'
                                              : 'PPD',
                                          style: mark.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  },
                                ];
                                final ends = trailing.any((e) => e.$1 > 0);
                                // The matchup and its state as one group,
                                // centred, a snug gap between them (owner
                                // 2026-10-13: "they do not look connected"):
                                // held to the two ends, the empty middle split
                                // the tile in two.
                                return Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  spacing: ends
                                      ? context.qlSpacing.horizontal(QSpace.snug)
                                      : 0,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _Reveal(
                                          factor: 1 - toMedium,
                                          opacity: initials,
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              for (final code in [
                                                m.awayCode,
                                                m.homeCode,
                                              ])
                                                Opacity(
                                                  opacity: code == lost ? .38 : 1,
                                                  child: Text(
                                                    code,
                                                    style: ink.copyWith(height: 1),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        _Reveal(
                                          factor: toMedium,
                                          opacity: crests,
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            spacing: hair,
                                            children: [
                                              _crest(m.awayCode, ground, lost),
                                              _crest(m.homeCode, ground, lost),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        for (final (factor, child) in trailing)
                                          _Reveal(
                                            factor: factor,
                                            opacity: factor,
                                            child: Padding(
                                              padding: EdgeInsetsDirectional.only(
                                                start: hair,
                                              ),
                                              child: child,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                      );
                      final day = widget.day;
                      // The small tile is the initials alone (owner 2026-10-15:
                      // "keep it only the names until it's expanded"): the day
                      // arrives with the medium tile, with the matchup eased
                      // down beneath it as it does.
                      if (day == null || medium == 0) return content;
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          Padding(
                            padding: EdgeInsets.only(top: hair * 2 * medium),
                            child: content,
                          ),
                          Align(
                            alignment: Alignment.topCenter,
                            child: Opacity(
                              opacity: medium,
                              child: Padding(
                                padding: EdgeInsets.only(top: hair / 2),
                                child: Text(
                                  day,
                                  style: type.metadata.copyWith(
                                    color: onGround.withValues(alpha: .7),
                                    height: 1,
                                  ),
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
            ),
          );
        },
      ),
    );
  }

  /// One side's crest, on the tile's [ground] so its artwork suits it; the
  /// losing side of a final at M3's inactive opacity.
  Widget _crest(String code, Color ground, String? lost) => Opacity(
    opacity: code == lost ? .38 : 1,
    // M3's standard icon, half its touch target.
    child: QCrestMark(code, size: QCompact.touch / 2, ground: ground),
  );
}


/// A part of a morphing item, shown [factor] of its width from the start and
/// faded to [opacity]: at 0 it takes no room at all.
class _Reveal extends StatelessWidget {
  const _Reveal({
    required this.factor,
    required this.opacity,
    required this.child,
  });
  final double factor, opacity;
  final Widget child;

  @override
  Widget build(BuildContext context) => factor <= 0
      ? const SizedBox.shrink()
      : ClipRect(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: factor,
            child: Opacity(opacity: opacity, child: child),
          ),
        );
}

/// The week as a list, grouped under its kickoff headers, with the field
/// that narrows it. Kickoff order stays the sort: typing only takes games
/// away, and a slot left with none leaves with its header.
class _FinderSheet extends StatefulWidget {
  const _FinderSheet({
    required this.schedule,
    required this.slots,
    required this.selectedId,
    required this.enabled,
  });
  final SlateSchedule schedule;
  final List<SlateSlot> slots;
  final String? selectedId;
  final bool enabled;

  /// The field's words, at every width.
  static const findHint = 'Find a team, a player or a prop';

  /// How many games the list is showing: "16 GAMES", or "3 OF 16" while a
  /// lookup narrows it.
  static String countLabel(int total, [int? shown]) =>
      shown == null ? '$total games' : '$shown of $total';

  @override
  State<_FinderSheet> createState() => _FinderSheetState();
}

class _FinderSheetState extends State<_FinderSheet> {
  final query = TextEditingController();
  final focus = FocusNode(debugLabel: 'slate-finder');
  final heads = <String, GlobalKey>{};
  RailLookup? lookup;
  String typed = '';

  @override
  void initState() {
    super.initState();
    query.addListener(() {
      final next = query.text.trim();
      if (next == typed) return;
      if (next.isNotEmpty && lookup == null) {
        RailLookup.load().then((value) {
          if (mounted) setState(() => lookup = value);
        });
      }
      setState(() => typed = next);
    });
    // The field asks for the keyboard.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) focus.requestFocus();
    });
  }

  @override
  void dispose() {
    query.dispose();
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final q = typed.toLowerCase();
    final match = q.isEmpty
        ? null
        : _RailMatch.of(q, widget.schedule.games, lookup);
    // The week's lines, where the shell offers them, once there are words.
    final props = q.isEmpty
        ? null
        : QCompactFinder.props.value?.call(
            typed,
            () => Navigator.pop(context),
          );
    final slots = match == null
        ? widget.slots
        : [
            for (final slot in widget.slots)
              if (slot.games.any((g) => match.ids.contains(g.id)))
                SlateSlot(
                  id: slot.id,
                  label: slot.label,
                  live: slot.live,
                  games: List.unmodifiable(
                    slot.games.where((g) => match.ids.contains(g.id)),
                  ),
                ),
          ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            QCompact.padding,
            12,
            QCompact.padding,
            4,
          ),
          child: TextField(
            key: const ValueKey('slate-finder-search'),
            controller: query,
            focusNode: focus,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              isDense: true,
              hintText: _FinderSheet.findHint,
              prefixIcon: const Icon(Icons.search, size: 18),
              // Clearing restores the week.
              suffixIcon: query.text.isEmpty
                  ? null
                  : IconButton(
                      key: const ValueKey('slate-finder-clear'),
                      tooltip: 'Clear',
                      onPressed: query.clear,
                      icon: const Icon(Icons.close, size: 18),
                    ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: QCompact.padding),
          child: Semantics(
            liveRegion: true,
            // The desktop row's count, then what the lookup found, as the
            // desktop strip adds it at its end; the time zone a desktop
            // tooltip gives stays in words here, where nothing hovers.
            child: Text(
              [
                _FinderSheet.countLabel(
                  widget.schedule.games.length,
                  match?.ids.length,
                ),
                if (match == null)
                  'Times ${SlateSchedule.zone.label}'
                else
                  ?match.hint,
              ].join(' · '),
              key: const ValueKey('slate-finder-count'),
              style: type.metadata,
            ),
          ),
        ),
        Expanded(
          child: match != null && match.ids.isEmpty && props == null
              ? Padding(
                  padding: const EdgeInsets.all(QCompact.padding),
                  child: Column(
                    key: const ValueKey('slate-finder-empty'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'No game this week matches “$typed”.',
                        style: type.body,
                      ),
                      TextButton(
                        onPressed: query.clear,
                        child: const Text('Clear'),
                      ),
                    ],
                  ),
                )
              : ListView(
                  key: const ValueKey('slate-finder-list'),
                  padding: EdgeInsets.fromLTRB(
                    QCompact.padding,
                    0,
                    QCompact.padding,
                    QCompact.padding + MediaQuery.viewInsetsOf(context).bottom,
                  ),
                  children: [
                    if (match != null && match.ids.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Text(
                          'No game this week matches “$typed”.',
                          key: const ValueKey('slate-finder-empty'),
                          style: type.body,
                        ),
                      ),
                    for (final slot in slots) ...[
                      Padding(
                        key: heads.putIfAbsent(slot.id, GlobalKey.new),
                        padding: const EdgeInsets.only(top: 16, bottom: 4),
                        child: Semantics(
                          header: true,
                          child: Text(slot.label, style: type.kicker),
                        ),
                      ),
                      for (final g in slot.games)
                        SlateGameRow(
                          key: ValueKey('slate-finder-${g.id}'),
                          game: g,
                          selected: g.id == widget.selectedId,
                          onTap: widget.enabled && g.member.openable
                              ? () => Navigator.pop(context, g)
                              : null,
                        ),
                    ],
                    // The week's lines the words find, under the games.
                    ?props,
                  ],
                ),
        ),
      ],
    );
  }
}

/// One game in a list of games, the finder's and the saved games' alike:
/// One game in a list of games, the finder's and the saved games' alike:
/// its two small marks, the matchup, and where it stands: the score while it
/// is played, its kickoff until then. The game the reader is on is marked as
/// the rail marks it, a clay underline.
class SlateGameRow extends StatelessWidget {
  const SlateGameRow({
    super.key,
    required this.game,
    required this.selected,
    required this.onTap,
    this.showKickoff = false,
  });
  final SlateGame game;
  final bool selected;
  final VoidCallback? onTap;

  /// The kickoff as the row's second line, where no header above says when.
  final bool showKickoff;

  /// The feed's final for [game], once it is over.
  static LiveScore? finalOf(SlateGame game) {
    final s = game.score;
    return s != null &&
            s.phase == GamePhase.finalScore &&
            s.awayScore != null &&
            s.homeScore != null
        ? s
        : null;
  }

  /// A final reads its score ("ATL 35 · GB 14"), its points in the weight
  /// treatment; any other game says which ground it is played on.
  static String labelOf(SlateGame game) {
    final m = game.member, s = finalOf(game);
    return s == null
        ? '${m.awayCode} at ${m.homeCode}'
        : '${m.awayCode} ${s.awayScore} · ${m.homeCode} ${s.homeScore}';
  }

  /// The current game is marked the way the rail marks it everywhere: a clay
  /// underline under its label, at its neighbours' height and ink. A filled
  /// slab doubles the chip and sits on the strip's scroll line.
  static Widget underlined(BuildContext context, bool selected, Widget label) =>
      DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected
                  ? context.qlNav.selectedLabel
                  : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Padding(padding: const EdgeInsets.only(bottom: 3), child: label),
      );

  @override
  Widget build(BuildContext context) {
    final type = context.qlType, quiet = context.qlScheme.onSurfaceVariant;
    final m = game.member;
    final score = game.score;
    // A final reads its score in the matchup's place, as the desktop rail's
    // label does; any other game its two teams by name.
    final over = SlateGameRow.finalOf(game);
    final inPlay = score != null && score.phase != GamePhase.pregame;
    // The row's second line (owner 2026-10-15: "we are wasting a lot of real
    // estate here"): a game under way or done says its state; one to come
    // where it is played, and its kickoff where no header above says when.
    // The venues are by the home club's name, as the scenes read them.
    final ground = m.stadium ?? Venues.of(m.home)?.stadium;
    final detail = inPlay
        ? over != null || score.awayScore == null
              ? score.status
              : '${score.awayScore}–${score.homeScore} · ${score.status}'
        : [
            if (showKickoff && game.kickoff != null)
              SlateSchedule.kickoffLabel(game.kickoff!),
            ?ground,
          ].join(' · ');
    // Where it airs, at the row's end.
    final networks = score?.networks ?? const <String>[];
    final airs = networks.isEmpty ? null : NetworkMark.word(networks.first);
    return Semantics(
      button: onTap != null,
      selected: selected,
      label: [
        m.title,
        if (over != null) SlateGameRow.labelOf(game),
        if (detail.isNotEmpty) detail else SlateSchedule.slotLabel(game.kickoff),
        ?airs,
      ].join('. '),
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Opacity(
            opacity: onTap == null ? .5 : 1,
            child: Row(
              spacing: 12,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    QTeamCrest(m.awayCode, size: 26),
                    QTeamCrest(m.homeCode, size: 26),
                  ],
                ),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      SlateGameRow.underlined(
                        context,
                        selected,
                        QFinalScoreText(
                          over == null ? m.title : SlateGameRow.labelOf(game),
                          away: over?.awayScore,
                          home: over?.homeScore,
                          style: type.label,
                        ),
                      ),
                      // A live score moves every play and stays plain.
                      if (detail.isNotEmpty)
                        Text(
                          detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type.caption.copyWith(color: quiet),
                        ),
                    ],
                  ),
                ),
                if (airs != null)
                  Text(
                    airs,
                    key: ValueKey('slate-finder-network-${game.id}'),
                    style: type.kicker.copyWith(color: quiet),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A game's ground: raised off the tray (owner 2026-10-16: "apply to the
/// tiles"), or, riding a scene's sky in the iOS app ([QSkyGlass]), a pane of
/// glass in the strip's one layer (owner 2026-10-17: "use liquid glass for
/// the team tiles … above"), its state's colour washed through it, the
/// chosen game's the stronger.
class _TileGround extends StatelessWidget {
  const _TileGround({
    required this.duration,
    required this.ground,
    required this.shape,
    required this.selected,
    required this.lift,
    required this.child,
  });
  final Duration duration;
  final Color ground;
  final ShapeBorder shape;
  final bool selected;
  final List<BoxShadow> lift;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!QSkyGlass.of(context)) {
      return AnimatedContainer(
        duration: duration,
        curve: Curves.easeOut,
        decoration: ShapeDecoration(color: ground, shape: shape, shadows: lift),
        child: child,
      );
    }
    return LayoutBuilder(
      builder: (context, box) => GlassContainer(
        // The chosen game a panel's corners, as off the sky, the others their
        // pill: glass draws its rim only round a corner (owner 2026-10-22,
        // given the two side by side: round corners).
        shape: selected
            ? LiquidRoundedRectangle(borderRadius: context.qlShapes.md)
            : LiquidRoundedSuperellipse(borderRadius: box.maxHeight / 2),
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOut,
          // The chosen pane brighter than the rest, never solid: its glass
          // still bends the sky.
          decoration: ShapeDecoration(
            color: ground.withValues(
              alpha: selected ? QSkyGlass.chosen : QSkyGlass.pane,
            ),
            shape: shape,
          ),
          child: child,
        ),
      ),
    );
  }
}
