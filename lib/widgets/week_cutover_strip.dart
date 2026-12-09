import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../features/homepage/slate_schedule.dart';
import '../features/live/live_feed.dart';
import '../features/review/placement.dart';
import '../features/state/state_words.dart';
import '../theme.dart';
import 'final_score.dart';
import 'team_crest.dart';

/// The strip is a dark slab on every theme, as the week cutover board draws
/// it: bone type; bars that rise and brighten as the week is played; the
/// live colour while a ball is in the air; the lit colour once the week is
/// whole; clay only for could not link, the one state that is an error.
/// The strip's inks. On the week page it is the dark slab it has always
/// been; quiet (the game page's live tracker, owner 2026-09-29: "less
/// imposing while keeping the mech underneath") it takes the page's own
/// card and inks, over the same bars, readout and taps.
@immutable
class _Slab {
  const _Slab({
    required this.card,
    required this.title,
    required this.text,
    required this.quiet,
    required this.live,
    required this.lit,
    required this.clay,
  });
  final Color card, title, text, quiet, live, lit, clay;
  Color get toCome => Color.lerp(card, title, .16)!;
  Color get played => Color.lerp(card, title, .52)!;

  static const dark = _Slab(
    card: QuantlayColors.darkCard,
    title: QuantlayColors.bone,
    text: QuantlayColors.mutedBone,
    quiet: QuantlayColors.taupe,
    live: QuantlayColors.darkLive,
    lit: QuantlayColors.darkLit,
    clay: QuantlayColors.clay,
  );

  /// The page's own card and inks.
  static _Slab page(BuildContext context) {
    final s = context.qlScheme, ink = QuantlayReadingColors.of(context);
    return _Slab(
      card: QuantlaySurfaces.of(context).sheet,
      title: s.onSurface,
      text: s.onSurfaceVariant,
      quiet: s.onSurfaceVariant,
      live: s.error,
      lit: ink.over,
      clay: ink.under,
    );
  }

  static _Slab of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SlabScope>()?.slab ?? dark;
}

class _SlabScope extends InheritedWidget {
  const _SlabScope({required this.slab, required super.child});
  final _Slab slab;
  @override
  bool updateShouldNotify(_SlabScope old) => !identical(old.slab, slab);
}

/// The week as the page holds it (NEVER CUT OVER MID-READ): the hero slot
/// reads its name from this copy, the one the page's title and strip read,
/// so a new week reaches all three together, on load or on return.
class HeldWeek extends InheritedWidget {
  const HeldWeek({super.key, required this.entry, required super.child});
  final WeekEntry? entry;
  static WeekEntry? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HeldWeek>()?.entry;
  @override
  bool updateShouldNotify(HeldWeek old) => entry != old.entry;
}

/// The hero slot's name for the game in it, from the feed's week entry: a
/// fact about that game (THE HERO FOLLOWS THE SLATE). Without an entry the
/// slot keeps its old name.
String slateHeroName(WeekEntry? entry, String? gameId) =>
    entry?.labelFor(gameId)?.words ?? WeekWords.gameOfTheWeek;

/// The hero slot's line beneath its name while the slot is Tonight or Next
/// up: the kickoff, and how far off it is. Display only; the name is the
/// feed's fact and nothing is decided from [now].
String? slateHeroLine(WeekEntry? entry, String? gameId, DateTime now) {
  final label = entry?.labelFor(gameId);
  if (entry == null ||
      (label != HeroLabel.tonight && label != HeroLabel.nextUp)) {
    return null;
  }
  final at =
      entry.game(gameId)?.kickoff ??
      (entry.hero?.gameId == gameId ? entry.hero?.kickoff : null);
  if (at == null) return null;
  final local = SlateSchedule.local(at);
  final day =
      '${SlateSchedule.days[local.weekday - 1]} ${SlateSchedule.timeLabel(local)} ${SlateSchedule.zone.label}';
  final d = at.difference(now);
  String count(int n, String unit) => 'in $n $unit${n == 1 ? '' : 's'}';
  final until = d.isNegative
      ? null
      : d.inMinutes < 60
      ? count(math.max(1, d.inMinutes), 'minute')
      : d.inHours < 36
      ? count(d.inHours, 'hour')
      : count((d.inHours / 24).round(), 'day');
  return until == null ? day : '$day · $until';
}

/// The week the slate is on, as one card: its title and tag say where the
/// week is, one bar per game in kickoff order says where each game is, and
/// a sentence says it in words. Everything in it is read from the feed's
/// week entry; nothing is inferred from the clock. Identity lives in the
/// small marks of the game being read, never in a field of club colour.
///
/// A bar is a game: tap it, run a finger along the strip, or move with the
/// arrow keys to read it beneath; open it from there (Enter opens it too).
/// A game still to be played opens on the Games page, a final opens its
/// settled game page.
class WeekCutoverStrip extends StatefulWidget {
  const WeekCutoverStrip({
    super.key,
    required this.entry,
    required this.onOpen,
    required this.onSettlement,
    this.scores = const [],
    this.openable,
    this.placements = const {},
    this.quiet = false,
  });
  final WeekEntry entry;
  final List<LiveScore> scores;

  /// Where each linked final landed in its saved forecast, once its
  /// settlement has loaded: the spines mark the ones outside nine in ten.
  final Map<String, Placement> placements;
  final ValueChanged<String> onOpen, onSettlement;

  /// The game page's live tracker: the page's own card and inks, lower
  /// bars, no sentence; the same bars, readout and taps.
  final bool quiet;

  /// Whether a game to be played has a forecast to open; the entry's own
  /// saved flag when not given.
  final bool Function(String gameId)? openable;

  /// The card's name for the week's state. Game of the week is a hero label
  /// a game earns on its day, never a name for sixteen games, so a week
  /// still to start is named for itself.
  static String title(WeekEntry e) => switch (e.state) {
    WeekEntryState.ahead || WeekEntryState.nextWeekUp => WeekWords.ahead(
      e.week,
    ),
    WeekEntryState.inPlay => WeekWords.inPlay,
    WeekEntryState.settled => WeekWords.settled,
  };

  /// The corner tag: the next kickoff before the week starts, the week's
  /// own number once the slate has moved on to it; how many are live while
  /// it is played, how many finals are linking once none is; all final once
  /// it is whole.
  static (String, Color) tag(WeekEntry e) => _tagIn(e, _Slab.dark);

  static (String, Color) _tagIn(WeekEntry e, _Slab slab) {
    if (e.state == WeekEntryState.settled) {
      return (WeekWords.allFinal, slab.lit);
    }
    if (e.state == WeekEntryState.nextWeekUp) {
      return (WeekWords.weekTag(e.week), slab.quiet);
    }
    if (e.live > 0) return (WeekWords.live(e.live), slab.live);
    final next = e.games
        .where((g) => g.state == WeekGameState.toCome && g.kickoff != null)
        .firstOrNull;
    if (next != null) return (SlateSchedule.slotLabel(next.kickoff), slab.quiet);
    final linking = e.count(WeekGameState.linking);
    if (linking > 0) {
      return (SettlementWords.linkingKicker(linking), slab.quiet);
    }
    return (WeekWords.weekTag(e.week), slab.quiet);
  }

  /// The week in words, only what is on the strip.
  static String sentence(WeekEntry e) => switch (e.state) {
    WeekEntryState.ahead => WeekWords.aheadLine(e.saved),
    WeekEntryState.nextWeekUp => WeekWords.nextWeekUpLine(e.saved),
    WeekEntryState.inPlay => WeekWords.inPlayLine(
      finals: e.finals,
      live: e.live,
      toCome: e.toCome,
      couldNotLink: e.couldNotLink,
    ),
    WeekEntryState.settled => WeekWords.settledLine(
      settled: e.linked,
      couldNotLink: e.couldNotLink,
    ),
  };

  @override
  State<WeekCutoverStrip> createState() => _WeekCutoverStripState();
}

class _WeekCutoverStripState extends State<WeekCutoverStrip> {
  final focus = FocusNode(debugLabel: 'week-strip');
  String? selected, hovered;

  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }

  List<WeekEntryGame> get games => widget.entry.games;

  /// The game read beneath the strip until the reader picks one: the
  /// slate's hero, else the first game in play, else the next to come.
  String get resting {
    final e = widget.entry;
    final hero = e.hero?.gameId;
    if (hero != null && e.game(hero) != null) return hero;
    return (games.where((g) => g.state == WeekGameState.inPlay).firstOrNull ??
            games.where((g) => g.state == WeekGameState.toCome).firstOrNull ??
            games.last)
        .gameId;
  }

  String get current {
    final chosen = selected;
    return chosen != null && widget.entry.game(chosen) != null
        ? chosen
        : resting;
  }

  bool opensSettlement(WeekEntryGame g) =>
      g.isFinal ||
      g.state == WeekGameState.linking ||
      g.state == WeekGameState.settled;
  bool canOpen(WeekEntryGame g) =>
      opensSettlement(g) || (widget.openable?.call(g.gameId) ?? g.saved);
  void open(WeekEntryGame g) {
    if (!canOpen(g)) return;
    opensSettlement(g)
        ? widget.onSettlement(g.gameId)
        : widget.onOpen(g.gameId);
  }

  void choose(String id) {
    if (id == selected) return;
    setState(() => selected = id);
    HapticFeedback.selectionClick();
  }

  /// A tap on a bar goes to its game; a game with nothing to open is read
  /// beneath the strip instead, which says why.
  void tapped(String id) {
    final g = widget.entry.game(id);
    if (g == null) return;
    choose(id);
    open(g);
  }

  KeyEventResult key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final at = games.indexWhere((g) => g.gameId == current);
    final step = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowLeft => -1,
      LogicalKeyboardKey.arrowRight => 1,
      _ => 0,
    };
    if (step != 0) {
      choose(games[(at + step).clamp(0, games.length - 1)].gameId);
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.enter ||
        e.logicalKey == LogicalKeyboardKey.space) {
      open(games[math.max(0, at)]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    final type = context.qlType;
    final slab = widget.quiet ? _Slab.page(context) : _Slab.dark;
    final (tagText, tagColor) = WeekCutoverStrip._tagIn(e, slab);
    final sentence = WeekCutoverStrip.sentence(e);
    final shown = e.game(hovered) ?? e.game(current)!;
    return Semantics(
      container: true,
      label: '${WeekWords.ahead(e.week)}. $sentence',
      child: Focus(
        focusNode: focus,
        onKeyEvent: key,
        child: _SlabScope(
          slab: slab,
          child: DecoratedBox(
          key: const ValueKey('week-cutover-strip'),
          decoration: BoxDecoration(
            color: slab.card,
            borderRadius: BorderRadius.circular(QuantlaySurfaces.cardRadius),
          ),
          child: Padding(
            padding: widget.quiet
                ? const EdgeInsets.fromLTRB(16, 12, 16, 10)
                : const EdgeInsets.fromLTRB(18, 16, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          WeekCutoverStrip.title(e),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: widget.quiet
                              ? type.label.copyWith(color: slab.title)
                              : type.headline.copyWith(
                                  fontSize: 19,
                                  color: slab.title,
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      tagText,
                      key: const ValueKey('week-cutover-tag'),
                      style: type.kicker.copyWith(color: tagColor),
                    ),
                  ],
                ),
                SizedBox(height: widget.quiet ? 8 : 12),
                _Bars(
                  height: widget.quiet ? 24 : 44,
                  games: games,
                  current: current,
                  hovered: hovered,
                  outliers: {
                    for (final p in widget.placements.entries)
                      if (p.value == Placement.outside) p.key,
                  },
                  onChoose: choose,
                  onOpen: tapped,
                  onHover: (id) {
                    if (id != hovered) setState(() => hovered = id);
                  },
                ),
                // Quiet, the bars and the game read beneath them say it.
                if (!widget.quiet) ...[
                  const SizedBox(height: 12),
                  Text(
                    sentence,
                    key: const ValueKey('week-cutover-sentence'),
                    style: type.body.copyWith(color: slab.text),
                  ),
                ],
                SizedBox(height: widget.quiet ? 14 : 22),
                _Readout(
                  game: shown,
                  placement: widget.placements[shown.gameId],
                  score: widget.scores
                      .where((s) => s.gameId == shown.gameId)
                      .firstOrNull,
                  action: canOpen(shown)
                      ? (opensSettlement(shown) ? 'The result' : 'Open game')
                      : null,
                  onAction: () => open(shown),
                ),
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }
}

/// One bar per game, in kickoff order, a wider gap between kickoff slots.
/// A bar rises as its game is played (to come, in play, final) so the
/// strip reads without its colours; hollow means nothing saved, or a game
/// counted out. The whole strip is the target: a tap opens the nearest
/// bar's game, and a finger run along it reads the bars one by one.
class _Bars extends StatelessWidget {
  const _Bars({
    required this.games,
    required this.current,
    required this.hovered,
    required this.onChoose,
    required this.onOpen,
    required this.onHover,
    required this.outliers,
    this.height = 44,
  });
  final List<WeekEntryGame> games;
  final String current;
  final String? hovered;
  final ValueChanged<String> onChoose, onOpen;

  /// Linked finals outside nine in ten of their saved forecast: where the
  /// week's outliers sit.
  final Set<String> outliers;
  final ValueChanged<String?> onHover;
  /// The bars' full height: 44 on the week page, lower as the game page's
  /// quiet tracker.
  final double height;
  static const tick = 3.0, gap = 3.0, slotGap = 9.0;

  static double rise(WeekEntryGame g) => switch (g.state) {
    WeekGameState.toCome => .42,
    WeekGameState.inPlay => .72,
    WeekGameState.couldNotLink => g.isFinal ? 1 : .42,
    WeekGameState.linking || WeekGameState.settled => 1,
  };

  /// Filled with a forecast to measure against; hollow for nothing saved,
  /// or a game counted out.
  bool filled(WeekEntryGame g) =>
      g.saved && g.state != WeekGameState.couldNotLink;

  static Color colour(WeekEntryGame g, [_Slab slab = _Slab.dark]) =>
      switch (g.state) {
    WeekGameState.toCome => slab.toCome,
    WeekGameState.inPlay => slab.live,
    WeekGameState.linking => slab.played.withValues(alpha: .6),
    WeekGameState.settled => slab.played,
    WeekGameState.couldNotLink => slab.clay,
  };

  String words(WeekEntryGame g) => [
    '${g.away} at ${g.home}',
    switch (g.state) {
      WeekGameState.toCome =>
        g.kickoff == null
            ? 'kickoff to be confirmed'
            : SettlementWords.toCome.toLowerCase(),
      WeekGameState.inPlay => SettlementWords.inPlay.toLowerCase(),
      WeekGameState.linking => 'final, ${SettlementWords.linking.toLowerCase()}',
      WeekGameState.settled => [
        'final, ${SettlementWords.settled.toLowerCase()}',
        if (outliers.contains(g.gameId)) Placement.outside.words,
      ].join(', '),
      WeekGameState.couldNotLink => SettlementWords.couldNotLink.toLowerCase(),
    },
    if (!g.saved) 'no saved forecast',
  ].join(', ');

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final slab = _Slab.of(context);
      // Gaps first: within a kickoff slot bars sit close, between slots the
      // strip opens a little, so the week's shape reads without labels.
      final gaps = <double>[
        for (var i = 1; i < games.length; i++)
          games[i].kickoff == games[i - 1].kickoff ? gap : slotGap,
      ];
      final spent = gaps.fold<double>(0, (a, b) => a + b);
      final width = math.max(2.0, (box.maxWidth - spent) / games.length);
      final starts = <double>[];
      var x = 0.0;
      for (var i = 0; i < games.length; i++) {
        starts.add(x);
        x += width + (i < gaps.length ? gaps[i] : 0);
      }
      String? at(double dx) {
        if (games.isEmpty) return null;
        var best = 0;
        for (var i = 1; i < games.length; i++) {
          if ((starts[i] + width / 2 - dx).abs() <
              (starts[best] + width / 2 - dx).abs()) {
            best = i;
          }
        }
        return games[best].gameId;
      }

      void pick(Offset p) {
        final id = at(p.dx);
        if (id != null) onChoose(id);
      }

      final reduced = QuantlayCarouselTheme.reducedMotion(context);
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        onHover: (e) => onHover(at(e.localPosition.dx)),
        onExit: (_) => onHover(null),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            final id = at(d.localPosition.dx);
            if (id != null) onOpen(id);
          },
          onHorizontalDragStart: (d) => pick(d.localPosition),
          onHorizontalDragUpdate: (d) => pick(d.localPosition),
          child: SizedBox(
            height: height + tick + 4,
            child: Stack(
              children: [
                for (final (i, g) in games.indexed)
                  Positioned(
                    left: starts[i],
                    width: width,
                    top: 0,
                    bottom: 0,
                    child: Semantics(
                      button: true,
                      selected: g.gameId == current,
                      label: words(g),
                      onTap: () => onOpen(g.gameId),
                      child: Column(
                        children: [
                          SizedBox(
                            height: height,
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: AnimatedContainer(
                                duration: reduced
                                    ? Duration.zero
                                    : QuantlayCarouselTheme.duration,
                                curve: QuantlayCarouselTheme.curve,
                                height: height * rise(g),
                                decoration: BoxDecoration(
                                  color: filled(g)
                                      ? colour(g, slab)
                                      : Colors.transparent,
                                  border: filled(g)
                                      ? null
                                      : Border.all(
                                          color: colour(g, slab),
                                          width: 1.5,
                                        ),
                                  borderRadius: BorderRadius.circular(2.5),
                                ),
                                // An outlier carries a bone cap.
                                alignment: Alignment.topCenter,
                                child: outliers.contains(g.gameId)
                                    ? Container(
                                        height: 4,
                                        decoration: BoxDecoration(
                                          color: slab.title,
                                          borderRadius:
                                              BorderRadius.circular(2.5),
                                        ),
                                      )
                                    : null,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          // The game being read.
                          Container(
                            height: tick,
                            decoration: BoxDecoration(
                              color: g.gameId == current
                                  ? slab.title
                                  : g.gameId == hovered
                                  ? slab.quiet
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(1.5),
                            ),
                          ),
                        ],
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

/// The game being read: its two small marks, where it stands in words, and
/// the way in.
class _Readout extends StatelessWidget {
  const _Readout({
    required this.game,
    required this.score,
    required this.action,
    required this.onAction,
    this.placement,
  });
  final WeekEntryGame game;
  final LiveScore? score;
  final Placement? placement;
  final String? action;
  final VoidCallback onAction;

  String get kickoff {
    final at = game.kickoff;
    if (at == null) return 'Kickoff to be confirmed';
    final local = SlateSchedule.local(at);
    return '${SlateSchedule.days[local.weekday - 1]} '
        '${SlateSchedule.timeLabel(local)} ${SlateSchedule.zone.label}';
  }

  String get result {
    final s = score;
    return s?.awayScore == null || s?.homeScore == null
        ? 'Final'
        : 'Final ${s!.awayScore}–${s.homeScore}';
  }

  /// Over: its final score is weighed, a live one stays plain.
  bool get resolved => switch (game.state) {
    WeekGameState.linking || WeekGameState.settled => true,
    WeekGameState.couldNotLink => game.isFinal,
    _ => false,
  };

  String get line => switch (game.state) {
    WeekGameState.toCome =>
      '$kickoff · ${game.saved ? 'Saved forecast' : 'No saved forecast'}',
    WeekGameState.inPlay =>
      score?.awayScore == null
          ? SettlementWords.inPlay
          : '${score!.awayScore}–${score!.homeScore} · ${score!.status}',
    WeekGameState.linking => SettlementWords.linkingCard(result),
    WeekGameState.settled =>
      '$result · ${placement == null ? SettlementWords.settled : sentenceCase(placement!.words)}',
    // Counted out at the ceiling, played or not.
    WeekGameState.couldNotLink =>
      '${game.isFinal ? result : kickoff} · ${SettlementWords.couldNotLink}',
  };

  @override
  Widget build(BuildContext context) {
    final type = context.qlType, slab = _Slab.of(context);
    Widget mark(String code) =>
        QCrestMark(code, size: 18, ground: slab.card);
    final teams = type.label.copyWith(color: slab.title);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  mark(game.away),
                  const SizedBox(width: 6),
                  Text(game.away, style: teams),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      'at',
                      style: type.caption.copyWith(color: slab.quiet),
                    ),
                  ),
                  mark(game.home),
                  const SizedBox(width: 6),
                  Text(game.home, style: teams),
                ],
              ),
              const SizedBox(height: 4),
              QFinalScoreText(
                line,
                key: const ValueKey('week-cutover-readout'),
                away: resolved ? score?.awayScore : null,
                home: resolved ? score?.homeScore : null,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: type.caption.copyWith(
                  color: game.state == WeekGameState.couldNotLink
                      ? slab.clay
                      : game.state == WeekGameState.inPlay
                      ? slab.live
                      : slab.text,
                ),
              ),
            ],
          ),
        ),
        if (action != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              foregroundColor: slab.title,
              minimumSize: const Size(0, 44),
              textStyle: type.label,
            ),
            child: Text('$action →'),
          ),
      ],
    );
  }
}
