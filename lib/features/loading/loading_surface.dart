import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart' show QCompact;
import '../../theme.dart';
import '../week/week_field.dart' show WeekField;

/// No values are invented while a saved block is arriving. The caller owns
/// the footprint, shared with its settled grid, and the retry operation.
enum SkeletonLayout {
  scene,
  chart,
  rows,

  /// A label, a two-line headline, a paragraph, then a figure.
  prose,

  /// The market panel: the sentence, the curve, the number and its bar,
  /// the caption and the two actions.
  curve,

  /// Text only: a short label, then lines of prose. It never shimmers.
  lines,

  /// The week on a phone as the page draws it (owner 2026-10-21: "the old
  /// UI shows until the new loads … no old layouts or things should be
  /// displayed"): the page header (the kicker, the title in the serif, the
  /// ⓘ, the line of what the week holds), then the timeline ([WeekField]):
  /// the rail with its hash marks, a day's name and date, each kickoff's
  /// time on its line from its node, and its games' rows under it, each a
  /// card with the two crests and codes, the split bar and the numbers.
  /// Drawn in the page's own column, the rail at [WeekField.rail].
  weekField,

  /// The week wider (owner 2026-10-21, as [weekField]): the kicker over the
  /// title, then each kickoff's heading and its count over its games' rows.
  weekSlots,

  /// A game's Overview as it opens (owner 2026-10-21, as [weekField]): the
  /// who-wins card (the kicker and the team over the number, the bar and
  /// its two sides, the likely score and the total, the strongest calls),
  /// then the first section's heading over its card of rows.
  overview,
}

abstract final class QuantlayLoading {
  static const sweep = Duration(milliseconds: 1400);
  static const cycle = Duration(milliseconds: 2000);
  static const stagger = Duration(milliseconds: 80);
  static const handoff = Duration(milliseconds: 180);
  /// The block timeout. A block on a page that has not resolved by now has
  /// failed, and becomes a sentence and a retry in its own footprint. It is
  /// for blocks only: the app's own start keeps a longer ceiling with a
  /// running readout (web/index.html), because a slow boot is expected.
  static const deadline = Duration(seconds: 8);
  static const maximumMovingBlocks = 2;

  /// Four sweeps, then the block goes flat.
  static const sweeps = 4;

  /// The sweep leans 10 degrees off vertical: a 100 degree gradient.
  static const lean = 10 * math.pi / 180;

  /// The peak is this much lighter than the block, never past the next step
  /// of the ground ladder.
  static const amplitude = .08;
  static int _moving = 0;

  /// Blocks that have already been shown loading this session. A block that
  /// is shown loading again stays a still tint: nothing shimmers twice.
  static final arrived = <String>{};

  /// The sweep's peak for [base]: [amplitude] lighter, capped at [ceiling],
  /// the next step up the ladder, so it is never white and never an accent.
  static Color peak(Color base, Color ceiling) {
    final b = HSLColor.fromColor(base), c = HSLColor.fromColor(ceiling);
    final lightness = math.min(
      b.lightness * (1 + amplitude),
      math.max(b.lightness, c.lightness),
    );
    return b.withLightness(lightness.clamp(0.0, 1.0)).toColor();
  }
}

class LoadingSurface extends StatefulWidget {
  const LoadingSurface({
    super.key,
    required this.label,
    required this.height,
    this.layout = SkeletonLayout.rows,
    this.skeleton,
    this.onRetry,
    this.error,
    this.identity,
    this.animate = true,
    this.card = true,
  });
  final String label;
  final String? identity, error;
  final double height;
  final SkeletonLayout layout;
  final VoidCallback? onRetry;
  final bool animate;

  /// The block's own parts standing empty, in place of a painted [layout]
  /// (owner 2026-10-21: "the old UI shows until the new loads"): the games
  /// strip's tiles, glass where the strip's are. Still; the surface keeps
  /// the wait, its label, its deadline and its retry.
  final Widget? skeleton;

  /// False draws the blocks straight on the surface beneath, for chrome that
  /// sits on the page ground rather than on a card.
  final bool card;
  @override
  State<LoadingSurface> createState() => _LoadingSurfaceState();
}

class _LoadingSurfaceState extends State<LoadingSurface>
    with SingleTickerProviderStateMixin {
  late final clock = AnimationController(
    vsync: this,
    duration: QuantlayLoading.deadline,
  );
  Timer? deadline;
  bool timedOut = false, inspected = false;

  /// This block has been shown loading before: it stays still.
  late final bool seen;
  int leases = 0;

  /// Milliseconds after its neighbour that this block's sweep starts, so the
  /// screen never sweeps as one sheet.
  double offset = 0;

  /// The page's lines, for the layouts drawn from them.
  _Measures? measures;
  @override
  void initState() {
    super.initState();
    seen = !QuantlayLoading.arrived.add(widget.identity ?? widget.label);
    startDeadline();
  }

  void startDeadline() {
    deadline?.cancel();
    deadline = Timer(QuantlayLoading.deadline, () {
      if (mounted) {
        setState(() {
          timedOut = true;
          release();
        });
      }
    });
  }

  void release() {
    QuantlayLoading._moving -= leases;
    leases = 0;
    clock.stop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    measures = _Measures.drawn.contains(widget.layout)
        ? _Measures.of(context)
        : null;
    if (MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled) {
      release();
    }
    if (inspected) return;
    inspected = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          seen ||
          !widget.animate ||
          widget.skeleton != null ||
          const [
            SkeletonLayout.rows,
            SkeletonLayout.lines,
          ].contains(widget.layout) ||
          widget.error != null ||
          MediaQuery.disableAnimationsOf(context) ||
          !TickerMode.valuesOf(context).enabled) {
        return;
      }
      final box = context.findRenderObject();
      final viewport = Offset.zero & MediaQuery.sizeOf(context);
      // First-paint eligibility is permanent: scrolling to a waiting block
      // never starts another shimmer. Two moving blocks for the entire view.
      if (box is! RenderBox ||
          !box.hasSize ||
          !(box.localToGlobal(Offset.zero) & box.size).overlaps(viewport)) {
        return;
      }
      leases = math.min(
        widget.layout == SkeletonLayout.scene ? 1 : 2,
        QuantlayLoading.maximumMovingBlocks - QuantlayLoading._moving,
      );
      if (leases <= 0) return;
      offset =
          (QuantlayLoading._moving * QuantlayLoading.stagger.inMilliseconds)
              .toDouble();
      QuantlayLoading._moving += leases;
      clock.forward();
    });
  }

  void retry() {
    setState(() => timedOut = false);
    // A retry keeps this surface still. Nothing shimmers twice.
    startDeadline();
    widget.onRetry?.call();
  }

  @override
  void didUpdateWidget(LoadingSurface old) {
    super.didUpdateWidget(old);
    if (widget.error != null) release();
    if (old.layout != widget.layout) {
      measures = _Measures.drawn.contains(widget.layout)
          ? _Measures.of(context)
          : null;
    }
  }

  @override
  void dispose() {
    deadline?.cancel();
    release();
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final failed = widget.error != null || timedOut;
    final theme = QuantlayRegisterTheme.of(context);
    final render = context.findRenderObject();
    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: Semantics(
        container: true,
        liveRegion: failed,
        label: failed ? null : 'Loading ${widget.label}',
        child: ClipRRect(
          // A scene waiting keeps a scene's corners (the hero header's); a
          // block's own parts keep theirs, and their shadows.
          borderRadius: widget.skeleton != null && !failed
              ? BorderRadius.zero
              : BorderRadius.circular(
                  widget.layout == SkeletonLayout.scene
                      ? context.qlHeroHeader.corner
                      : QuantlaySurfaces.cardRadius,
                ),
          child: ColoredBox(
            color: widget.card || failed ? theme.paper : Colors.transparent,
            child: failed
                ? LayoutBuilder(
                    builder: (context, bounds) {
                      final message =
                          widget.error ?? '${widget.label} has not arrived.';
                      // A status strip (or an arrival overlay between sizes)
                      // has no room for the card's stacked error and retry.
                      if (bounds.maxHeight < 100) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Tooltip(
                                  message: message,
                                  child: Text(
                                    message,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.qlType.body,
                                  ),
                                ),
                              ),
                              if (widget.onRetry != null)
                                IconButton(
                                  onPressed: retry,
                                  tooltip:
                                      'Retry ${widget.label.toLowerCase()}',
                                  icon: const Icon(Icons.refresh),
                                ),
                            ],
                          ),
                        );
                      }
                      return Center(
                        child: SingleChildScrollView(
                          padding: context.qlSpacing.cardPadding,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                message,
                                textAlign: TextAlign.center,
                                style: context.qlType.body,
                              ),
                              if (widget.onRetry != null)
                                TextButton(
                                  onPressed: retry,
                                  child: Text(
                                    'Retry ${widget.label.toLowerCase()}',
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  )
                : ExcludeSemantics(
                    child:
                        widget.skeleton ??
                        AnimatedBuilder(
                          animation: clock,
                          builder: (context, _) => CustomPaint(
                            painter: _SkeletonPainter(
                              layout: widget.layout,
                              spacing: context.qlSpacing,
                              measures: measures,
                              base: theme.tile,
                              paper: theme.paper,
                              rule: theme.rule,
                              light: QuantlayLoading.peak(
                                theme.tile,
                                theme.paper,
                              ),
                              radius: context.qlShapes.md,
                              elapsed:
                                  clock.value *
                                  QuantlayLoading.deadline.inMilliseconds,
                              moving: leases,
                              offset: offset,
                              viewport: MediaQuery.sizeOf(context).height,
                              top: render is RenderBox && render.hasSize
                                  ? render.localToGlobal(Offset.zero).dy
                                  : 0,
                            ),
                          ),
                        ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _SkeletonPainter extends CustomPainter {
  _SkeletonPainter({
    required this.layout,
    required this.spacing,
    required this.measures,
    required this.base,
    required this.paper,
    required this.rule,
    required this.light,
    required this.radius,
    required this.elapsed,
    required this.moving,
    required this.offset,
    required this.viewport,
    required this.top,
  });
  final SkeletonLayout layout;
  final QuantlaySpacing spacing;
  final _Measures? measures;

  /// The blocks' tint, a card's paper beneath them where the page draws a
  /// card, the rule a page's marks are drawn in (the week's rail), and the
  /// sweep's peak.
  final Color base, paper, rule, light;
  final double radius, elapsed, viewport, top, offset;
  final int moving;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final inset = math.min(spacing.cardPadding.left, w * .05);
    final inner = w - inset * 2;
    final shapes = <(Rect, double, bool)>[];
    final cards = <RRect>[], marks = <RRect>[];
    void block(
      double x,
      double y,
      double width,
      double height, {
      double? r,
      bool prominent = false,
    }) {
      if (width <= 0 || height <= 0) return;
      shapes.add((Rect.fromLTWH(x, y, width, height), r ?? radius, prominent));
    }

    void line(double x, double y, double width, {double height = 10}) =>
        block(x, y, width, height, r: 3);

    /// A card of the page's, on its paper, under the blocks drawn on it.
    void card(double x, double y, double width, double height) {
      if (width <= 0 || height <= 0) return;
      cards.add(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, width, height),
          const Radius.circular(QuantlaySurfaces.cardRadius),
        ),
      );
    }

    /// A mark of the page's own drawing (the week's rail, its ticks, its
    /// lines and nodes), in its rule: still, never a block.
    void mark(double x, double y, double width, double height, {double r = 0}) {
      if (width <= 0 || height <= 0) return;
      marks.add(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, width, height),
          Radius.circular(r),
        ),
      );
    }

    /// A line of words in a line [height] tall from [y]: a bar three fifths
    /// of it, centred on it, as [LoadingLine] draws one.
    void words(double x, double y, double height, double width) =>
        line(x, y + height * .2, width, height: height * .6);

    /// Words [times] their line [height] long, as long as the words they
    /// stand for run, never past most of the surface: the same on a phone
    /// and across a desktop's column.
    double run(double height, double times) =>
        math.min(height * times, w * .62);

    /// A round mark (a crest, a node, the ⓘ) of radius [r] at [c].
    void dot(Offset c, double r) =>
        block(c.dx - r, c.dy - r, r * 2, r * 2, r: r);

    /// One game's row as the week draws it: its card, the two crests and
    /// codes, the bar split between the teams, and the two numbers with the
    /// words between them. The row's own measures: 14 in at its start and 34
    /// at its end (the chevron's), 12 above and below, its 30 crests with 8
    /// to their codes, and 9 between its lines; a code, a number and the
    /// words between them about as wide as their own. Its height.
    double weekRow(double x, double y, double width, _Measures m) {
      const crest = 30.0, pad = 12.0, between = 9.0;
      final numbers = math.max(m.data, m.caption);
      final height = pad + crest + between + m.rowBar + between + numbers + pad;
      card(x, y, width, height);
      final left = x + 14, right = x + width - 34, face = right - left;
      final code = m.label * 2, number = m.data * 1.2;
      final teams = y + pad + crest / 2;
      dot(Offset(left + crest / 2, teams), crest / 2);
      words(left + crest + 8, teams - m.label / 2, m.label, code);
      dot(Offset(right - crest / 2, teams), crest / 2);
      words(right - crest - 8 - code, teams - m.label / 2, m.label, code);
      final bar = y + pad + crest + between;
      block(left, bar, face, m.rowBar, r: m.rowBar / 2);
      final under = bar + m.rowBar + between;
      final middle = math.min(face * .44, m.caption * 7);
      words(left, under, numbers, number);
      words(left + (face - middle) / 2, under, numbers, middle);
      words(right - number, under, numbers, number);
      return height;
    }

    switch (layout) {
      case SkeletonLayout.scene:
        block(0, 0, w, h, prominent: true);
        break;
      case SkeletonLayout.chart:
        line(inset, inset, inner * .28);
        block(inset, 42, inner, math.max(20, h - 70), prominent: true);
        line(inset, h - 18, inner * .6);
        break;
      case SkeletonLayout.prose:
        line(inset, inset, inner * .22, height: 12);
        block(inset, inset + 26, inner * .92, 26, r: 5);
        block(inset, inset + 58, inner * .58, 26, r: 5);
        final para = inset + 100;
        line(inset, para, inner);
        line(inset, para + 18, inner * .96);
        line(inset, para + 36, inner * .62);
        final figureTop = para + 68;
        block(
          inset,
          figureTop,
          inner,
          math.max(24, h - figureTop - inset),
          prominent: true,
        );
        break;
      case SkeletonLayout.curve:
        block(inset, inset, inner * .86, 22, r: 5);
        block(inset, inset + 28, inner * .5, 22, r: 5);
        line(inset, inset + 62, inner * .4, height: 8);
        final curveTop = inset + 84,
            curveHeight = math.max(80.0, math.min(300.0, h * .42));
        block(inset, curveTop, inner, curveHeight, prominent: true);
        line(
          w / 2 - inner * .15,
          curveTop + curveHeight + 8,
          inner * .3,
          height: 8,
        );
        // Set apart by space, as the page is: no rule.
        final number = curveTop + curveHeight + 46;
        line(inset, number, inner * .36, height: 8);
        block(inset, number + 14, 72, 40, r: 5);
        line(inset + 84, number + 34, inner * .3);
        line(inset, number + 66, inner, height: 8);
        line(inset, number + 84, inner * .9);
        line(inset, number + 100, inner * .6);
        final actions = h - inset - 44;
        if (actions > number + 120) {
          block(inset, actions, inner * .48, 44, r: 22);
          block(inset + inner * .52, actions, inner * .48, 44, r: 22);
        }
        break;
      case SkeletonLayout.weekField:
        final m = measures!;
        // The field's places are the screen's; the surface stands in the
        // page's column, a margin in from it.
        const rail = WeekField.rail - QCompact.margin,
            indent = WeekField.indent - QCompact.margin;
        final field = w - indent;
        // The page header ([QCompactPageHeader]): the kicker half the
        // header's gap below the top, 4 to the title's row with the ⓘ's
        // target at its end, the line of what the week holds under it.
        var y = QCompact.headerGap / 2;
        words(0, y, m.kicker, run(m.kicker, 10));
        y += m.kicker + 4;
        final row = math.max(QCompact.touch, m.title);
        words(0, y + (row - m.title) / 2, m.title, run(m.title, 2.4));
        dot(
          Offset(w - QCompact.touch / 2, y + row / 2),
          QuantlayInfoTokens.iconSize / 2,
        );
        y += row;
        words(0, y, m.caption, run(m.caption, 6));
        y =
            math.max(QCompact.header, y + m.caption) +
            spacing.vertical(QSpace.roomy);
        // The kickoffs as a week runs: a day opening on one game, a day
        // opening on two, then a kickoff of two more; again to the foot.
        // Each is [WeekField]'s: 8 above each game, 20 under the last, the
        // hash marks 9 apart from 18 under its line.
        const kickoffs = [(true, 1), (true, 2), (false, 2)];
        double? from;
        for (var i = 0; y < h; i++) {
          final (opens, games) = kickoffs[i % kickoffs.length];
          if (opens) {
            // The day's name and date along its heading's foot, and its
            // longer tick on the rail.
            final day = run(m.day, 3);
            words(indent, y + WeekField.day - m.day, m.day, day);
            words(
              indent + day + 8,
              y + WeekField.day - m.caption - 3,
              m.caption,
              run(m.caption, 2.4),
            );
            mark(rail - 6, y + WeekField.day / 2 + 6 - .75, 12, 1.5);
            y += WeekField.day;
          }
          // The kickoff's time and its count; its node on the rail and its
          // line out across the page.
          final heading = y + (WeekField.heading - m.label) / 2,
              time = run(m.label, 2.6);
          words(indent, heading, m.label, time);
          words(
            indent + time + 6,
            heading + (m.label - m.caption) / 2,
            m.caption,
            run(m.caption, 2.2),
          );
          final node = y + WeekField.heading - 2;
          from ??= node;
          mark(rail, node - .5, (w - rail) * .6, 1);
          mark(rail - 3.5, node - 3.5, 7, 7, r: 3.5);
          y += WeekField.heading;
          for (var g = 0; g < games; g++) {
            y += 8;
            y += weekRow(indent, y, field, m);
          }
          y += 20;
          for (var t = node + 18; t < math.min(y, h) - 6; t += 9) {
            mark(rail - 3, t, 6, 1);
          }
        }
        // The rail, from the week's first node down.
        if (from case final from?) mark(rail - .5, from, 1, h - from);
        break;
      case SkeletonLayout.weekSlots:
        final m = measures!;
        // The kicker, the way to earlier weeks, on its target; the title in
        // the editorial face a hair under it.
        final control = math.max(32.0, m.kicker);
        words(0, (control - m.kicker) / 2, m.kicker, run(m.kicker, 10));
        var y = control + spacing.vertical(QSpace.hair);
        words(0, y, m.display, run(m.display, 2.3));
        y += m.display + spacing.vertical(QSpace.roomy);
        // Each kickoff: its time and its count across from it, then its
        // games' rows.
        const kickoffs = [1, 3, 2];
        for (var i = 0; y < h; i++) {
          final count = run(m.kicker, 2.6);
          words(0, y, m.kicker, run(m.kicker, 4.5));
          words(w - count, y, m.kicker, count);
          y += m.kicker;
          for (var g = 0; g < kickoffs[i % kickoffs.length]; g++) {
            y += spacing.vertical(QSpace.tight) + weekRow(0, y, w, m);
          }
          y += spacing.vertical(QSpace.roomy);
        }
        break;
      case SkeletonLayout.overview:
        final m = measures!;
        // The who-wins card ([HeroCardReading]'s measures): 16 in; 18 above
        // the kicker and the team's name, the number and its "in 100" at
        // their foot; 14 to the bar and 6 to its two sides; 14 to the likely
        // score's and the total's tiles, 8 apart; 16 to the strongest calls,
        // a touch target each; 10 at its foot.
        const x = 16.0;
        final across = w - x * 2;
        var y = 18.0;
        final named = m.kicker + 4 + m.finding;
        words(x, y, m.kicker, run(m.kicker, 4));
        words(x, y + m.kicker + 4, m.finding, run(m.finding, 3));
        final hundred = run(m.caption, 2.6), number = named * 1.3;
        block(
          x + across - hundred - 4 - number,
          y + named * .2,
          number,
          named * .8,
          r: 5,
          prominent: true,
        );
        words(x + across - hundred, y + named - m.caption, m.caption, hundred);
        y += named + 14;
        block(x, y, across, m.pill, r: m.pill / 2, prominent: true);
        y += m.pill + 6;
        final side = run(m.data, 3.6);
        words(x, y, m.data, side);
        words(x + across - side, y, m.data, side);
        y += m.data + 14;
        final tile = 10 + m.kicker + 2 + m.score + 10, half = (across - 8) / 2;
        block(x, y, half, tile, r: QuantlaySurfaces.tileRadius);
        block(x + half + 8, y, half, tile, r: QuantlaySurfaces.tileRadius);
        y += tile + 16;
        words(x, y, m.kicker, run(m.kicker, 6));
        y += m.kicker + 4;
        for (var i = 0; i < 3; i++) {
          // The call's words, and its lean as a chip at the end, its words
          // and their room.
          final mid = y + QCompact.touch / 2, chip = m.label * 1.6;
          final lean = run(m.label, 6.5);
          words(
            x,
            mid - m.body / 2,
            m.body,
            math.min(run(m.body, 7.5 - i), across - lean - 16),
          );
          block(x + across - lean, mid - chip / 2, lean, chip, r: chip / 4);
          y += QCompact.touch;
        }
        y += 6 + 10;
        card(0, 0, w, y);
        // The first section: its heading and its note across from it, then
        // its card of rows, each a name, a meter and the side it leans to.
        y += spacing.vertical(QSpace.roomy);
        final note = run(m.caption, 4.5);
        words(0, y, m.label, run(m.label, 7));
        words(w - note, y, m.caption, note);
        y += math.max(m.label, m.caption) + spacing.vertical(QSpace.snug);
        final section = y;
        y += inset;
        do {
          final mid = y + QCompact.sectionRow / 2;
          final side = run(m.data, 1.4), said = run(m.caption, 2.2);
          words(inset, mid - m.body / 2, m.body, run(m.body, 5));
          block(w * .4, mid - m.pill / 2, w * .24, m.pill, r: m.pill / 2);
          words(w - inset - side, mid - m.data, m.data, side);
          words(w - inset - said, mid, m.caption, said);
          y += QCompact.sectionRow;
        } while (y + QCompact.sectionRow + inset <= h);
        card(0, section, w, y + inset - section);
        break;
      case SkeletonLayout.rows:
        line(inset, inset, inner * .3, height: 16);
        for (var i = 0; i < ((h - 50) / 44).floor(); i++) {
          block(inset, 50 + i * 44, inner, 32, r: 8);
        }
      case SkeletonLayout.lines:
        line(inset, inset, inner * .24, height: 8);
        var y = inset + 24;
        for (var i = 0; y + 10 <= h - inset; i++, y += 20) {
          line(inset, y, inner * (i % 3 == 2 ? .62 : .94));
        }
    }
    final sheet = Paint()..color = paper;
    for (final c in cards) {
      canvas.drawRRect(c, sheet);
    }
    final ruled = Paint()..color = rule;
    for (final m in marks) {
      canvas.drawRRect(m, ruled);
    }
    var animated = 0;
    for (final (rect, r, prominent) in shapes) {
      final paint = Paint()..color = base;
      if (prominent &&
          animated < moving &&
          top + rect.bottom > 0 &&
          top + rect.top < viewport) {
        final sweep = QuantlayLoading.sweep.inMilliseconds;
        final cycle = QuantlayLoading.cycle.inMilliseconds;
        // Adjacent blocks start a stagger apart, within and across surfaces.
        final local =
            elapsed - offset - animated * QuantlayLoading.stagger.inMilliseconds;
        final phase = local % cycle;
        if (local >= 0 &&
            phase < sweep &&
            local < QuantlayLoading.sweeps * cycle) {
          final x = rect.left + (phase / sweep * 1.8 - .4) * rect.width;
          final band = rect.width * .45;
          // A true 100 degree sweep whatever the block's proportions: the
          // lean is set in pixels, not in the band's own unit square.
          final tilt = math.tan(QuantlayLoading.lean) * band / rect.height;
          paint.shader =
              LinearGradient(
                colors: [base, light, base],
                stops: const [0, .5, 1],
                begin: Alignment(-1, -tilt),
                end: Alignment(1, tilt),
              ).createShader(
                Rect.fromCenter(
                  center: Offset(x, rect.center.dy),
                  width: band,
                  height: rect.height,
                ),
              );
        }
        animated++;
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(r)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_SkeletonPainter old) =>
      old.elapsed != elapsed ||
      old.base != base ||
      old.paper != paper ||
      old.rule != rule ||
      old.light != light ||
      old.layout != layout ||
      old.measures != measures ||
      old.moving != moving ||
      old.offset != offset ||
      old.top != top;
}

/// The lines a page's skeleton stands for, each as tall as its type role
/// sets it at the reader's text size, so a bar is the height of the words
/// that replace it ([LoadingLine]'s rule); and the bars it draws, as thick
/// as the page's ([QuantlayBarTokens]).
@immutable
class _Measures {
  const _Measures({
    required this.kicker,
    required this.label,
    required this.caption,
    required this.body,
    required this.data,
    required this.score,
    required this.finding,
    required this.day,
    required this.title,
    required this.display,
    required this.pill,
    required this.rowBar,
  });

  /// The layouts drawn from a page's own lines.
  static const drawn = {
    SkeletonLayout.weekField,
    SkeletonLayout.weekSlots,
    SkeletonLayout.overview,
  };

  factory _Measures.of(BuildContext context) {
    final type = context.qlType, ambient = DefaultTextStyle.of(context).style;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    double line(TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: ' ', style: ambient.merge(style)),
        textDirection: direction,
        textScaler: scaler,
      )..layout();
      final height = painter.height;
      painter.dispose();
      return height;
    }

    final bars = QuantlayBarTokens.of(context);
    return _Measures(
      kicker: line(type.kicker),
      label: line(type.label),
      caption: line(type.caption),
      body: line(type.body),
      data: line(type.data),
      score: line(type.score),
      finding: line(type.finding),
      day: line(type.titleLarge),
      title: line(type.compactTitle),
      display: line(type.displayMedium),
      pill: bars.pill,
      // The week's rows draw the thin bar 4 thicker.
      rowBar: bars.thin + 4,
    );
  }

  /// Lines: the kicker, a label, a caption, body text, a figure, a score,
  /// a finding (the who-wins team), a day's name, the phone's page title,
  /// and the wider page's.
  final double kicker, label, caption, body, data, score, finding, day;
  final double title, display;

  /// Bars: who wins and the edge meters, and a week row's.
  final double pill, rowBar;
}

/// The block's arrival, as `QArrivalGate` provides it: ready once the block
/// is shown and its fade has completed, so heavy first draws can wait for it.
class LoadingArrival extends InheritedWidget {
  const LoadingArrival({super.key, required this.ready, required super.child});
  final bool ready;
  static bool readyOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LoadingArrival>()?.ready ??
      true;
  @override
  bool updateShouldNotify(LoadingArrival old) => ready != old.ready;
}

/// One line of text that has not arrived: a still tint bar at the line's own
/// height, so the words land without moving anything around them. A line
/// never shimmers; the block it belongs to owns the wait and its failure.
class LoadingLine extends StatelessWidget {
  const LoadingLine({
    super.key,
    required this.label,
    this.style,
    this.widthFactor = .6,
  });

  /// What is on its way, for assistive technology.
  final String label;
  final TextStyle? style;

  /// The bar's share of the width available to it.
  final double widthFactor;

  @override
  Widget build(BuildContext context) {
    final resolved = DefaultTextStyle.of(context).style.merge(style);
    final measure = TextPainter(
      text: TextSpan(text: ' ', style: resolved),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final line = measure.height;
    measure.dispose();
    return Semantics(
      label: 'Loading $label',
      // No LayoutBuilder, so the line is safe inside intrinsic layouts: it
      // takes the width it is given, or a short bar when none is given.
      child: LimitedBox(
        maxWidth: 160 / widthFactor,
        child: SizedBox(
          width: double.infinity,
          height: line,
          child: CustomPaint(
            painter: _LinePainter(
              color: QuantlayRegisterTheme.of(context).tile,
              widthFactor: widthFactor,
              rtl: Directionality.of(context) == TextDirection.rtl,
            ),
          ),
        ),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  const _LinePainter({
    required this.color,
    required this.widthFactor,
    required this.rtl,
  });
  final Color color;
  final double widthFactor;
  final bool rtl;
  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width * widthFactor, height = size.height * .6;
    final left = rtl ? size.width - width : 0.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(left, (size.height - height) / 2, width, height),
        const Radius.circular(3),
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.color != color ||
      old.widthFactor != widthFactor ||
      old.rtl != rtl;
}
