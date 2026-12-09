import '../../widgets/reveal_expansion.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme.dart';
import '../loading/loading_surface.dart';
import 'matchup_signature.dart';
import 'matchup_controls.dart';

class MatchupView extends StatefulWidget {
  const MatchupView({
    super.key,
    required this.data,
    required this.homeCode,
    required this.awayCode,
    required this.onInspect,
    this.active = true,
    this.onContentChanged,
  });
  final Future<MatchupSignature?> data;
  final String homeCode, awayCode;
  final bool active;
  final ValueChanged<MatchupEvidence> onInspect;
  final VoidCallback? onContentChanged;
  @override
  State<MatchupView> createState() => _MatchupViewState();
}

class _MatchupViewState extends State<MatchupView>
    with SingleTickerProviderStateMixin {
  late final replay = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
    value: 1,
  );
  MatchupSignature? signature;
  bool loaded = false;
  String direction = 'home';
  final selected = <String, int>{};
  @override
  void initState() {
    super.initState();
    load();
  }

  void load() {
    final pending = widget.data;
    pending.then(
      (value) {
        if (!mounted || pending != widget.data) return;
        setState(() {
          signature = value;
          if (value != null &&
              value.direction(direction) == null &&
              value.directions.isNotEmpty) {
            direction = value.directions.first.id;
          }
          loaded = true;
        });
        widget.onContentChanged?.call();
      },
      onError: (Object _) {
        if (mounted && pending == widget.data) {
          setState(() => loaded = true);
          widget.onContentChanged?.call();
        }
      },
    );
  }

  @override
  void didUpdateWidget(MatchupView old) {
    super.didUpdateWidget(old);
    if (old.data != widget.data) {
      signature = null;
      loaded = false;
      selected.clear();
      direction = 'home';
      load();
    }
    if (!widget.active) {
      replay.stop();
      replay.value = 1;
    }
  }

  @override
  void dispose() {
    replay.dispose();
    super.dispose();
  }

  void replayChange() {
    if (MediaQuery.disableAnimationsOf(context)) {
      replay.value = 1;
      return;
    }
    replay.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final s = signature;
    if (!loaded) {
      // The view's own shape: the sentence, the direction choices, then the
      // figure.
      return const LoadingSurface(
        label: 'The saved matchup',
        height: 320,
        layout: SkeletonLayout.prose,
      );
    }
    if (s == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          Text(
            '${widget.awayCode} at ${widget.homeCode}',
            style: context.qlText.titleMedium,
          ),
          const Text(
            'A verified shape comparison is unavailable for this saved game.',
          ),
          const Text(
            'The Run and Pass matchup study below has the available historical usage. Saved outcomes remain in the first explorer view.',
          ),
        ],
      );
    }
    final d = s.direction(direction);
    final options = d == null ? <int>[] : s.choices(d);
    final axis = selected[direction] ?? options.firstOrNull;
    final evidence = d == null ? null : MatchupEvidence(s, d, axis);
    final comparison = d != null && s.compatible(d);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 24,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 24,
          children: [
            Text(
              s.sample ? 'Where each defense changes the opposing attack.' : 'How each attack’s saved inputs differ from the league reference.',
              style: context.qlText.bodyLarge,
            ),
            if (s.sample)
              const Text(
                'ILLUSTRATIVE SAMPLE · fictional geometry and mechanisms',
              ),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final id in ['home', 'away'])
                  MatchupDirectionChoice(
                    label:
                        '${id == 'home' ? widget.homeCode : widget.awayCode} offense vs ${id == 'home' ? widget.awayCode : widget.homeCode} defense',
                    selected: direction == id,
                    onSelected: () {
                      setState(() {
                        direction = id;
                        replay.stop();
                        replay.value = 1;
                      });
                      widget.onContentChanged?.call();
                    },
                  ),
              ],
            ),
          ],
        ),
        if (d == null)
          const Text(
            'This direction has no verified shape record. The other team’s comparison remains available.',
          )
        else ...[
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 20,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 20,
                runSpacing: 8,
                children: [
                  Wrap(
                    spacing: 24,
                    runSpacing: 12,
                    children: [
                      if (comparison)
                        _Legend(
                          label: s.sample
                              ? 'Study reference'
                              : 'League reference',
                          color: context.qlScheme.onSurfaceVariant,
                          dashed: true,
                        ),
                      _Legend(
                        label: 'Saved matchup',
                        color: context.qlScheme.primary,
                      ),
                    ],
                  ),
                  if (comparison && d.radii != null)
                    TextButton.icon(
                      onPressed: replayChange,
                      icon: const Icon(Icons.replay, size: 18),
                      label: const Text('Replay change'),
                    ),
                ],
              ),
              Column(
                spacing: 8,
                children: [
                  Text(
                    '${d.offense['name']}’s attack',
                    textAlign: TextAlign.center,
                    style: context.qlText.titleMedium,
                  ),
                  Text(
                    s.sample
                        ? 'Illustrative matchup comparison'
                        : 'Saved matchup inputs · drive-ending composition',
                    textAlign: TextAlign.center,
                    style: context.qlText.labelMedium,
                  ),
                ],
              ),
              if (d.radii != null)
                Semantics(
                  image: true,
                  label:
                      'Nine-coordinate attack signature. ${comparison ? 'Dashed ${s.sample ? 'study' : 'league'} reference; solid saved matchup.' : 'Reference comparison unavailable.'} ${evidence!.headline}. ${evidence.summary} Full values follow.',
                  child: ExcludeSemantics(
                    child: LayoutBuilder(
                      builder: (context, constraints) => AnimatedBuilder(
                        animation: replay,
                        builder: (context, _) => SizedBox(
                          key: const ValueKey('matchup-shape-scene'),
                          height: constraints.maxWidth >= 600
                              ? 460
                              : constraints.maxWidth >= 360
                              ? 360
                              : 250,
                          child: CustomPaint(
                            painter: _SignaturePainter(
                              s,
                              d,
                              axis,
                              replay.value,
                              context.qlScheme.primary,
                              context.qlScheme.tertiary,
                              context.qlScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              else
                const Text(
                  'Display geometry unavailable. The recorded quantities are listed below.',
                ),
              if (axis != null && comparison)
                Text(
                  '${s.axes[axis]} · ${s.delta(d, axis) < 0 ? 'less' : 'more'} weight',
                  textAlign: TextAlign.center,
                  style: context.qlText.titleMedium!.copyWith(
                    color: s.delta(d, axis) < 0
                        ? context.qlScheme.tertiary
                        : context.qlScheme.primary,
                  ),
                ),
              Text(
                '${d.defense['name']} defense',
                textAlign: TextAlign.center,
                style: context.qlText.bodyMedium,
              ),
              if (!comparison)
                const Text(
                  'Reference comparison unavailable. This view shows only the saved record.',
                )
              else if (d.radii != null)
                Text(
                  axis != null && s.interpretable(d)
                      ? 'The reference stays visible. The highlighted region shows the selected difference.'
                      : 'The saved signature and its reference share the same scale.',
                  textAlign: TextAlign.center,
                  style: context.qlText.bodySmall,
                ),
              if (!s.interpretable(d))
                const Text(
                  'Shape signature · football-region interpretation is unverified. Geometric dents are not named football mechanisms.',
                ),
            ],
          ),
          if (evidence != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 24,
              children: [
                const Divider(height: 1),
                if (options.isNotEmpty)
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final textScale = MediaQuery.textScalerOf(context)
                          .scale(1);
                      final columns = constraints.maxWidth >= 600 * textScale
                          ? 3
                          : constraints.maxWidth >= 380 * textScale
                          ? 2
                          : 1;
                      final width =
                          (constraints.maxWidth - 12 * (columns - 1)) / columns;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          for (final i in options)
                            SizedBox(
                              width: width,
                              child: _DifferenceChoice(
                                label: '${i + 1} · ${s.axes[i]}',
                                detail: s.delta(d, i) < 0
                                    ? 'Less weight'
                                    : 'More weight',
                                selected: axis == i,
                                onSelected: () {
                                  setState(() => selected[direction] = i);
                                  widget.onContentChanged?.call();
                                },
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                Text(evidence.headline, style: context.qlText.headlineSmall),
                Text(evidence.summary, style: context.qlText.bodyLarge),
                if (axis != null && comparison)
                  Text(
                    '${s.delta(d, axis) < 0 ? 'Contraction' : 'Expansion'} · ${(s.delta(d, axis) * 100).abs().toStringAsFixed(2)} percentage points',
                    style: context.qlText.labelLarge!.copyWith(
                      color: s.delta(d, axis) < 0
                          ? context.qlScheme.tertiary
                          : context.qlScheme.primary,
                    ),
                  ),
                Text(
                  s.sample
                      ? 'The comparison and attribution are fictional study fixtures.'
                      : 'Combined offense, defense and home-field inputs. This comparison does not isolate a defensive cause or measure overall team strength. A separate defense shape is unavailable.',
                  style: context.qlText.bodySmall,
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () => widget.onInspect(evidence),
                    icon: const Icon(Icons.arrow_outward),
                    label: const Text('Inspect matchup'),
                  ),
                ),
              ],
            ),
          QExpansionTile(
            title: const Text('Read all nine quantities'),
            tilePadding: EdgeInsets.zero,
            onExpansionChanged: (_) => widget.onContentChanged?.call(),
            children: [SignatureValues(signature: s, direction: d)],
          ),
        ],
      ],
    );
  }
}

class _DifferenceChoice extends StatelessWidget {
  const _DifferenceChoice({
    required this.label,
    required this.detail,
    required this.selected,
    required this.onSelected,
  });
  final String label, detail;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: OutlinedButton(
      onPressed: onSelected,
      style: OutlinedButton.styleFrom(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.all(20),
        minimumSize: const Size(48, 96),
        animationDuration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(selected ? 24 : 12),
        ),
        backgroundColor: selected
            ? context.qlScheme.primary.withValues(alpha: .10)
            : Colors.transparent,
        side: BorderSide(
          color: selected ? context.qlScheme.primary : Colors.transparent,
          width: 2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Text(
            label,
            style: context.qlText.bodyMedium!.copyWith(
              color: context.qlScheme.onSurfaceVariant,
            ),
          ),
          Text(
            detail,
            style: context.qlText.titleSmall!.copyWith(
              color: selected
                  ? context.qlScheme.primary
                  : context.qlScheme.onSurface,
            ),
          ),
        ],
      ),
    ),
  );
}

class _Legend extends StatelessWidget {
  const _Legend({
    required this.label,
    required this.color,
    this.dashed = false,
  });
  final String label;
  final Color color;
  final bool dashed;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        dashed ? '– –  ' : '━━  ',
        style: context.qlType.label.copyWith(color: color),
      ),
      Flexible(child: Text(label, style: context.qlText.bodySmall)),
    ],
  );
}

class SignatureValues extends StatelessWidget {
  const SignatureValues({
    super.key,
    required this.signature,
    required this.direction,
  });
  final MatchupSignature signature;
  final SignatureDirection direction;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < signature.axes.length; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Text(
                '${i + 1} · ${signature.axes[i]}',
                style: context.qlText.labelLarge,
              ),
              Text(
                'Saved ${(direction.values[i] * 100).toStringAsFixed(2)}%${signature.compatible(direction) ? ' · Reference ${(signature.reference!.values[i] * 100).toStringAsFixed(2)}%' : ''}',
                style: context.qlText.bodySmall,
              ),
            ],
          ),
        ),
      const Text(
        'Composition weights · source rounded to four decimals. Polygon area is not a strength or probability measure.',
      ),
    ],
  );
}

class _SignaturePainter extends CustomPainter {
  _SignaturePainter(
    this.signature,
    this.direction,
    this.axis,
    this.progress,
    this.teal,
    this.clay,
    this.neutral,
  );
  final MatchupSignature signature;
  final SignatureDirection direction;
  final int? axis;
  final double progress;
  final Color teal, clay, neutral;
  Path polygon(List<Offset> points) => Path()..addPolygon(points, true);
  List<Offset> vertices(Offset center, List<double> radii, double scale) =>
      List.generate(radii.length, (i) {
        final angle = -math.pi / 2 + i * math.pi * 2 / radii.length;
        return center +
            Offset(math.cos(angle), math.sin(angle)) * radii[i] * scale;
      });
  void dashed(Canvas c, Path p, Paint paint) {
    for (final metric in p.computeMetrics()) {
      for (double x = 0; x < metric.length; x += 10) {
        c.drawPath(
          metric.extractPath(x, math.min(x + 5, metric.length)),
          paint,
        );
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final hasDefense = signature.sample && direction.defenseValues != null;
    final center = Offset(size.width * .5, size.height * .47);
    // 6.6 is the recorded ruler's fixed maximum radius for every saved game.
    // Leave a small lower corner for the study's contextual defense body.
    final scale = math.min((size.width - 32) / 13.2, (size.height - 40) / 13.2);
    final compatible = signature.compatible(direction);
    final radii = direction.radii!;
    final t = Curves.easeOutCubic.transform(progress);
    final points = vertices(center, [
      for (final r in radii) compatible ? 4 + (r - 4) * t : r,
    ], scale);
    final reference = vertices(center, List.filled(9, 4), scale);
    final current = polygon(points), baseline = polygon(reference);
    if (compatible) {
      canvas.drawPath(
        baseline,
        Paint()..color = neutral.withValues(alpha: .035),
      );
      dashed(
        canvas,
        baseline,
        Paint()
          ..color = neutral.withValues(alpha: .75)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }
    canvas.drawPath(current, Paint()..color = teal.withValues(alpha: .10));
    if (axis != null && compatible && signature.interpretable(direction)) {
      // Clip the true polygon difference to the selected coordinate's angular
      // region. Opposite signs remain separately colored across intersections.
      final a = -math.pi / 2 + axis! * math.pi * 2 / 9;
      final wedge = Path()
        ..moveTo(center.dx, center.dy)
        ..arcTo(
          Rect.fromCircle(center: center, radius: scale * 7.5),
          a - math.pi / 9,
          2 * math.pi / 9,
          false,
        )
        ..close();
      canvas.save();
      canvas.clipPath(wedge);
      canvas.drawPath(
        Path.combine(PathOperation.difference, baseline, current),
        Paint()..color = clay.withValues(alpha: .36),
      );
      canvas.drawPath(
        Path.combine(PathOperation.difference, current, baseline),
        Paint()..color = teal.withValues(alpha: .32),
      );
      canvas.restore();
    }
    canvas.drawPath(
      current,
      Paint()
        ..color = teal
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6,
    );
    if (axis != null && compatible && signature.interpretable(direction)) {
      final a = -math.pi / 2 + axis! * math.pi * 2 / 9;
      final wedge = Path()
        ..moveTo(center.dx, center.dy)
        ..arcTo(
          Rect.fromCircle(center: center, radius: scale * 7.5),
          a - math.pi / 9,
          2 * math.pi / 9,
          false,
        )
        ..close();
      final accent = signature.delta(direction, axis!) < 0 ? clay : teal;
      canvas.save();
      canvas.clipPath(wedge);
      canvas.drawPath(
        current,
        Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.5,
      );
      canvas.restore();
      canvas.drawCircle(points[axis!], 5.5, Paint()..color = accent);
    }
    if (hasDefense) {
      final dc = Offset(size.width * .82, size.height * .85);
      final dp = vertices(dc, direction.defenseValues!, scale * .38);
      canvas.drawPath(
        polygon(dp),
        Paint()..color = clay.withValues(alpha: .12),
      );
      canvas.drawPath(
        polygon(dp),
        Paint()
          ..color = clay
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3,
      );
      if (axis != null && direction.attributions.any((a) => a.axis == axis)) {
        final start = dc - Offset(scale * 1.5, 0);
        final end = points[axis!];
        final connector = Path()
          ..moveTo(start.dx, start.dy)
          ..quadraticBezierTo(
            end.dx + scale * 2,
            start.dy - scale,
            end.dx,
            end.dy,
          );
        canvas.drawPath(
          connector,
          Paint()
            ..color = clay.withValues(alpha: .7)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.3,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_SignaturePainter old) =>
      old.direction != direction ||
      old.axis != axis ||
      old.progress != progress ||
      old.teal != teal ||
      old.clay != clay ||
      old.neutral != neutral;
}
