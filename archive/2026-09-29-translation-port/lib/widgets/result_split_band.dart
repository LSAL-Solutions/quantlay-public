import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design_system.dart';
import '../features/homepage/week_result.dart';
import '../features/live/live_feed.dart';
import '../features/review/review_data.dart';
import 'pigment_game_card.dart';
import 'team_crest.dart';

/// The two-tone team field of a saved game, split by its saved win chances,
/// with both marks. What happened draws a result with it.
class ResultSplitBand extends StatelessWidget {
  const ResultSplitBand({
    super.key,
    required this.result,
    this.vertical = false,
  });
  final WeekResult result;
  final bool vertical;
  @override
  Widget build(BuildContext context) {
    final b = result.forecast;
    final split = SavedGameSplit(b);
    final upcoming = !result.settled && result.score?.phase != GamePhase.live;
    final awayLoser = result.margin != null && result.margin! > 0;
    final homeLoser = result.margin != null && result.margin! < 0;
    double strength(bool loser) => upcoming
        ? QuantlayCarouselTheme.upcomingStrength
        : loser
        ? QuantlayCarouselTheme.settledLoserStrength
        : 1;
    Color ink(GameCardPigment pigment, bool loser) {
      final ground = Color.lerp(
        context.qlScheme.surface,
        pigment.field,
        strength(loser),
      )!;
      final a = ground.computeLuminance(), b = pigment.ink.computeLuminance();
      return (math.max(a, b) + .05) / (math.min(a, b) + .05) >= 4.5
          ? pigment.ink
          : context.qlScheme.onSurface;
    }

    final a = GameCardPigment.forCode(b.awayCode),
        h = GameCardPigment.forCode(b.homeCode);
    return Semantics(
      label:
          '${result.verified ? 'Pregame' : 'Saved forecast'} split: '
          '${b.awayCode} ${split.percentage(split.away)}, '
          '${b.homeCode} ${split.percentage(split.home)}, draw ${split.percentage(split.ties)}.',
      child: LayoutBuilder(
        builder: (context, box) {
          final size = vertical
              ? Size(box.maxHeight, box.maxWidth)
              : box.biggest;
          final panels = BrushedMatchupPainter.panels(
            size,
            split,
            0,
            inset: QuantlayCarouselTheme.resultFieldInset,
          );
          Rect orient(Rect rect) => vertical
              ? Rect.fromLTWH(
                  box.maxWidth - rect.bottom,
                  rect.left,
                  rect.height,
                  rect.width,
                )
              : rect;
          return Stack(
            children: [
              Positioned.fill(
                child: RotatedBox(
                  quarterTurns: vertical ? 1 : 0,
                  child: CustomPaint(
                    painter: BrushedMatchupPainter(
                      bundle: b,
                      split: split,
                      away: a.field,
                      home: h.field,
                      background: context.qlScheme.surface,
                      pathInk: context.qlScheme.primary,
                      neutral: context.qlScheme.outlineVariant,
                      tactile: QuantlayTactile.fromScheme(context.qlScheme),
                      openness: 0,
                      pressed: 0,
                      railCorners: BorderRadius.zero,
                      fieldInset: QuantlayCarouselTheme.resultFieldInset,
                      awayStrength: strength(awayLoser),
                      homeStrength: strength(homeLoser),
                    ),
                  ),
                ),
              ),
              for (final (code, pigment, loser, panel) in [
                (b.awayCode, a, awayLoser, panels.$1),
                (b.homeCode, h, homeLoser, panels.$2),
              ])
                Positioned.fromRect(
                  rect: orient(panel),
                  child: LayoutBuilder(
                    builder: (context, room) {
                      final textHeight =
                          MediaQuery.textScalerOf(context)
                              .scale(QuantlayCarouselTheme.resultTeamLabel) *
                          1.2;
                      final labelFits =
                          room.maxHeight >=
                              math.max(
                                QuantlayCarouselTheme.resultLabelMinimum,
                                textHeight + 8,
                              ) &&
                          room.maxWidth >=
                              math.max(
                                30,
                                textHeight / 1.2 * .65 * code.length + 8,
                              );
                      final markFits =
                          labelFits &&
                          room.maxHeight >=
                              math.max(
                                QuantlayCarouselTheme.resultMarkMinimum,
                                textHeight +
                                    QuantlayCarouselTheme.resultTeamMark +
                                    5,
                              ) &&
                          room.maxWidth >= 34;
                      return Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 5,
                          children: [
                            if (markFits)
                              Opacity(
                                opacity: loser
                                    ? QuantlayCarouselTheme.loserMarkStrength
                                    : upcoming
                                    ? QuantlayCarouselTheme.upcomingStrength
                                    : QuantlayCarouselTheme.winnerMarkStrength,
                                child: QTeamCrest(
                                  code,
                                  size: QuantlayCarouselTheme.resultTeamMark,
                                  onField: true,
                                  ink: ink(pigment, loser),
                                ),
                              ),
                            if (labelFits)
                              Text(
                                code,
                                style: context.qlType.teamAbbreviation.copyWith(
                                  color: ink(pigment, loser),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// The saved distribution as a small bar field with the final's tick.
class MiniDistribution extends CustomPainter {
  MiniDistribution(this.distribution, this.actual, this.neutral, this.clay);
  final ReviewDistribution distribution;
  final int actual;
  final Color neutral, clay;
  @override
  void paint(Canvas canvas, Size size) {
    final low = math.min(distribution.min, actual),
        high = math.max(distribution.max, actual);
    final bins = List.filled(28, 0);
    int index(int value) =>
        ((value - low) / math.max(1, high - low) * 28).floor().clamp(0, 27);
    for (final m in distribution.mass) {
      bins[index(m.value)] += m.count;
    }
    final peak = bins.reduce(math.max), width = size.width / bins.length;
    for (var i = 0; i < bins.length; i++) {
      final height = math.max(
        i == index(actual) ? 3.0 : 1.0,
        bins[i] / math.max(1, peak) * size.height,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            i * width,
            size.height - height,
            math.max(1, width - 2),
            height,
          ),
          const Radius.circular(1),
        ),
        Paint()..color = i == index(actual) ? clay : neutral,
      );
    }
  }

  @override
  bool shouldRepaint(MiniDistribution old) =>
      old.distribution != distribution ||
      old.actual != actual ||
      old.neutral != neutral ||
      old.clay != clay;
}
