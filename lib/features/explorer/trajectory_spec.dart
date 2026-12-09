import 'dart:convert';

import 'package:flutter/material.dart';

import '../../theme.dart';
import 'explorer_bundle.dart';
import 'recorded_path_population.dart';
import 'recorded_path_field.dart';
import 'path_draw.dart';

/// Where the fan's checkpoints sit on its −11.6…11.6 axis: kickoff, four
/// equal quarters to the end of regulation, then a short overtime stretch.
/// Regulation is the fan's right-hand end for every game that ends there;
/// only a path that went to overtime continues to the last station.
const trajectoryStations = [-11.0, -5.9, -0.8, 4.3, 9.4, 11.0];

class TrajectorySpec {
  const TrajectorySpec({
    required this.bundle,
    required this.metric,
    required this.indices,
    required this.palette,
    required this.all,
    this.selected,
    this.pinned,
    this.selectedPath,
    this.pinnedPath,
    this.fullDomain,
    this.population,
    this.eligible,
    this.onCheckpoint,
    this.active = true,
    this.highlightProgress = 1,
    this.revealProgress = 1,
  });
  TrajectorySpec withMotion(double reveal, double highlight) => TrajectorySpec(
    bundle: bundle,
    metric: metric,
    indices: indices,
    palette: palette,
    all: all,
    selected: selected,
    pinned: pinned,
    selectedPath: selectedPath,
    pinnedPath: pinnedPath,
    fullDomain: fullDomain,
    population: population,
    eligible: eligible,
    onCheckpoint: onCheckpoint,
    active: active,
    highlightProgress: highlight,
    revealProgress: reveal,
  );
  final ExplorerBundle bundle;
  final ExplorerMetric metric;
  final List<int> indices;
  final QuantlayRenderPalette palette;
  final int? selected, pinned;
  final ExplorerPath? selectedPath, pinnedPath;
  final bool all, active;
  final double highlightProgress, revealProgress;
  final (double, double)? fullDomain;
  final List<ExplorerPath>? population;
  final Set<int>? eligible;
  final ValueChanged<int>? onCheckpoint;
  RecordedPathPopulation get recorded =>
      RecordedPathPopulation.of(population ?? bundle.paths, metric);
  bool get complete => population?.length == bundle.populationCount;
  (double, double) get domain => fullDomain ?? recorded.domain;
  ExplorerPath pathFor(int ordinal) => ordinal < bundle.paths.length
      ? bundle.paths[ordinal]
      : population?.elementAtOrNull(ordinal) ??
            (ordinal == selected ? selectedPath! : pinnedPath!);
  RecordedPathLane lane(Size size) => RecordedPathLane(
    recorded,
    Rect.fromLTRB(
      .6 / 23.2 * size.width,
      0,
      22.6 / 23.2 * size.width,
      size.height,
    ),
    domain,
    stations: trajectoryStations,
  );
  RecordedPathProbe? probe(Offset location, Size size) =>
      lane(size).probe(location, all ? null : eligible ?? indices.toSet());
  String stateJson({int? hovered}) {
    Map<String, Object> color(Color c) => {
      'rgb': c.toARGB32() & 0xffffff,
      'alpha': c.a,
    };
    final focused = hovered ?? selected;
    final focusedLit =
        !all && (eligible?.contains(focused) ?? indices.contains(focused));
    return jsonEncode({
      'snapshotKey': bundle.snapshotKey,
      'metric': metric.name,
      'domain': [domain.$1, domain.$2],
      'indices': indices,
      'selected': selected,
      'hovered': hovered,
      'hoveredPath': hovered == null
          ? null
          : {
              'margin': pathFor(hovered).margin,
              'total': pathFor(hovered).total,
            },
      'pinned': pinned,
      'selectedPath': selectedPath == null
          ? null
          : {'margin': selectedPath!.margin, 'total': selectedPath!.total},
      'pinnedPath': pinnedPath == null
          ? null
          : {'margin': pinnedPath!.margin, 'total': pinnedPath!.total},
      'all': all,
      'highlightProgress': highlightProgress,
      'revealProgress': revealProgress,
      'strokes': {
        'context': palette.pathOpacity(lit: false, all: all),
        'lit': palette.pathOpacity(lit: true),
        'focus': focused == pinned
            ? palette.pinnedOpacity
            : palette.pathOpacity(lit: focusedLit, focus: true),
        'pinned': palette.pinnedOpacity,
        'width': palette.pathWidth(),
        'focusWidth': palette.pathWidth(focus: focusedLit),
        'pinWidth': palette.pathWidth(pinned: true),
      },
      'palette': {
        'ground': color(palette.ground),
        'default': color(palette.pathDefault),
        'selected': color(palette.pathSelected),
        'pinned': color(palette.pathPinned),
        'focused': color(
          focused == pinned
              ? palette.pathPinned
              : focusedLit
              ? palette.pathSelected
              : palette.pathDefault,
        ),
      },
    });
  }

  List<Offset> points(int ordinal, Size size) {
    final path = pathFor(ordinal);
    final values = [0, ...path.values(metric)];
    // A game that ended in regulation stops there: its last point repeats
    // the regulation point, so nothing is drawn past it. Only an overtime
    // path continues into the overtime stretch.
    return List.generate(
      6,
      (i) => Offset(
        (trajectoryStations[i == 5 && !path.overtime ? 4 : i] + 11.6) /
            23.2 *
            size.width,
        (domain.$2 - values[i == 5 && !path.overtime ? 4 : i]) /
            (domain.$2 - domain.$1) *
            size.height,
      ),
    );
  }

  List<int> pickCandidates(
    Offset location,
    Size size, {
    bool includeContext = false,
  }) {
    final hit = lane(size).probe(
      location,
      includeContext || all ? null : eligible ?? indices.toSet(),
    );
    return complete ? hit?.matching ?? const [] : const [];
  }

  int? pick(Offset location, Size size) =>
      pickCandidates(location, size).firstOrNull;
  int? hover(Offset location, Size size) =>
      pickCandidates(location, size, includeContext: true).firstOrNull;
}

class TrajectoryFallback extends StatefulWidget {
  const TrajectoryFallback({
    super.key,
    required this.spec,
    required this.onPick,
    this.onHover,
  });
  final TrajectorySpec spec;
  final ValueChanged<int> onPick;
  final ValueChanged<int?>? onHover;
  @override
  State<TrajectoryFallback> createState() => _TrajectoryFallbackState();
}

class _TrajectoryFallbackState extends State<TrajectoryFallback> {
  int? hovered;
  @override
  void didUpdateWidget(covariant TrajectoryFallback oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.spec.bundle.snapshotKey != widget.spec.bundle.snapshotKey) {
      hovered = null;
    }
  }

  void hover(int? value) {
    if (hovered == value) return;
    setState(() => hovered = value);
    widget.onHover?.call(value);
  }

  @override
  Widget build(BuildContext context) => TrajectoryInteraction(
    spec: widget.spec,
    onPick: widget.onPick,
    onHover: (probe) => hover(probe?.ordinal),
    child: CustomPaint(
      size: Size.infinite,
      painter: TrajectoryPainter(widget.spec, hovered: hovered),
    ),
  );
}

class TrajectoryInteraction extends StatelessWidget {
  const TrajectoryInteraction({
    super.key,
    required this.spec,
    required this.onPick,
    required this.child,
    this.onHover,
  });
  final TrajectorySpec spec;
  final ValueChanged<int> onPick;
  final ValueChanged<RecordedPathProbe?>? onHover;
  final Widget child;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => RecordedPathField(
      bundle: spec.bundle,
      lanes: [spec.lane(box.biggest)],
      matching: spec.all ? null : spec.eligible ?? spec.indices.toSet(),
      complete: spec.complete,
      onHover: onHover,
      onOpen: (probe) {
        onPick(probe.ordinal!);
        spec.onCheckpoint?.call(probe.station);
      },
      child: child,
    ),
  );
}

class TrajectoryPainter extends CustomPainter {
  const TrajectoryPainter(this.spec, {this.hovered});
  final TrajectorySpec spec;
  final int? hovered;
  @override
  void paint(Canvas canvas, Size size) {
    void line(int ordinal, Color color, double alpha, double width) {
      final pts = spec.points(ordinal, size);
      final progress = PathDraw.progress(
        spec.revealProgress,
        ordinal,
        spec.bundle.paths.length,
      );
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var i = 1; i < pts.length; i++) {
        final portion = (progress * (pts.length - 1) - (i - 1)).clamp(0.0, 1.0);
        if (portion == 0) break;
        final end = Offset.lerp(pts[i - 1], pts[i], portion)!;
        path.lineTo(end.dx, end.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: color.a * alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = width,
      );
    }

    final lit = spec.indices.toSet();
    for (final path in spec.bundle.paths) {
      if (spec.all || !lit.contains(path.ordinal)) {
        line(
          path.ordinal,
          spec.palette.pathDefault,
          spec.palette.pathOpacity(lit: false, all: spec.all),
          spec.palette.pathWidth(),
        );
      }
    }
    if (!spec.all) {
      for (final ordinal in spec.indices) {
        line(
          ordinal,
          spec.palette.pathSelected,
          spec.palette.pathOpacity(lit: true) * spec.highlightProgress,
          spec.palette.pathWidth(),
        );
      }
    }
    final focused = hovered ?? spec.selected;
    if (focused != null && focused != spec.pinned) {
      final selected =
          !spec.all &&
          (spec.eligible?.contains(focused) ?? lit.contains(focused));
      final ink = selected
          ? spec.palette.pathSelected
          : spec.palette.pathDefault;
      line(
        focused,
        ink,
        spec.palette.pathOpacity(lit: selected, focus: true),
        spec.palette.pathWidth(focus: selected),
      );
      for (final p in spec.points(focused, size)) {
        canvas.drawCircle(p, 2, Paint()..color = ink);
      }
    }
    if (spec.pinned != null) {
      line(
        spec.pinned!,
        spec.palette.pathPinned,
        spec.palette.pinnedOpacity,
        spec.palette.pathWidth(pinned: true),
      );
    }
  }

  @override
  bool shouldRepaint(TrajectoryPainter old) =>
      old.spec != spec || old.hovered != hovered;
}
