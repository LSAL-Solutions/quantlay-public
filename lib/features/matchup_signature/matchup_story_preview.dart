import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme.dart';
import 'matchup_controls.dart';

/// Deliberate illustration of the future interaction, never a forecast record.
/// The drawing has its own Cartesian points: it is not the nine saved input
/// weights, a tensor projection, or an attribution reconstructed from outcomes.
class MatchupStoryPreview extends StatefulWidget {
  const MatchupStoryPreview({
    super.key,
    required this.homeCode,
    required this.awayCode,
    required this.home,
    required this.away,
    this.active = true,
    this.onContentChanged,
  });
  final String homeCode, awayCode, home, away;
  final bool active;
  final VoidCallback? onContentChanged;

  @override
  State<MatchupStoryPreview> createState() => _MatchupStoryPreviewState();
}

class _MatchupStoryPreviewState extends State<MatchupStoryPreview>
    with SingleTickerProviderStateMixin {
  bool homeAttack = true;
  final choices = <bool, int>{true: 0, false: 0};
  late final replay = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 640),
    value: 1,
  );

  @override
  void didUpdateWidget(MatchupStoryPreview old) {
    super.didUpdateWidget(old);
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

  @override
  Widget build(BuildContext context) {
    final selected = choices[homeAttack]!;
    final mechanism = _mechanisms[selected];
    final offense = homeAttack ? widget.home : widget.away;
    final defense = homeAttack ? widget.away : widget.home;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 28,
      children: [
        Text(
          'Where each defense changes the opposing attack.',
          style: context.qlType.finding,
        ),
        Text(
          'Illustrative preview · not a ${widget.awayCode}–${widget.homeCode} forecast',
          key: const ValueKey('matchup-preview-label'),
          style: context.qlText.labelMedium,
        ),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final home in [true, false])
              MatchupDirectionChoice(
                label:
                    '${home ? widget.homeCode : widget.awayCode} offense vs ${home ? widget.awayCode : widget.homeCode} defense',
                selected: homeAttack == home,
                onSelected: () {
                  setState(() {
                    homeAttack = home;
                    replay.stop();
                    replay.value = 1;
                  });
                  widget.onContentChanged?.call();
                },
              ),
          ],
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 20,
          runSpacing: 12,
          children: [
            Wrap(
              spacing: 24,
              runSpacing: 12,
              children: [
                _StoryLegend(
                  'Reference attack',
                  context.qlScheme.onSurfaceVariant,
                  dashed: true,
                ),
                _StoryLegend('In this matchup', context.qlScheme.primary),
              ],
            ),
            TextButton(
              onPressed: () {
                if (MediaQuery.disableAnimationsOf(context)) {
                  replay.value = 1;
                } else {
                  replay.forward(from: 0);
                }
              },
              child: Text(
                'Replay change',
                style: context.qlText.bodyLarge!.copyWith(
                  decoration: TextDecoration.underline,
                  decorationColor: context.qlScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide =
                constraints.maxWidth >= 600 &&
                MediaQuery.textScalerOf(context).scale(1) <= 1.35;
            final height = wide
                ? (constraints.maxWidth * .50).clamp(340.0, 520.0)
                : (constraints.maxWidth * 1.22).clamp(270.0, 460.0);
            return Column(
              spacing: 16,
              children: [
                if (!wide)
                  Text('$offense offense', style: context.qlText.titleMedium),
                AnimatedBuilder(
                  animation: replay,
                  builder: (context, _) => Semantics(
                    image: true,
                    label:
                        'Illustrative comparison: $offense offense and $defense defense. ${mechanism.name}: ${mechanism.headline} Fictional geometry, not a forecast.',
                    child: SizedBox(
                      key: const ValueKey('matchup-story-scene'),
                      height: height,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: _StoryPainter(
                          away: !homeAttack,
                          mechanism: selected,
                          progress: replay.value,
                          wide: wide,
                          teal: context.qlScheme.primary,
                          clay: Theme.of(context).brightness == Brightness.dark
                              ? QuantlayColors.scenarioAccent
                              : context.qlScheme.tertiary,
                          olive: Theme.of(context).brightness == Brightness.dark
                              ? QuantlayColors.forecastReference
                              : QuantlayColors.forest,
                          neutral: context.qlScheme.onSurfaceVariant,
                        ),
                        child: wide
                            ? Stack(
                                children: [
                                  Positioned(
                                    left:
                                        constraints.maxWidth *
                                            (.04 +
                                                .62 *
                                                    (homeAttack
                                                            ? _StoryPainter.home
                                                            : _StoryPainter
                                                                  .visitor)[mechanism
                                                            .region[1]]
                                                        .dx) +
                                        12,
                                    top:
                                        height *
                                            .90 *
                                            (homeAttack
                                                    ? _StoryPainter.home
                                                    : _StoryPainter
                                                          .visitor)[mechanism
                                                    .region[1]]
                                                .dy -
                                        30,
                                    child: Text(
                                      selected == 2
                                          ? 'Shifted space'
                                          : 'Less room',
                                      style: context.qlText.bodyMedium,
                                    ),
                                  ),
                                  Positioned(
                                    left: 0,
                                    bottom: 0,
                                    width: constraints.maxWidth * .65,
                                    child: Text(
                                      '$offense offense',
                                      textAlign: TextAlign.center,
                                      style: context.qlText.titleMedium,
                                    ),
                                  ),
                                  Positioned(
                                    left: constraints.maxWidth * .72,
                                    width: constraints.maxWidth * .28,
                                    top: height * .24,
                                    child: Text(
                                      mechanism.name,
                                      textAlign: TextAlign.center,
                                      style: context.qlText.bodyLarge,
                                    ),
                                  ),
                                  Positioned(
                                    left: constraints.maxWidth * .72,
                                    width: constraints.maxWidth * .28,
                                    top: height * .73,
                                    child: Text(
                                      '$defense defense',
                                      textAlign: TextAlign.center,
                                      style: context.qlText.bodyMedium,
                                    ),
                                  ),
                                ],
                              )
                            : null,
                      ),
                    ),
                  ),
                ),
                if (!wide)
                  Text(
                    '${mechanism.name} · $defense defense',
                    textAlign: TextAlign.center,
                    style: context.qlText.bodyLarge,
                  ),
              ],
            );
          },
        ),
        Text(
          'The reference stays visible. The highlighted region shows the selected change.',
          textAlign: TextAlign.center,
          style: context.qlText.bodyMedium,
        ),
        const Divider(height: 1),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns =
                constraints.maxWidth >=
                    560 * MediaQuery.textScalerOf(context).scale(1)
                ? 3
                : 1;
            return Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                for (var i = 0; i < _mechanisms.length; i++)
                  SizedBox(
                    width:
                        (constraints.maxWidth - 12 * (columns - 1)) / columns,
                    child: Semantics(
                      selected: selected == i,
                      child: TextButton(
                        key: ValueKey('story-mechanism-$i'),
                        onPressed: () {
                          setState(() => choices[homeAttack] = i);
                          widget.onContentChanged?.call();
                        },
                        style: TextButton.styleFrom(
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.all(20),
                          minimumSize: const Size(48, 100),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          backgroundColor: selected == i
                              ? context.qlScheme.primary.withValues(alpha: .13)
                              : Colors.transparent,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 10,
                          children: [
                            Text(
                              _mechanisms[i].name,
                              style: context.qlText.bodyMedium,
                            ),
                            Text(
                              _mechanisms[i].detail,
                              style: context.qlText.bodyLarge!.copyWith(
                                color: selected == i
                                    ? context.qlScheme.primary
                                    : context.qlScheme.onSurface,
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
        Text(
          mechanism.headline,
          key: const ValueKey('story-explanation-headline'),
          style: context.qlText.headlineMedium,
        ),
        Text(mechanism.explanation, style: context.qlText.bodyLarge),
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Text(
            'Example mechanisms and geometry. No model attribution or new simulation.',
            style: context.qlText.bodySmall,
          ),
        ),
      ],
    );
  }
}

class _Mechanism {
  const _Mechanism(
    this.name,
    this.detail,
    this.headline,
    this.explanation,
    this.region,
  );
  final String name, detail, headline, explanation;
  final List<int> region;
}

const _mechanisms = [
  _Mechanism(
    'Pass rush',
    'Longer routes',
    'Less room for the deep ball.',
    'Example mechanism: pressure takes time away from longer routes, pulling this part of the attack inward.',
    [1, 2, 3],
  ),
  _Mechanism(
    'Coverage',
    'Middle windows',
    'Tighter windows over the middle.',
    'Example mechanism: coverage compresses the intermediate passing area. The rest of the matchup shape stays visible.',
    [3, 4, 5],
  ),
  _Mechanism(
    'Run front',
    'Outside space',
    'A different route to the outside.',
    'Example mechanism: the defensive front closes an inside lane and shifts the available space toward the edge.',
    [5, 6, 7],
  ),
];

class _StoryLegend extends StatelessWidget {
  const _StoryLegend(this.text, this.color, {this.dashed = false});
  final String text;
  final Color color;
  final bool dashed;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(dashed ? '– – –  ' : '━━  ', style: TextStyle(color: color)),
      Flexible(child: Text(text, style: context.qlText.bodyMedium)),
    ],
  );
}

class _StoryPainter extends CustomPainter {
  const _StoryPainter({
    required this.away,
    required this.mechanism,
    required this.progress,
    required this.wide,
    required this.teal,
    required this.clay,
    required this.olive,
    required this.neutral,
  });
  final bool away, wide;
  final int mechanism;
  final double progress;
  final Color teal, clay, olive, neutral;

  // Deliberately drawn Cartesian study coordinates, entirely separate from
  // source data. Selection never changes the conditioned body: only its region.
  static const reference = [
    Offset(.28, .05),
    Offset(.63, .04),
    Offset(.85, .28),
    Offset(.89, .55),
    Offset(.70, .88),
    Offset(.39, .95),
    Offset(.10, .82),
    Offset(.08, .50),
    Offset(.23, .30),
    Offset(.16, .17),
  ];
  static const home = [
    Offset(.28, .05),
    Offset(.56, .13),
    Offset(.72, .35),
    Offset(.84, .55),
    Offset(.66, .80),
    Offset(.37, .89),
    Offset(.08, .81),
    Offset(.065, .49),
    Offset(.215, .32),
    Offset(.17, .175),
  ];
  static const visitor = [
    Offset(.28, .05),
    Offset(.58, .11),
    Offset(.76, .31),
    Offset(.84, .55),
    Offset(.63, .76),
    Offset(.37, .88),
    Offset(.085, .84),
    Offset(.07, .50),
    Offset(.205, .33),
    Offset(.17, .175),
  ];

  Path polygon(List<Offset> points) => Path()..addPolygon(points, true);
  void dashed(Canvas canvas, Path path, Paint paint) {
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 13) {
        canvas.drawPath(m.extractPath(d, math.min(d + 7, m.length)), paint);
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = wide
        ? Rect.fromLTWH(
            size.width * .04,
            0,
            size.width * .62,
            size.height * .90,
          )
        : Rect.fromLTWH(0, 0, size.width, size.height * .76);
    Offset project(Offset p) =>
        Offset(rect.left + p.dx * rect.width, rect.top + p.dy * rect.height);
    final t = Curves.easeOutCubic.transform(progress);
    final base = reference.map(project).toList();
    final current = List.generate(
      reference.length,
      (i) => project(Offset.lerp(reference[i], (away ? visitor : home)[i], t)!),
    );
    final body = polygon(current), baseline = polygon(base);
    canvas.drawPath(body, Paint()..color = teal.withValues(alpha: .10));
    final region = _mechanisms[mechanism].region;
    final mask = polygon([
      ...region.map((i) => base[i]),
      ...region.reversed.map((i) => current[i]),
    ]);
    canvas.save();
    canvas.clipPath(mask);
    canvas.drawPath(
      Path.combine(PathOperation.difference, baseline, body),
      Paint()..color = clay.withValues(alpha: .32),
    );
    canvas.drawPath(
      Path.combine(PathOperation.difference, body, baseline),
      Paint()..color = teal.withValues(alpha: .26),
    );
    canvas.restore();
    dashed(
      canvas,
      baseline,
      Paint()
        ..color = neutral.withValues(alpha: .65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
    canvas.drawPath(
      body,
      Paint()
        ..color = teal
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8,
    );
    final edge = Path()
      ..moveTo(current[region.first].dx, current[region.first].dy);
    for (final i in region.skip(1)) {
      edge.lineTo(current[i].dx, current[i].dy);
    }
    canvas.drawPath(
      edge,
      Paint()
        ..color = clay
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5
        ..strokeCap = StrokeCap.round,
    );
    final target = current[region[1]];
    canvas.drawCircle(target, 5, Paint()..color = clay);
    final dc = Offset(
      size.width * (wide ? .86 : .84),
      size.height * (wide ? .51 : .87),
    );
    final radius = wide
        ? math.min(size.width * .07, size.height * .15)
        : size.width * .09;
    final defense = polygon([
      for (var i = 0; i < 7; i++)
        dc +
            Offset(
                  math.cos(-math.pi / 2 + i * math.pi * 2 / 7),
                  math.sin(-math.pi / 2 + i * math.pi * 2 / 7),
                ) *
                radius *
                (i.isEven ? 1 : .91),
    ]);
    canvas.drawPath(defense, Paint()..color = olive.withValues(alpha: .06));
    canvas.drawPath(
      defense,
      Paint()
        ..color = olive
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9,
    );
    final start = dc - Offset(radius * 1.25, 0);
    final c1 = mechanism == 2
        ? Offset(start.dx - size.width * .07, size.height * .99)
        : Offset(start.dx - size.width * .08, target.dy);
    final c2 = mechanism == 2
        ? target + Offset(size.width * .18, size.height * .15)
        : target + Offset(size.width * .16, 0);
    final arrowEnd = target + (c2 - target) / (c2 - target).distance * 10;
    final connector = Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, arrowEnd.dx, arrowEnd.dy);
    final stroke = Paint()
      ..color = clay
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawPath(connector, stroke);
    final angle = math.atan2((c2 - arrowEnd).dy, (c2 - arrowEnd).dx);
    final tip = Path()
      ..moveTo(
        arrowEnd.dx + 8 * math.cos(angle - .5),
        arrowEnd.dy + 8 * math.sin(angle - .5),
      )
      ..lineTo(arrowEnd.dx, arrowEnd.dy)
      ..lineTo(
        arrowEnd.dx + 8 * math.cos(angle + .5),
        arrowEnd.dy + 8 * math.sin(angle + .5),
      );
    canvas.drawPath(tip, stroke);
  }

  @override
  bool shouldRepaint(_StoryPainter old) =>
      old.away != away ||
      old.mechanism != mechanism ||
      old.progress != progress ||
      old.wide != wide ||
      old.teal != teal ||
      old.clay != clay ||
      old.olive != olive ||
      old.neutral != neutral;
}
