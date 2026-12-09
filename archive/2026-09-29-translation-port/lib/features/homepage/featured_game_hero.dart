import '../../model/team_media.dart';
import '../published_week/path_delivery_readout.dart';
import '../published_week/game_path_delivery.dart' show PathState;
import '../published_week/game_card_read.dart';
import '../published_week/game_path_activity.dart';
import '../../widgets/win_chance_track.dart';
import '../explorer/game_question_controls.dart';
import '../walkthrough/reading_guide.dart';
import '../state/population_words.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../../layout/adaptation.dart';
import '../../layout/compact_layout.dart';
import '../../theme.dart';
import '../../widgets/pigment_game_card.dart';
import '../../widgets/common.dart';
import '../explorer/side_paths.dart';
import '../explorer/recorded_path_population.dart';
import '../explorer/recorded_path_field.dart';
import '../explorer/path_draw.dart';
import 'featured_selection.dart';
import 'featured_layout.dart';
import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_companions.dart';
import '../explorer/explorer_controller.dart';
import 'slate_schedule.dart';
import '../live/live_feed.dart';
import '../live/live_game_mock.dart';
import '../live/live_game_read.dart';
import '../../widgets/game_hero_card.dart';

/// Interactive questions on the same saved forecast as the Games page.
class FeaturedGameHero extends StatelessWidget {
  const FeaturedGameHero({
    super.key,
    required this.controller,
    required this.onExplore,
  });
  final ExplorerController controller;
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) => GameHeroCard(
    controller: controller,
    frameKey: const ValueKey('featured-game-hero'),
    builder: (context, layout) {
      final b = controller.cardIdentity!;
      final read = GameCardRead(b);
      final fit = layout.fit;
      final compactDesktop = fit.compact;
      final inset = layout.inset;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              inset,
              layout.bodyPadding.top,
              inset,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: fit.short
                  ? 4
                  : fit.tight
                  ? 6
                  : compactDesktop
                  ? 8
                  : 16,
              children: [
                GameQuestionControls(controller: controller),
                // Team identity colors and saved probabilities share this strip.
                FutureBuilder<TeamMedia>(
                  future: TeamMedia.load(),
                  initialData: TeamMedia.cached,
                  builder: (context, snapshot) {
                    final colors = snapshot.data?.probabilityColors(
                      b.awayCode,
                      b.homeCode,
                    );
                    return _WinSplit(
                      bundle: b,
                      chances: read,
                      away:
                          colors?.$1 ??
                          GameCardPigment.forCode(b.awayCode).field,
                      home:
                          colors?.$2 ??
                          GameCardPigment.forCode(b.homeCode).field,
                    );
                  },
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              inset,
              layout.bodyPadding.top,
              inset,
              layout.bodyPadding.bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: fit.short
                  ? 4
                  : fit.tight
                  ? 6
                  : compactDesktop
                  ? 8
                  : layout.bodyPadding.top,
              children: [
                // The state determines the hero: while the game is on, the
                // live read stands where the field would be; the development
                // toggle mocks it for the eye.
                ValueListenableBuilder<WeekPageState?>(
                  valueListenable: weekStateOverride,
                  builder: (context, state, standard) {
                    final live = liveGameReadForState(
                      b,
                      controller.question,
                      state,
                      QuantlayLiveScope.maybeOf(context),
                    );
                    if (live == null) return standard!;
                    return LiveGameCard(
                      key: ValueKey(
                        live.mock ? 'featured-live-mock' : 'featured-live-feed',
                      ),
                      read: live,
                      guide: [middleEightyRow(b)],
                    );
                  },
                  child: FeaturedOutcomeField(
                    controller: controller,
                    onOpenPath: onExplore,
                  ),
                ),
                if (!QCompact.of(context)) const Divider(height: 1),
                // One action beneath the card: how to read it lives in the
                // chart's own ⓘ, with the range of total scores.
                if (!QCompact.of(context))
                  Align(
                    key: const ValueKey('featured-actions'),
                    alignment: AlignmentDirectional.centerEnd,
                    child: QAction(
                      onPressed: onExplore,
                      label: 'Explore this game',
                      trailingIcon: Icons.arrow_forward,
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

/// The featured answer's three lines, as the outcome field shows them:
/// the event, its count or share, and the population it was counted in.
({String event, String number, String detail}) featuredAnswer(
  ExplorerController controller,
) {
  final b = controller.cardIdentity!;
  final read = GameCardRead(b);
  final selection = FeaturedSelection(controller);
  final event = selection.all
      ? PopulationWords.everyWay
      : controller.market.hasApplied
      ? controller.questionLabel
      : outcomeName(b, controller.question);
  final number = selection.all
      ? grouped(selection.denominator)
      : read.partial != null
      ? read.percent(controller.question)
      : selection.denominator == 0
      ? '—'
      : '${(selection.count / selection.denominator * 100).toStringAsFixed(1)}%';
  final detail = selection.all
      ? 'simulated games'
      : '${read.partial == null ? grouped(selection.count) : read.count(controller.question)} of ${grouped(selection.denominator)} simulated games';
  return (event: event, number: number, detail: detail);
}

/// A saved probability always uses the full retained population.
class _WinBand extends StatelessWidget {
  const _WinBand({
    required this.rowKey,
    required this.chances,
    required this.away,
    required this.home,
  });
  final Key rowKey;
  final GameCardRead chances;
  final Color away, home;

  @override
  Widget build(BuildContext context) {
    return QWinChanceTrack(
      key: const ValueKey('featured-team-caps'),
      trackKey: rowKey,
      away: chances.away,
      home: chances.home,
      ties: chances.ties,
      unresolved: chances.unresolved,
      awayLabel: 'Away',
      homeLabel: 'Home',
      awayColor: away,
      homeColor: home,
      showLabels: false,
    );
  }
}

class _WinSplit extends StatelessWidget {
  const _WinSplit({
    required this.bundle,
    required this.chances,
    required this.away,
    required this.home,
  });
  final GameIdentity bundle;
  final GameCardRead chances;
  final Color away, home;
  @override
  Widget build(BuildContext context) {
    final b = bundle, sides = chances;
    const basis = 'Saved win chances';
    return Semantics(
      container: true,
      label:
          '$basis. ${b.awayCode} wins ${sides.percent(ExplorerQuestion.awayWin)}, '
          '${b.homeCode} wins ${sides.percent(ExplorerQuestion.homeWin)}, '
          'ties ${sides.tiePercent}. All ${grouped(sides.populationCount)} saved games.',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(basis, style: context.qlText.labelSmall),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 16,
            runSpacing: 4,
            children: [
              Text(
                '${b.awayCode} ${sides.percent(ExplorerQuestion.awayWin)}',
                style: context.qlText.labelMedium,
              ),
              if (sides.ties > 0 || sides.unresolved > 0)
                Text(
                  'Tie ${sides.tiePercent}',
                  style: context.qlText.labelMedium,
                ),
              Text(
                '${b.homeCode} ${sides.percent(ExplorerQuestion.homeWin)}',
                style: context.qlText.labelMedium,
              ),
            ],
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(context.qlShapes.xs),
            child: _WinBand(
              rowKey: const ValueKey('featured-win-split'),
              chances: sides,
              away: away,
              home: home,
            ),
          ),
        ],
      ),
    );
  }
}

/// Quarter-by-quarter paths, grouped by their final winner. The common center
/// axis is the final score; both outer edges start at kickoff.
class FeaturedOutcomeField extends StatefulWidget {
  const FeaturedOutcomeField({
    super.key,
    required this.controller,
    this.onOpenPath,
  });
  final ExplorerController controller;
  final VoidCallback? onOpenPath;
  @override
  State<FeaturedOutcomeField> createState() => _FeaturedOutcomeFieldState();
}

class _FeaturedOutcomeFieldState extends State<FeaturedOutcomeField> {
  String? loadedSnapshot;
  List<ExplorerPath>? indexedPaths;
  List<RecordedPathPopulation> sides = [];
  void indexSides(List<ExplorerPath> paths) {
    if (identical(indexedPaths, paths)) return;
    indexedPaths = paths;
    sides = [
      for (final side in [-1, 1, 0])
        RecordedPathPopulation.of(
          paths.where((p) => p.margin.last.sign == side).toList(),
          ExplorerMetric.margin,
        ),
    ];
  }

  ExplorerController get controller => widget.controller;
  void loadPopulation() {
    final snapshot = controller.bundle?.snapshotKey;
    if (snapshot == null || loadedSnapshot == snapshot) return;
    loadedSnapshot = snapshot;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && controller.bundle?.snapshotKey == snapshot) {
        controller.market.load();
      }
    });
  }

  @override
  void initState() {
    super.initState();
    loadPopulation();
  }

  @override
  void didUpdateWidget(covariant FeaturedOutcomeField oldWidget) {
    super.didUpdateWidget(oldWidget);
    loadPopulation();
  }

  @override
  Widget build(BuildContext context) {
    final b = controller.cardIdentity!;
    final read = GameCardRead(b);
    final selection = FeaturedSelection(controller);
    final source = controller.market.population?.paths ?? read.paths;
    indexSides(source);
    final (low, high) = controller.pathDelivery == null
        ? RecordedPathPopulation.of(source, ExplorerMetric.margin).domain
        : read.marginDomain;
    final (:event, :number, :detail) = featuredAnswer(controller);
    final label = 'Score margin · ${b.homeCode} − ${b.awayCode}';
    final answer = Semantics(
      liveRegion: true,
      child: Column(
        key: const ValueKey('featured-answer-column'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Text(event, style: context.qlText.titleSmall),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(number, style: context.qlType.dataLarge),
          ),
          Text(
            detail,
            style: context.qlType.data.copyWith(
              color: context.qlScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
    final plot = LayoutBuilder(
      builder: (context, bounds) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final height =
            FeaturedLayout.of(context).plotHeight * math.max(1.0, scale * .85);
        final middle = bounds.maxWidth / 2;
        return SizedBox(
          key: const ValueKey('featured-outcome-field'),
          height: height,
          child: Semantics(
            image: true,
            label:
                '$label. ${b.awayCode} winners on the left; ${b.homeCode} winners on the right. '
                'Final scores at the center. ${grouped(read.paths.length)} sampled paths. '
                'Hover for exact saved counts; open a recorded checkpoint.',
            child: RecordedPathField(
              bundle: b,
              complete:
                  controller.market.population != null || read.partial != null,
              detailFor: read.partial == null
                  ? null
                  : (probe) => read.partial!.checkpointReadout(
                      probe.station,
                      probe.value,
                      ExplorerMetric.margin,
                    ),
              matching: selection.all ? null : controller.selectableSet,
              lanes: [
                RecordedPathLane(
                  sides[0],
                  Rect.fromLTRB(32 * scale, 12, middle, height - 12),
                  (low, high),
                ),
                RecordedPathLane(
                  sides[1],
                  Rect.fromLTRB(middle, 12, bounds.maxWidth - 8, height - 12),
                  (low, high),
                  reversed: true,
                ),
                RecordedPathLane(
                  sides[2],
                  Rect.fromLTRB(
                    middle - math.min(8, bounds.maxWidth * .03),
                    12,
                    middle,
                    height - 12,
                  ),
                  (low, high),
                ),
              ],
              onOpen: (probe) {
                controller.select(probe.ordinal!, snapshotKey: b.snapshotKey);
                controller.checkpoint(probe.station);
                widget.onOpenPath?.call();
              },
              child: RepaintBoundary(
                child: PathDraw(
                  snapshot: b.snapshotKey,
                  count: read.paths.length,
                  selection: Object.hash(
                    selection.all,
                    Object.hashAll(selection.highlighted),
                  ),
                  builder: (context, reveal, recolor) => CustomPaint(
                    painter: _OutcomeFieldPainter(
                      paths: controller.pathDelivery?.state == PathState.error
                          ? const []
                          : read.paths,
                      summary: controller.pathDelivery == null
                          ? null
                          : read.uniform?.distributions[ExplorerMetric.margin],
                      weightedSummary: read.partial?.marginMass,
                      building: controller.pathDelivery?.state == PathState.building,
                      reveal: reveal,
                      recolor: recolor,
                      all: selection.all,
                      indices: selection.highlighted,
                      low: low,
                      high: high,
                      palette: QuantlayRenderPalette.chart(context),
                      textStyle: context.qlType.kicker,
                      textScaler: MediaQuery.textScalerOf(context),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    return GamePathActivity(
      controller: controller,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Builder(
            builder: (context) {
              final count = Builder(
                builder: (context) => Text(
                  '${grouped(read.populationCount)} ${PopulationWords.savedRun(read.digest)} · Hatched: fewer than 10',
                  style: context.qlType.caption,
                ),
              );
              return count;
            },
          ),
          // The chart's name and count, then its reading help at the row's
          // end, where every card carries it.
          Row(
            children: [
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 16,
                  runSpacing: 4,
                  children: [
                    Text(label, style: context.qlText.labelMedium),
                    if (controller.pathDelivery case final delivery?)
                      PathDeliveryReadout(
                        delivery: delivery,
                        style: context.qlText.labelSmall,
                      )
                    else
                      Text(
                        '${grouped(read.paths.length)} shown · ${grouped(selection.highlighted.length)} highlighted',
                        style: context.qlText.labelSmall,
                      ),
                  ],
                ),
              ),
              ReadingHelp(
                topic: ReadingTopics.heroField,
                extra: [middleEightyRow(b)],
              ),
            ],
          ),
          LayoutBuilder(
            builder: (context, bounds) =>
                bounds.maxWidth / MediaQuery.textScalerOf(context).scale(1) >=
                    620
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Compact: the page's hero card carries the answer.
                      if (!QCompact.of(context))
                        Expanded(flex: 3, child: answer),
                      const SizedBox(width: 24),
                      Expanded(flex: 5, child: plot),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: [if (!QCompact.of(context)) answer, plot],
                  ),
          ),
          Text(
            '${b.awayCode} wins ← Final → ${b.homeCode} wins · ties at center',
            style: context.qlType.kicker,
          ),
        ],
      ),
    );
  }
}

class _OutcomeFieldPainter extends CustomPainter {
  const _OutcomeFieldPainter({
    required this.paths,
    required this.all,
    required this.indices,
    required this.low,
    required this.high,
    required this.palette,
    required this.textStyle,
    required this.textScaler,
    this.reveal = 1,
    this.recolor = 1,
    this.summary,
    this.weightedSummary,
    this.building = false,
  });
  final List<OutcomeMass>? summary;
  final List<(int, double)>? weightedSummary;
  final bool building;
  final double reveal, recolor;
  final List<ExplorerPath> paths;
  final bool all;
  final Set<int> indices;
  final double low, high;
  final QuantlayRenderPalette palette;
  final TextStyle textStyle;
  final TextScaler textScaler;

  @override
  void paint(Canvas canvas, Size size) {
    final left = 32.0 * textScaler.scale(1), right = size.width - 8;
    final middle = size.width / 2;
    final top = 12.0, bottom = size.height - 12;
    double y(num value) =>
        top + (high - value) / math.max(1, high - low) * (bottom - top);
    Paint fieldPaint(Color color, double opacity, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = color.withValues(alpha: opacity);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    void strand(ExplorerPath path, bool selected) {
      final points = sidePathPoints(
        path,
        Rect.fromLTRB(left, top, right, bottom),
        (low, high),
        center: middle,
      );
      final progress = PathDraw.progress(reveal, path.ordinal, paths.length);
      final line = Path()..moveTo(points.first.dx, points.first.dy);
      for (var i = 1; i < points.length; i++) {
        final portion = (progress * (points.length - 1) - (i - 1)).clamp(
          0.0,
          1.0,
        );
        if (portion == 0) break;
        final end = Offset.lerp(points[i - 1], points[i], portion)!;
        line.lineTo(end.dx, end.dy);
      }
      canvas.drawPath(
        line,
        fieldPaint(
          selected
              ? Color.lerp(palette.pathDefault, palette.pathSelected, recolor)!
              : palette.pathDefault,
          palette.pathOpacity(lit: selected, all: all) * (building ? .45 : 1),
          palette.pathWidth(),
        ),
      );
    }

    for (final path in paths) {
      if (all || !indices.contains(path.ordinal)) strand(path, false);
    }
    if (!all) {
      for (final path in paths) {
        if (indices.contains(path.ordinal)) strand(path, true);
      }
    }
    // The exact summary density is present before any paths and does not
    // change when their independently addressed geometry arrives.
    final masses =
        weightedSummary ??
        summary?.map((m) => (m.value, m.count.toDouble())).toList();
    if (masses != null && masses.isNotEmpty) {
      final peak = masses.map((m) => m.$2).reduce(math.max);
      final ink = Paint()..color = palette.pathDefault.withValues(alpha: .65);
      final bin = math.max(1.0, (bottom - top) / math.max(1, high - low));
      for (final m in masses) {
        final width =
            m.$2 / math.max(peak, 1e-30) * math.min(38.0, size.width * .1);
        canvas.drawRect(
          Rect.fromLTWH(middle, y(m.$1) - bin / 2, width, bin),
          ink,
        );
      }
    }
    canvas.drawLine(
      Offset(middle, top),
      Offset(middle, bottom),
      fieldPaint(palette.edge, 1, 1),
    );
    canvas.restore();
    for (final value in [high, if (low < 0 && high > 0) 0.0, low]) {
      final label = TextPainter(
        text: TextSpan(text: value.round().toString(), style: textStyle),
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
      )..layout();
      label.paint(
        canvas,
        Offset(
          0,
          (y(value) - label.height / 2).clamp(0.0, size.height - label.height),
        ),
      );
      label.dispose();
    }
  }

  @override
  bool shouldRepaint(_OutcomeFieldPainter old) =>
      old.summary != summary ||
      old.weightedSummary != weightedSummary ||
      old.building != building ||
      old.reveal != reveal ||
      old.recolor != recolor ||
      old.paths != paths ||
      old.all != all ||
      !setEquals(old.indices, indices) ||
      old.palette != palette ||
      old.textStyle != textStyle ||
      old.textScaler != textScaler ||
      old.low != low ||
      old.high != high;
}

/// The middle 80% of total scores as a row of the card's ⓘ: the range in
/// combined points, and what it means.
QCompactGuideRow middleEightyRow(GameIdentity bundle) {
  final read = GameCardRead(bundle);
  final low = read.percentile(ExplorerMetric.total, .1);
  final high = read.percentile(ExplorerMetric.total, .9);
  return QCompactGuideRow(
    figure: QFlowFigure.middleBand,
    title: 'Middle 80% of total scores',
    copy: low == null || high == null
        ? 'The range of combined points needs the saved totals, which this game does not carry.'
        : '$low–$high combined points: about 8 in 10 simulated games finish in this range.',
  );
}

/// The existing P10–P90 total-score summary, presented as the reference's
/// interval strip. Its axis describes this interval, not the entire histogram.
class FeaturedScoreInterval extends StatelessWidget {
  const FeaturedScoreInterval({super.key, required this.bundle});
  final GameIdentity bundle;
  @override
  Widget build(BuildContext context) {
    final read = GameCardRead(bundle);
    final low = read.percentile(ExplorerMetric.total, .1);
    final high = read.percentile(ExplorerMetric.total, .9);
    // The game's own total line, marked when it has one; no mark without.
    final threshold = bundle.lines.total;
    final ceiling =
        math.max(
          1,
          (math.max(high ?? 0, threshold?.value ?? 0) / 20).ceil(),
        ) *
        20;
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final compactDesktop = QuantlayPresentation.of(context).compactDesktop;
    return Semantics(
      image: true,
      label:
          'Middle 80% of total scores: ${low ?? '—'} to ${high ?? '—'} combined points.'
          '${threshold == null ? '' : ' Total threshold ${threshold.number}.'}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: compactDesktop ? 12 : 24,
        children: [
          Text(
            threshold == null
                ? 'Middle 80%'
                : 'Middle 80% · total threshold ${threshold.number}',
            style: context.qlText.bodyMedium?.copyWith(
              color: context.qlScheme.onSurfaceVariant,
            ),
          ),
          LayoutBuilder(
            builder: (context, bounds) {
              final ticks = bounds.maxWidth / scale < 280
                  ? [0, ceiling]
                  : [0, ?low, ?high, ceiling];
              final labelWidth = 42.0 * scale;
              return SizedBox(
                height: 46 + 24 * scale,
                child: Stack(
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 15,
                      height: 4,
                      child: ColoredBox(color: context.qlScheme.outlineVariant),
                    ),
                    if (low != null && high != null)
                      Positioned(
                        left: low / ceiling * bounds.maxWidth,
                        width: (high - low) / ceiling * bounds.maxWidth,
                        top: 10,
                        height: 14,
                        child: ColoredBox(
                          color: context.qlColors.pathDefault.withValues(
                            alpha: .7,
                          ),
                        ),
                      ),
                    if (threshold != null)
                      Positioned(
                        left: threshold.value / ceiling * bounds.maxWidth - 1,
                        top: 2,
                        width: 2,
                        height: 30,
                        child: ColoredBox(color: context.qlColors.market),
                      ),
                    for (final value in ticks)
                      Positioned(
                        left:
                            (value / ceiling * bounds.maxWidth - labelWidth / 2)
                                .clamp(
                                  0.0,
                                  math.max(0.0, bounds.maxWidth - labelWidth),
                                ),
                        top: 42,
                        width: labelWidth,
                        child: Text(
                          '$value',
                          textAlign: value == 0
                              ? TextAlign.left
                              : value == ceiling
                              ? TextAlign.right
                              : TextAlign.center,
                          style: QuantlayTypography.number(
                            context.qlText.bodySmall!,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
