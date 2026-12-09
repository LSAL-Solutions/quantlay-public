import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable, listEquals;
import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart' show QCompact, QCompactCollapsedTitle;
import '../../theme.dart';
import '../../widgets/quantlay_carousel.dart' show QLivePip;
import '../../widgets/scene_sky.dart' show SceneBand;
import '../homepage/slate_schedule.dart';

/// Where a kickoff stands in its week.
enum FieldPhase { upcoming, next, live, over }

/// One kickoff of the week on its timeline: when it is, the games it holds
/// ([rows], already built), whether rain or snow falls in any of them
/// ([wet], [snow]), and whether they are all over or one is in play.
@immutable
class WeekFieldSlot {
  const WeekFieldSlot({
    required this.kickoff,
    required this.games,
    this.rows = const [],
    this.wet = false,
    this.snow = false,
    this.over = false,
    this.live = false,
  });
  final DateTime kickoff;
  final int games;
  final List<Widget> rows;
  final bool wet, snow, over, live;

  /// "Sun 1:00 PM".
  String get label => SlateSchedule.slotLabel(kickoff);

  /// "1:00 PM".
  String get time => SlateSchedule.timeLabel(SlateSchedule.local(kickoff));

  /// "Sunday", and "Oct 25": the day as its heading names it.
  String get dayName => _dayNames[SlateSchedule.local(kickoff).weekday - 1];
  String get date {
    final at = SlateSchedule.local(kickoff);
    return '${_months[at.month - 1]} ${at.day}';
  }

  static const _dayNames = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
}

/// The week as a timeline down the page (owner 2026-10-21: "a light bleed of
/// the lines themselves, not a whole field … the timeline thing you had …
/// think Apple minimal"): one hairline rail, with a field's hash marks
/// ticking faintly down it. Each day opens with its name and date; each
/// kickoff is a node on the rail, its time and its games over its line, and
/// the line bleeds out from the node across the page and fades, as a yard
/// line's light would; the games it holds hang under it. The kickoff the week is at glows a little along
/// its line; one in play has the live pip beside it; one that is over goes
/// quiet.
class WeekField extends StatefulWidget {
  const WeekField({super.key, required this.slots, this.position});
  final List<WeekFieldSlot> slots;

  /// Where the reader is in the week as the page scrolls, kept here for the
  /// band the week pins ([WeekRuler]): a kickoff's index, part way to the
  /// next, read where the pinned bar's foot crosses the rail.
  final ValueNotifier<double>? position;

  /// The rail's distance from the screen's edge, and where the headings and
  /// the games start, to the right of it.
  static const rail = QCompact.margin + 10, indent = rail + 18;

  /// Where the rail runs, where the headings and the games start and how far
  /// they keep from the right: on a phone, from the screen's edges (the field
  /// bleeds edge to edge); wider, within the page's column.
  static ({double rail, double indent, double right}) geometry(
    BuildContext context,
  ) => QCompact.of(context)
      ? (rail: rail, indent: indent, right: QCompact.margin)
      : (rail: wideRail, indent: wideRail + 30, right: 0);
  static const wideRail = 6.0;

  /// A kickoff's games: one under another on a phone; wider, side by side, as
  /// many as fit a card of at least [card] (owner 2026-10-22: the desktop
  /// "needs a better layout"), so the week reads across the page rather than
  /// a row stretched across it.
  static Widget games(BuildContext context, List<Widget> rows) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final gap = context.qlSpacing.horizontal(QSpace.base);
    if (QCompact.of(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final row in rows)
            Padding(padding: const EdgeInsets.only(top: 8), child: row),
        ],
      );
    }
    return Padding(
      padding: EdgeInsets.only(top: gap * .75),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final columns = ((width + gap) / (card + gap)).floor().clamp(1, 3);
          final each = (width - gap * (columns - 1)) / columns;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final row in rows) SizedBox(width: each, child: row),
            ],
          );
        },
      ),
    );
  }

  static const card = 340.0;

  /// A day's heading, and a kickoff's, whose line runs along its foot.
  static const day = 44.0, heading = 32.0;

  /// The kickoff the week is at: the one in play, else the next.
  static int now(List<WeekFieldSlot> slots) {
    final live = slots.indexWhere((s) => s.live);
    return live >= 0 ? live : slots.indexWhere((s) => !s.over);
  }

  /// Where each kickoff stands in its week.
  static List<FieldPhase> phasesOf(List<WeekFieldSlot> slots) {
    final at = now(slots);
    return [
      for (final (i, s) in slots.indexed)
        s.live
            ? FieldPhase.live
            : s.over
            ? FieldPhase.over
            : i == at
            ? FieldPhase.next
            : FieldPhase.upcoming,
    ];
  }

  /// Whether a kickoff is its day's first: the day opens above it.
  static bool opens(List<WeekFieldSlot> slots, int i) =>
      i == 0 ||
      SlateSchedule.local(slots[i].kickoff).day !=
          SlateSchedule.local(slots[i - 1].kickoff).day;

  /// The band the week pins once its head has scrolled away, in the iOS app
  /// (owner 2026-10-21: "match the energy not the design" of the game
  /// page's; "as it scrolls the side notches it should move the top pinned
  /// header … center that timeline in the header"): the brand's deep field
  /// in the dark theme's colours whatever the page's, as a game's fields
  /// read dark on either; the week's ruler through its middle ([WeekRuler]),
  /// sliding under its centre as the page scrolls ([at]); and the week's
  /// short name ([title]: "Week 7", its glow says whether it plays).
  static SceneBand band(
    List<WeekFieldSlot> slots, {
    ValueListenable<double>? at,
    String? title,
  }) {
    final phases = phasesOf(slots);
    return SceneBand(
      title: title,
      says: [
        for (final (i, s) in slots.indexed) '${s.label} ${phases[i].name}',
      ].join('|'),
      field: QuantlayColors.dark.primaryContainer,
      line: WeekRuler(
        phases: phases,
        days: [for (var i = 0; i < slots.length; i++) opens(slots, i)],
        labels: [for (final s in slots) s.label.toUpperCase()],
        at: at,
      ),
    );
  }

  @override
  State<WeekField> createState() => _WeekFieldState();
}

class _WeekFieldState extends State<WeekField> {
  ScrollPosition? scroll;
  List<GlobalKey> anchors = [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = Scrollable.maybeOf(context)?.position;
    if (next == scroll) return;
    scroll?.removeListener(measure);
    scroll = next?..addListener(measure);
  }

  @override
  void dispose() {
    scroll?.removeListener(measure);
    super.dispose();
  }

  /// Where the pinned bar's foot crosses the rail: between which kickoffs'
  /// lines, and how far from one to the next.
  void measure() {
    final position = widget.position;
    if (position == null || !mounted) return;
    final viewport = Scrollable.maybeOf(context)?.context.findRenderObject();
    if (viewport is! RenderBox || !viewport.hasSize) return;
    final foot =
        viewport.localToGlobal(Offset.zero).dy + QCompactCollapsedTitle.height;
    final slots = widget.slots;
    final lines = <double>[];
    for (final (i, anchor) in anchors.indexed) {
      final box = anchor.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) return;
      final line =
          (WeekField.opens(slots, i) ? WeekField.day : 0) + WeekField.heading;
      lines.add(box.localToGlobal(Offset(0, line)).dy);
    }
    if (lines.isEmpty) return;
    final reach = foot + ahead(foot, lines.last, viewport.size.height);
    var at = 0.0;
    if (reach >= lines.last) {
      at = lines.length - 1.0;
    } else if (reach > lines.first) {
      final i = lines.lastIndexWhere((y) => y <= reach);
      at = i + (reach - lines[i]) / (lines[i + 1] - lines[i]);
    }
    if ((position.value - at).abs() > .001) position.value = at;
  }

  /// How far below the bar's foot the place is read. Nothing, while the page
  /// can scroll its last kickoff's line up to the bar; when the page ends
  /// first (owner 2026-10-22: the runner "never reaches the 8 o'clock game on
  /// Monday … stops at 4:25"), the reading runs ahead of the page over the last
  /// [stretch] of the scroll, so the last kickoff is reached as the page ends.
  double ahead(double foot, double last, double viewport) {
    final scroll = this.scroll;
    if (scroll == null || !scroll.hasContentDimensions) return 0;
    final now = scroll.pixels, end = scroll.maxScrollExtent;
    // Where the last kickoff's line will be, below the foot, once the page
    // has scrolled to its end.
    final short = last - (end - now) - foot;
    if (short <= 0) return 0;
    final from = math.max(0.0, end - viewport * stretch);
    if (now <= from || end <= from) return 0;
    return short * ((now - from) / (end - from)).clamp(0.0, 1.0);
  }

  static const stretch = .75;

  @override
  Widget build(BuildContext context) {
    final slots = widget.slots;
    if (anchors.length != slots.length) {
      anchors = [for (var i = 0; i < slots.length; i++) GlobalKey()];
    }
    if (widget.position != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => measure());
    }
    final phases = WeekField.phasesOf(slots);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, slot) in slots.indexed)
          KeyedSubtree(
            key: anchors[i],
            child: _Section(
              key: ValueKey('week-field-$i'),
              slot: slot,
              phase: phases[i],
              opens: WeekField.opens(slots, i),
              first: i == 0,
              last: i == slots.length - 1,
            ),
          ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    super.key,
    required this.slot,
    required this.phase,
    required this.opens,
    required this.first,
    required this.last,
  });
  final WeekFieldSlot slot;
  final FieldPhase phase;

  /// The first kickoff of a day: the day's heading is above its line.
  final bool opens, first, last;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final scheme = context.qlScheme;
    final quiet = scheme.onSurfaceVariant;
    final ink = QuantlayReadingColors.of(context);
    final over = phase == FieldPhase.over;
    final top = opens ? WeekField.day : 0.0;
    final at = WeekField.geometry(context);
    // The light the kickoff the week is at gives off: the brand's own, or the
    // live red for one in play.
    final light = switch (phase) {
      FieldPhase.live => ink.under,
      FieldPhase.next => scheme.primary,
      _ => null,
    };
    final games = '${slot.games} ${slot.games == 1 ? 'game' : 'games'}';
    final state = switch (phase) {
      FieldPhase.live => 'Live',
      FieldPhase.next => 'Next',
      _ => null,
    };
    return Semantics(
      container: true,
      label: [
        slot.label,
        games,
        ?state?.toLowerCase(),
        if (slot.wet) slot.snow ? 'snow in a game' : 'rain in a game',
      ].join(', '),
      child: Stack(
        children: [
          // The rail, its hash marks and the kickoff's node.
          Positioned.fill(
            child: ExcludeSemantics(
              child: CustomPaint(
                painter: _RailPainter(
                  x: at.rail,
                  ink: scheme.onSurface,
                  light: light,
                  phase: phase,
                  line: top + WeekField.heading - 2,
                  day: opens ? WeekField.day / 2 + 6 : null,
                  first: first,
                  last: last,
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              at.indent,
              0,
              at.right,
              last ? 8 : 20,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Where a day opens, its name and its date.
                if (opens)
                  SizedBox(
                    height: WeekField.day,
                    child: ExcludeSemantics(
                      child: Align(
                        alignment: Alignment.bottomLeft,
                        // The name gives way before it would overflow (a
                        // narrow phone, a larger text size).
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            spacing: 8,
                            children: [
                              Text(slot.dayName, style: type.titleLarge),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 3),
                                child: Text(
                                  slot.date,
                                  style: type.caption.copyWith(color: quiet),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                SizedBox(
                  height: WeekField.heading,
                  child: ExcludeSemantics(
                    child: Row(
                      spacing: 8,
                      children: [
                        // The time and its games take the row, giving way
                        // before it would overflow (a narrow phone, a larger
                        // text size); the kickoff's word keeps the right edge.
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              spacing: 6,
                              children: [
                                Text(
                                  slot.time,
                                  style: type.label.copyWith(
                                    color: over ? quiet : scheme.onSurface,
                                  ),
                                ),
                                Text(
                                  games,
                                  style: type.caption.copyWith(color: quiet),
                                ),
                                if (slot.wet)
                                  Icon(
                                    slot.snow
                                        ? Icons.ac_unit
                                        : Icons.umbrella_outlined,
                                    size: 14,
                                    color: quiet,
                                  ),
                              ],
                            ),
                          ),
                        ),
                        if (state != null)
                          Row(
                            spacing: 6,
                            children: [
                              if (phase == FieldPhase.live)
                                const QLivePip(size: 6),
                              Text(
                                state.toUpperCase(),
                                style: type.kicker.copyWith(color: light),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
                WeekField.games(context, slot.rows),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The rail down a kickoff's stretch: a hairline, a field's hash marks
/// ticking faintly down it, a longer tick where a day opens, the kickoff's
/// line bleeding out from the rail across the page, and its node: filled for
/// one to come, hollow once it is over, glowing for the one the week is at.
class _RailPainter extends CustomPainter {
  const _RailPainter({
    required this.x,
    required this.ink,
    required this.light,
    required this.phase,
    required this.line,
    required this.day,
    required this.first,
    required this.last,
  });
  /// Where the rail runs, from the field's left.
  final double x;
  final Color ink;
  final Color? light;
  final FieldPhase phase;

  /// The kickoff's line, under its heading, and where its day's tick is
  /// (none where no day opens).
  final double line;
  final double? day;
  final bool first, last;

  static const _every = 9.0;

  @override
  void paint(Canvas canvas, Size size) {
    final over = phase == FieldPhase.over;
    // The rail starts at the week's first node and runs out under its last.
    final from = first ? line : 0.0;
    final to = last ? size.height - 12 : size.height;
    final rail = Rect.fromLTRB(x - .5, from, x + .5, to);
    canvas.drawRect(
      rail,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            ink.withValues(alpha: .16),
            ink.withValues(alpha: last ? 0 : .16),
          ],
        ).createShader(rail),
    );
    // Hash marks down the rail, below the kickoff's line.
    final hash = Paint()
      ..color = ink.withValues(alpha: .1)
      ..strokeWidth = 1;
    for (var y = line + 18; y < to - 6; y += _every) {
      canvas.drawLine(Offset(x - 3, y), Offset(x + 3, y), hash);
    }
    // A day opens with a longer tick, a goal line.
    if (day case final d?) {
      canvas.drawLine(
        Offset(x - 6, d),
        Offset(x + 6, d),
        Paint()
          ..color = ink.withValues(alpha: .4)
          ..strokeWidth = 1.5,
      );
    }
    // The kickoff's line, from its node out across the page, fading as it
    // goes: a yard line's light, not the whole field.
    final run = Rect.fromLTRB(x, line - .5, size.width, line + .5);
    final colour = light ?? ink;
    final strength = light != null
        ? .6
        : over
        ? .1
        : .24;
    canvas.drawRect(
      run,
      Paint()
        ..shader = LinearGradient(
          colors: [
            colour.withValues(alpha: strength),
            colour.withValues(alpha: strength * .35),
            colour.withValues(alpha: 0),
          ],
          stops: const [0, .45, 1],
        ).createShader(run),
    );
    // The kickoff the week is at bleeds a little light along its line.
    if (light case final l?) {
      final glow = Rect.fromLTRB(x, line - 3, size.width * .7, line + 3);
      canvas.drawRect(
        glow,
        Paint()
          ..shader = LinearGradient(
            colors: [l.withValues(alpha: .22), l.withValues(alpha: 0)],
          ).createShader(glow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
    }
    // The kickoff's node.
    final node = Offset(x, line);
    if (light case final l?) {
      canvas
        ..drawCircle(
          node,
          9,
          Paint()
            ..color = l.withValues(alpha: .28)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
        )
        ..drawCircle(node, 4, Paint()..color = l);
    } else if (over) {
      canvas.drawCircle(
        node,
        3.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = ink.withValues(alpha: .3),
      );
    } else {
      canvas.drawCircle(node, 3.5, Paint()..color = ink.withValues(alpha: .7));
    }
  }

  @override
  bool shouldRepaint(_RailPainter old) =>
      old.x != x ||
      old.ink != ink ||
      old.light != light ||
      old.phase != phase ||
      old.line != line ||
      old.day != day ||
      old.first != first ||
      old.last != last;
}

/// The week's ruler, through the middle of the band the week pins once its
/// head has scrolled away ([WeekField.band]; owner 2026-10-21: "as it
/// scrolls the side notches it should move the top pinned header … center
/// that timeline in the header"; "the top nav should show the time slot and
/// lets animate a little football figure with the ball running as they
/// scroll"). The rail turned on its side: its kickoffs a step apart with the
/// field's notches between them and a longer one where a day opens, the
/// stretch already played lit up to the kickoff the week is at, which
/// glows. The reader's place ([at]) holds the middle, where a little ball
/// carrier stands on the line: the ruler slides beneath him as the page
/// scrolls and his legs run with it, the way the reader goes; under him the
/// kickoff he is at ([labels]). The kickoffs swell a little as they reach
/// him, and the ruler fades out at either end. He stands still for anyone
/// who asked for less motion.
class WeekRuler extends StatefulWidget {
  const WeekRuler({
    super.key,
    required this.phases,
    required this.days,
    this.labels = const [],
    this.at,
  });
  final List<FieldPhase> phases;

  /// Which kickoffs open their day.
  final List<bool> days;

  /// Each kickoff's name, "SUN 1:00 PM".
  final List<String> labels;

  /// Where the reader is, in kickoffs; without it, the kickoff the week is
  /// at holds the middle.
  final ValueListenable<double>? at;

  /// The step from one kickoff to the next.
  static const step = 34.0;

  /// The light of the kickoff the week is at: the brand's own, or the live
  /// red for one in play.
  static Color lightOf(ColorScheme scheme, {required bool live}) =>
      live ? QuantlayReadingColors.fromScheme(scheme).under : scheme.primary;

  @override
  State<WeekRuler> createState() => _WeekRulerState();
}

class _WeekRulerState extends State<WeekRuler> {
  /// The way the reader last went: 1 down the week, -1 back up it.
  final facing = ValueNotifier<double>(1);
  double? last;

  void moved() {
    final at = widget.at?.value;
    if (at == null) return;
    final was = last;
    last = at;
    if (was == null || (at - was).abs() < .0005) return;
    facing.value = at > was ? 1 : -1;
  }

  @override
  void initState() {
    super.initState();
    widget.at?.addListener(moved);
  }

  @override
  void didUpdateWidget(WeekRuler old) {
    super.didUpdateWidget(old);
    if (old.at != widget.at) {
      old.at?.removeListener(moved);
      widget.at?.addListener(moved);
    }
  }

  @override
  void dispose() {
    widget.at?.removeListener(moved);
    facing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme;
    final phases = widget.phases;
    return CustomPaint(
      key: const ValueKey('week-ruler'),
      painter: _RulerPainter(
        phases: phases,
        days: widget.days,
        labels: widget.labels,
        at: widget.at,
        facing: facing,
        runs: !MediaQuery.disableAnimationsOf(context),
        ink: scheme.onSurface,
        light: WeekRuler.lightOf(
          scheme,
          live: phases.contains(FieldPhase.live),
        ),
        ball: QuantlayLiveFieldTokens.of(context).ball,
        label: context.qlType.kicker.copyWith(color: scheme.onSurface),
      ),
    );
  }
}

class _RulerPainter extends CustomPainter {
  _RulerPainter({
    required this.phases,
    required this.days,
    required this.labels,
    required this.at,
    required this.facing,
    required this.runs,
    required this.ink,
    required this.light,
    required this.ball,
    required this.label,
  }) : super(repaint: Listenable.merge([?at, facing]));
  final List<FieldPhase> phases;
  final List<bool> days;
  final List<String> labels;
  final ValueListenable<double>? at;
  final ValueListenable<double> facing;
  final bool runs;
  final Color ink, light, ball;
  final TextStyle label;

  /// How high the line runs: low enough that the runner stands on it with
  /// room over him, the kickoff's name under it.
  static const _line = .45;

  @override
  void paint(Canvas canvas, Size size) {
    final n = phases.length;
    if (n == 0) return;
    final now = phases.indexWhere(
      (p) => p == FieldPhase.live || p == FieldPhase.next,
    );
    final played = phases.every((p) => p == FieldPhase.over);
    final place = (at?.value ?? (now < 0 ? n - 1.0 : now.toDouble())).clamp(
      0.0,
      n - 1.0,
    );
    final middle = size.width / 2, y = size.height * _line;
    double x(double i) => middle + (i - place) * WeekRuler.step;
    final whole = Offset.zero & size;
    canvas
      ..save()
      ..clipRect(whole)
      ..saveLayer(whole, Paint());
    // The hairline, first kickoff to last.
    canvas.drawLine(
      Offset(x(0), y),
      Offset(x(n - 1.0), y),
      Paint()
        ..color = ink.withValues(alpha: .28)
        ..strokeWidth = 1,
    );
    // The notches between kickoffs, and a longer one where a day opens.
    final notch = Paint()
      ..color = ink.withValues(alpha: .22)
      ..strokeWidth = 1;
    for (var i = 0; i < n - 1; i++) {
      for (var k = 1; k < 4; k++) {
        final at = x(i + k / 4);
        canvas.drawLine(Offset(at, y - 2.5), Offset(at, y + 2.5), notch);
      }
    }
    final day = Paint()
      ..color = ink.withValues(alpha: .45)
      ..strokeWidth = 1.2;
    for (var i = 1; i < n; i++) {
      if (i >= days.length || !days[i]) continue;
      final at = x(i - .5);
      canvas.drawLine(Offset(at, y - 6), Offset(at, y + 6), day);
    }
    // The stretch the week has played, lit up to where it is (the whole of
    // it, quietly, once it is over).
    final end = now >= 0 ? now : (played ? n - 1 : 0);
    if (end > 0) {
      canvas.drawLine(
        Offset(x(0), y),
        Offset(x(end.toDouble()), y),
        Paint()
          ..color = now >= 0 ? light : ink.withValues(alpha: .5)
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round,
      );
    }
    // The kickoffs, swelling a little as they reach the runner.
    for (final (i, phase) in phases.indexed) {
      final c = Offset(x(i.toDouble()), y);
      final near = 1 + .35 * (1 - (i - place).abs()).clamp(0.0, 1.0);
      switch (phase) {
        case FieldPhase.live || FieldPhase.next:
          canvas
            ..drawCircle(
              c,
              9 * near,
              Paint()
                ..color = light.withValues(alpha: .45)
                ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
            )
            ..drawCircle(c, 3.75 * near, Paint()..color = light);
        case FieldPhase.over:
          canvas.drawCircle(
            c,
            2.5 * near,
            Paint()..color = played ? ink.withValues(alpha: .7) : light,
          );
        case FieldPhase.upcoming:
          canvas.drawCircle(
            c,
            2.25 * near,
            Paint()..color = ink.withValues(alpha: .5),
          );
      }
    }
    // It fades out at either end of its room.
    canvas
      ..drawRect(
        whole,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = LinearGradient(
            colors: [
              ink.withValues(alpha: 0),
              ink.withValues(alpha: 1),
              ink.withValues(alpha: 1),
              ink.withValues(alpha: 0),
            ],
            stops: const [0, .2, .8, 1],
          ).createShader(whole),
      )
      ..restore()
      ..restore();
    _runner(canvas, Offset(middle, y), place);
    // The kickoff he is at, under him: clear at a kickoff, dimmer between.
    final nearest = place.round().clamp(0, n - 1);
    if (nearest < labels.length) {
      final clear = 1 - (place - nearest).abs() * 1.2;
      final text = TextPainter(
        text: TextSpan(
          text: labels[nearest],
          style: label.copyWith(
            color: label.color?.withValues(alpha: clear.clamp(.35, 1.0)),
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: size.width);
      text.paint(
        canvas,
        Offset(middle - text.width / 2, y + 4),
      );
    }
  }

  /// The ball carrier, his feet on the line at [feet]: helmet, body leaning
  /// into the run, the ball tucked under his far arm, legs and free arm
  /// swinging with the reader's [place] (a stride and a half to a
  /// kickoff's step), facing the way the reader goes.
  void _runner(Canvas canvas, Offset feet, double place) {
    final stride = runs ? place * 2 * math.pi * 1.5 : 0.0;
    final lift = runs ? .8 * math.sin(stride).abs() : 0.0;
    final limb = Paint()
      ..color = ink
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas
      // His shadow on the line.
      ..drawOval(
        Rect.fromCenter(center: feet + const Offset(0, .5), width: 9, height: 2),
        Paint()..color = ink.withValues(alpha: .22),
      )
      ..save()
      ..translate(feet.dx, feet.dy - lift)
      ..scale(facing.value, 1);
    const hip = Offset(0, -7), shoulder = Offset(2, -12);
    Offset bend(Offset from, double angle, double length) =>
        from + Offset(math.sin(angle), math.cos(angle)) * length;
    // Each leg: the thigh swings, the knee folds as it swings back.
    for (final phase in [stride, stride + math.pi]) {
      final thigh = runs ? .75 * math.sin(phase) : (phase == stride ? .15 : -.15);
      final fold = runs ? .3 + .9 * math.max(0.0, -math.cos(phase)) : .2;
      final knee = bend(hip, thigh, 4);
      final foot = bend(knee, thigh - fold, 3.8);
      canvas.drawPath(
        Path()
          ..moveTo(hip.dx, hip.dy)
          ..lineTo(knee.dx, knee.dy)
          ..lineTo(foot.dx, foot.dy),
        limb,
      );
    }
    // The body, leaning into the run.
    canvas.drawLine(
      hip,
      shoulder,
      Paint()
        ..color = ink
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round,
    );
    // The free arm, swinging against the legs.
    final swing = runs ? -.8 * math.sin(stride) : .3;
    final elbow = bend(shoulder, math.pi - swing, 2.8);
    canvas.drawPath(
      Path()
        ..moveTo(shoulder.dx, shoulder.dy)
        ..lineTo(elbow.dx, elbow.dy)
        ..lineTo(elbow.dx + 1.6 * math.cos(swing), elbow.dy - 1.4),
      limb,
    );
    // The ball, tucked high against his chest, and the arm round it.
    canvas
      ..drawPath(
        Path()
          ..moveTo(shoulder.dx, shoulder.dy)
          ..lineTo(shoulder.dx + 1.4, shoulder.dy + 2.8)
          ..lineTo(shoulder.dx + 3.4, shoulder.dy + 1.4),
        limb,
      )
      ..save()
      ..translate(shoulder.dx + 3, shoulder.dy + 1.2)
      ..rotate(-.5)
      ..drawOval(
        Rect.fromCenter(center: Offset.zero, width: 4.2, height: 2.6),
        Paint()..color = ball,
      )
      ..restore();
    // The helmet, and the face mask's bar at its front.
    const head = Offset(3.4, -14.8);
    canvas
      ..drawCircle(head, 2.4, Paint()..color = ink)
      ..drawLine(
        head + const Offset(1.6, .2),
        head + const Offset(2.9, 1.3),
        Paint()
          ..color = ink
          ..strokeWidth = .9
          ..strokeCap = StrokeCap.round,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_RulerPainter old) =>
      !listEquals(old.phases, phases) ||
      !listEquals(old.days, days) ||
      !listEquals(old.labels, labels) ||
      old.at != at ||
      old.runs != runs ||
      old.ink != ink ||
      old.light != light ||
      old.ball != ball ||
      old.label != label;
}
