import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/visible_chart.dart';
import '../../layout/compact_layout.dart';
import '../../theme.dart';
import '../walkthrough/reading_guide.dart';
import '../calculations/forecast_columns.dart';
import '../live/live_game_read.dart';
import '../markets/market_population.dart';
import 'explorer_bundle.dart';
import 'explorer_controller.dart';
import 'margin_density.dart';
import 'path_draw.dart';
import 'recorded_path_population.dart';
import 'trajectory_spec.dart';
import 'trajectory_surface.dart';

/// A question whose answer lives along the game rather than at its final:
/// who leads at one of the fan's checkpoints. The density cannot answer it,
/// so its row carries the time mark and opens the fan.
@immutable
class TimeQuestion {
  const TimeQuestion(this.checkpoint, {required this.home});

  /// The fan's checkpoint: the end of the first quarter (0), the half (1),
  /// the end of the third quarter (2).
  final int checkpoint;
  final bool home;

  String get when => switch (checkpoint) {
    0 => 'after Q1',
    1 => 'at half',
    _ => 'after Q3',
  };
  String get station => switch (checkpoint) {
    0 => 'Q1',
    1 => 'Half',
    _ => 'Q3',
  };
  String get title => 'Leads $when';
  String label(GameIdentity b) =>
      '${home ? b.homeCode : b.awayCode} leads $when';
  bool leads(int margin) => home ? margin > 0 : margin < 0;
  bool meets(ExplorerPath p) => leads(p.margin[checkpoint]);

  static final _counts = Expando<Map<TimeQuestion, (int, int, int)>>(
    'TimeQuestion',
  );

  /// Over the complete population, never the display sample: the games that
  /// lead at the checkpoint, those of them still ahead at the final, and all
  /// the games. Counted once per population.
  (int, int, int)? counts(MarketPopulation? population) {
    if (population == null) return null;
    final memo = _counts[population] ??= {};
    return memo[this] ??= () {
      final c = population.columns;
      const width = ForecastColumns.checkpoints;
      var lead = 0, hold = 0;
      for (var row = 0; row < c.length; row++) {
        if (!leads(c.margins[row * width + checkpoint])) continue;
        lead++;
        if (leads(c.margins[row * width + 4])) hold++;
      }
      return (lead, hold, c.length);
    }();
  }

  @override
  bool operator ==(Object other) =>
      other is TimeQuestion &&
      other.checkpoint == checkpoint &&
      other.home == home;
  @override
  int get hashCode => Object.hash(checkpoint, home);
}

/// The detour's frame: the question it answers as its title, a close
/// control, and the figure filling the rest of the screen.
class _DetourFrame extends StatelessWidget {
  const _DetourFrame({required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    return Scaffold(
      backgroundColor: QuantlayChartTheme.of(context).paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 4, 0),
              child: SizedBox(
                height: 48,
                child: Row(
                  children: [
                    Icon(Icons.schedule, size: 16, color: type.kicker.color),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title.toUpperCase(),
                        style: type.kicker,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    // The view opens over the page, outside its guide, so it
                    // carries its own reading help.
                    QInfoButton(
                      title: ReadingTopics.timeView.title,
                      rows: readingGuideRows['reading.timeView']!,
                    ),
                    TextButton.icon(
                      key: const ValueKey('time-view-close'),
                      onPressed: () => Navigator.of(context).maybePop(),
                      iconAlignment: IconAlignment.end,
                      icon: const Icon(Icons.close, size: 18),
                      label: const Text('Close'),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

/// The time view: the fan, full screen, opened by a question whose answer
/// lives along the game. The density stays at its right-hand edge on the
/// fan's own axis, with the reader's line carried across both, so this is
/// the figure they were dragging with time drawn out of it. Nothing here
/// exists until the question asks for it, and closing it returns the reader
/// to the same line, the same question and the same place on the page.
class TimeQuestionView extends StatefulWidget {
  const TimeQuestionView({
    super.key,
    required this.controller,
    required this.bundle,
    required this.question,
    required this.line,
  });
  final ExplorerController controller;
  final ExplorerBundle bundle;
  final TimeQuestion question;
  final MarginLine line;

  static Future<void> open(
    BuildContext context, {
    required ExplorerController controller,
    required ExplorerBundle bundle,
    required TimeQuestion question,
    required MarginLine line,
  }) => Navigator.of(context, rootNavigator: true).push<void>(
    quantlayRoute<void>(
      context,
      builder: (_) => TimeQuestionView(
        controller: controller,
        bundle: bundle,
        question: question,
        line: line,
      ),
    ),
  );

  @override
  State<TimeQuestionView> createState() => _TimeQuestionViewState();
}

class _TimeQuestionViewState extends State<TimeQuestionView> {
  /// A game the reader tapped, followed in full; local to the detour.
  int? selected;

  @override
  Widget build(BuildContext context) => _DetourFrame(
    title: widget.question.title,
    child: ListenableBuilder(
      listenable: widget.controller.market,
      builder: (context, _) {
        final b = widget.bundle, q = widget.question, c = widget.controller;
        final population =
            c.market.population?.bundle.snapshotKey == b.snapshotKey
            ? c.market.population
            : null;
        final chart = QuantlayChartTheme.of(context);
        final palette = QuantlayRenderPalette.chart(context);
        final type = context.qlType;
        final density = MarginDensity.of(b);
        // Even about a tie, so kickoff sits at mid-height, and wide enough
        // for every drawn game and every drawn bar.
        final drawn = RecordedPathPopulation.of(
          b.paths,
          ExplorerMetric.margin,
        ).domain;
        final reach = math.max(
          density.reach.toDouble(),
          math.max(-drawn.$1, drawn.$2),
        );
        final domain = (-reach, reach);
        final lit = [
          for (final p in b.paths)
            if (q.meets(p)) p.ordinal,
        ];
        final spec = TrajectorySpec(
          bundle: b,
          metric: ExplorerMetric.margin,
          indices: lit,
          palette: palette,
          all: false,
          fullDomain: domain,
          population: population?.paths,
          selected: selected,
          selectedPath: selected == null ? null : c.pathFor(selected!),
        );
        final counts = q.counts(population);
        String per100(int n, int of) => '${(n * 100 / math.max(1, of)).round()}';
        final caption = counts != null
            ? '${q.home ? b.home : b.away} leads ${q.when} in '
                  '${per100(counts.$1, counts.$3)} of 100, and holds it to '
                  'the final in ${per100(counts.$2, counts.$3)}.'
            : c.market.error != null
            ? 'The full population is unavailable, so this cannot be '
                  'counted. The paths drawn are the display sample.'
            : 'Counting the saved games…';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: LayoutBuilder(
                  builder: (context, box) {
                    const gap = 8.0, axis = 28.0;
                    final edge = math.min(104.0, box.maxWidth * .22);
                    final fanWidth = box.maxWidth - edge - gap;
                    final plot = math.max(0.0, box.maxHeight - axis);
                    double stationX(int i) =>
                        (trajectoryStations[i] + 11.6) / 23.2 * fanWidth;
                    final ly = (reach - widget.line.value) / (2 * reach) * plot;
                    // Station names are the mono metadata role, which never
                    // carries weight; the dotted rule marks the asked one.
                    // Short of room at a large text size a name scales down,
                    // never cut.
                    Widget label(String text, double x) => Positioned(
                      left: (x - 36).clamp(0.0, box.maxWidth - 72),
                      top: plot + 8,
                      width: 72,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          text.toUpperCase(),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          style: type.metadata,
                        ),
                      ),
                    );
                    return Stack(
                      children: [
                        Positioned(
                          left: 0,
                          top: 0,
                          width: fanWidth,
                          height: plot,
                          child: Semantics(
                            image: true,
                            label:
                                '${lit.length} of the ${b.paths.length} drawn games '
                                'have ${q.home ? b.home : b.away} ahead ${q.when}.',
                            child: VisibleChart(
                              builder: (_) => PathDraw(
                                snapshot: b.snapshotKey,
                                count: b.paths.length,
                                selection: q,
                                builder: (_, reveal, recolor) =>
                                    TrajectorySurface(
                                      key: ValueKey('time-view:${b.snapshotKey}'),
                                      spec: spec.withMotion(reveal, recolor),
                                      onPick: (i) => setState(
                                        () => selected = selected == i ? null : i,
                                      ),
                                    ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          top: 0,
                          width: fanWidth,
                          height: plot,
                          child: IgnorePointer(
                            child: CustomPaint(
                              painter: _TimeGuides(
                                x: stationX(q.checkpoint + 1),
                                y: ly,
                                rule: chart.rule,
                                claim: chart.accent,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: fanWidth + gap,
                          top: 0,
                          width: edge,
                          height: plot,
                          child: Semantics(
                            image: true,
                            label:
                                'The shape of the final margins, every saved game, '
                                'with ${widget.line.label(b)} marked.',
                            child: CustomPaint(
                              key: const ValueKey('time-view-shape'),
                              painter: MarginEdgePainter(
                                density: density,
                                line: widget.line,
                                domain: domain,
                                stone: palette.pathDefault,
                                teal: palette.pathSelected,
                                claim: chart.accent,
                                rule: chart.rule,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: fanWidth + gap + 4,
                          top: (ly - 20).clamp(0.0, math.max(0.0, plot - 18)),
                          width: edge - 4,
                          child: Text(
                            widget.line.label(b),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: type.label.copyWith(color: chart.accent),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          top: plot + 8,
                          child: Text('KICKOFF', style: type.metadata),
                        ),
                        if (q.checkpoint != 1) label('Half', stationX(2)),
                        label(q.station, stationX(q.checkpoint + 1)),
                        label('Final', stationX(4)),
                        // The shape by the name the desktop fan gives it.
                        label('The shape', fanWidth + gap + edge / 2),
                      ],
                    );
                  },
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              child: Text(
                caption,
                key: const ValueKey('time-view-caption'),
                style: type.body.copyWith(color: context.qlScheme.onSurface),
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// The asked checkpoint as a dotted rule down the fan, and the reader's line
/// carried across it.
class _TimeGuides extends CustomPainter {
  const _TimeGuides({
    required this.x,
    required this.y,
    required this.rule,
    required this.claim,
  });
  final double x, y;
  final Color rule, claim;
  @override
  void paint(Canvas canvas, Size size) {
    final dots = Paint()
      ..color = rule
      ..strokeWidth = 1.5;
    for (var at = 0.0; at < size.height; at += 6) {
      canvas.drawLine(Offset(x, at), Offset(x, math.min(at + 2, size.height)), dots);
    }
    if (y < 0 || y > size.height) return;
    final dash = Paint()
      ..color = claim
      ..strokeWidth = 1.5;
    for (var at = 0.0; at < size.width; at += 8) {
      canvas.drawLine(Offset(at, y), Offset(math.min(at + 4, size.width), y), dash);
    }
  }

  @override
  bool shouldRepaint(covariant _TimeGuides old) =>
      old.x != x || old.y != y || old.rule != rule || old.claim != claim;
}

/// The live game's place, as a detour of its own: the live read in full,
/// with its fan, support and tier, opened from the row that asks where the
/// game sits now.
class LiveStateView extends StatelessWidget {
  const LiveStateView({super.key, required this.read});
  final LiveGameRead read;

  static Future<void> open(BuildContext context, LiveGameRead read) =>
      Navigator.of(context, rootNavigator: true).push<void>(
        quantlayRoute<void>(context, builder: (_) => LiveStateView(read: read)),
      );

  @override
  Widget build(BuildContext context) => _DetourFrame(
    title: 'Where the game sits now',
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: LiveGameCard(read: read),
    ),
  );
}
