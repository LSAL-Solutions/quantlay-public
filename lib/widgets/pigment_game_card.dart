import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;

import '../features/explorer/explorer_bundle.dart';
import '../features/explorer/side_paths.dart';
import '../features/live/live_feed.dart';
import '../theme.dart';
import 'final_score.dart';
import '../model/team_media.dart';

/// Forced poses are used only by the design study. Product cards respond to
/// pointer, keyboard focus and press through the same component.
enum PigmentCardPose { rest, hover, pressed }

@immutable
class SavedGameSplit {
  SavedGameSplit(ExplorerBundle bundle)
    : away = bundle.countFor(ExplorerQuestion.awayWin),
      home = bundle.countFor(ExplorerQuestion.homeWin),
      total = bundle.populationCount;
  final int away, home, total;
  int get ties => total - away - home;
  String percentage(int count) =>
      '${(100 * count / total).toStringAsFixed(1)}%';
}

/// A scoped finish for the game row. Existing hero pigments and earlier
/// explorations keep their own palette. No white/grey overlay is applied.
@immutable
class GameCardPigment {
  const GameCardPigment(this.field, this.ink);
  final Color field, ink;

  /// The colours themselves live with the theme ([QuantlayTeamFields]), where
  /// the team-against-team bars read them too.
  factory GameCardPigment.forCode(String code) =>
      GameCardPigment._of(QuantlayTeamFields.forCode(code));

  factory GameCardPigment._of(QuantlayTeamField f) =>
      GameCardPigment(f.field, f.ink);

  /// How far apart, in RGB, two teams' fields must sit to read as two
  /// colours ([QuantlayTeamFields.apart]).
  static const apart = QuantlayTeamFields.apart;

  /// The two teams' fields for one game ([QuantlayTeamFields.pair]).
  static ({GameCardPigment away, GameCardPigment home}) pair(
    String away,
    String home,
  ) {
    final p = QuantlayTeamFields.pair(away, home);
    return (away: GameCardPigment._of(p.away), home: GameCardPigment._of(p.home));
  }

  /// A field toned from [base] ([QuantlayTeamFields.fromColor]).
  factory GameCardPigment.fromColor(Color base, {Color? deeper}) =>
      GameCardPigment._of(QuantlayTeamFields.fromColor(base, deeper: deeper));
}

class PigmentGameCard extends StatefulWidget {
  const PigmentGameCard({
    super.key,
    required this.bundle,
    required this.onOpen,
    this.selected = false,
    this.pose,
    this.score,
    this.exampleLive = false,
    this.compact = false,
    this.railTreatment = false,
    this.preview = false,
    this.captionWidth,
    this.mediaExtent,
  });
  final ExplorerBundle bundle;
  final VoidCallback? onOpen;
  final bool selected, exampleLive, compact, railTreatment, preview;
  final PigmentCardPose? pose;
  final LiveScore? score;
  final double? captionWidth, mediaExtent;

  static const contentInset = 4.0;

  static double mediaHeight(BuildContext context, {bool compact = false}) =>
      (compact ? 128 : 160) +
      20 * (MediaQuery.textScalerOf(context).scale(1) - 1);

  @override
  State<PigmentGameCard> createState() => _PigmentGameCardState();
}

class _PigmentGameCardState extends State<PigmentGameCard> {
  bool hover = false, focused = false, pressed = false;
  final focusNode = FocusNode(debugLabel: 'Saved game card');

  @override
  void dispose() {
    focusNode.dispose();
    super.dispose();
  }

  late SavedGameSplit split = SavedGameSplit(widget.bundle);

  @override
  void didUpdateWidget(covariant PigmentGameCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bundle.snapshotKey != widget.bundle.snapshotKey) {
      split = SavedGameSplit(widget.bundle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.bundle, text = context.qlText, scheme = context.qlScheme;
    final away = GameCardPigment.forCode(b.awayCode);
    final home = GameCardPigment.forCode(b.homeCode);
    final down =
        !widget.railTreatment &&
        (widget.pose == PigmentCardPose.pressed ||
            (widget.pose == null && pressed));
    final reveal =
        !widget.railTreatment &&
        (widget.pose == PigmentCardPose.hover ||
            (widget.pose == null && (hover || focused)));
    final reduced =
        MediaQuery.disableAnimationsOf(context) ||
        WidgetsBinding
            .instance
            .platformDispatcher
            .accessibilityFeatures
            .reduceMotion;
    final score = widget.score;
    // A score must match the saved game; it never replaces forecast counts.
    final matchingScore =
        score != null &&
        score.gameId == b.member.gameId &&
        score.season == b.season &&
        score.away == b.awayCode &&
        score.home == b.homeCode;
    final live = matchingScore && score.phase == GamePhase.live;
    final over = matchingScore && score.phase == GamePhase.finalScore;
    final scoreLabel = matchingScore
        ? '${widget.exampleLive ? 'Example · ' : ''}'
              '${live
                  ? 'Live · '
                  : score.phase == GamePhase.pregame
                  ? 'Upcoming · '
                  : score.phase == GamePhase.finalScore
                  ? 'Result · '
                  : ''}${score.status}'
              '${score.awayScore == null ? '' : ' · ${score.awayScore}–${score.homeScore}'}'
        : 'Saved ${b.dateLabel}';
    final summary =
        '${b.awayCode} ${split.percentage(split.away)} · '
        '${b.homeCode} ${split.percentage(split.home)}';
    final label =
        'Explore game: ${b.title}. Saved forecast, '
        '${b.away} wins ${split.percentage(split.away)}, '
        '${b.home} wins ${split.percentage(split.home)}, '
        'draw ${split.percentage(split.ties)}. '
        '${grouped(split.total)} saved simulations. $scoreLabel';

    final labelInk = scheme.onSurfaceVariant;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(
            end: widget.railTreatment
                ? (hover || focused || pressed ? 1 : 0)
                : (reveal ? 1 : 0),
          ),
          duration: reduced
              ? Duration.zero
              : widget.railTreatment
              ? QuantlayCarouselTheme.duration
              : Durations.medium1,
          curve: widget.railTreatment
              ? QuantlayCarouselTheme.curve
              : QuantlayMotion.standardCurve,
          builder: (context, openness, _) => TweenAnimationBuilder<double>(
            tween: Tween(end: down ? 1 : 0),
            duration: reduced ? Duration.zero : Durations.short3,
            curve: QuantlayMotion.standardCurve,
            builder: (context, press, _) => SizedBox(
              height:
                  widget.mediaExtent ??
                  PigmentGameCard.mediaHeight(context, compact: widget.compact),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = Size(
                    constraints.maxWidth,
                    constraints.maxHeight,
                  );
                  final (left, right) = BrushedMatchupPainter.panels(
                    size,
                    split,
                    widget.railTreatment ? 0 : openness,
                  );
                  return CustomPaint(
                    key: ValueKey('pigment-field-${b.member.gameId}'),
                    painter: BrushedMatchupPainter(
                      bundle: b,
                      split: split,
                      away: away.field,
                      home: home.field,
                      background: scheme.surface,
                      pathInk: scheme.primary,
                      neutral: scheme.outlineVariant,
                      tactile: QuantlayTactile.fromScheme(scheme),
                      // Focus and selection only: a game in play is told by
                      // its pip and clock, never an outline.
                      outline:
                          !widget.railTreatment && (focused || widget.selected)
                          ? scheme.primary
                          : null,
                      openness: widget.railTreatment ? 0 : openness,
                      pressed: press,
                      railCorners: widget.railTreatment
                          ? BorderRadius.lerp(
                              QuantlayCarouselTheme.corners(
                                size.width,
                                selected: widget.selected,
                              ),
                              QuantlayCarouselTheme.corners(
                                size.width,
                                selected: widget.selected,
                                engaged: true,
                              ),
                              openness,
                            )
                          : null,
                      railEdge:
                          widget.railTreatment &&
                              (widget.selected || hover || focused || pressed)
                          ? QuantlayCarouselTheme.of(context).edge
                          : null,
                      railFocus: widget.railTreatment && (focused || pressed),
                    ),
                    child: Stack(
                      children: [
                        for (final (rect, code, ink) in [
                          (left, b.awayCode, away.ink),
                          (right, b.homeCode, home.ink),
                        ])
                          Positioned.fromRect(
                            rect: rect,
                            child: Center(
                              child: Column(
                                key: ValueKey('pigment-lockup-$code'),
                                mainAxisSize: MainAxisSize.min,
                                spacing: 8,
                                children: [
                                  SizedBox(
                                    key: ValueKey('pigment-logo-$code'),
                                    width: math.max(
                                      0,
                                      math.min(72, rect.width - 24),
                                    ),
                                    height: 64,
                                    child: _TeamLogo(code: code, ink: ink, extent: 64),
                                  ),
                                  if (!widget.preview || rect.width >= 80)
                                    Text(
                                      code,
                                      textAlign: TextAlign.center,
                                      style: text.labelLarge!.copyWith(
                                        color: ink,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        ExcludeSemantics(
          excluding: widget.preview,
          child: Opacity(
            opacity: widget.preview ? 0 : 1,
            child: OverflowBox(
              alignment: Alignment.topLeft,
              fit: OverflowBoxFit.deferToChild,
              minWidth: widget.captionWidth,
              maxWidth: widget.captionWidth,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  PigmentGameCard.contentInset,
                  12,
                  PigmentGameCard.contentInset,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 6,
                  children: [
                    Text(
                      summary,
                      style: QuantlayTypography.number(text.bodySmall!)
                          .copyWith(color: labelInk),
                    ),
                    Text(
                      'Draw ${split.percentage(split.ties)} · ${grouped(split.total)} saved',
                      style: text.bodySmall!.copyWith(color: labelInk),
                    ),
                    Row(
                      children: [
                        if (live) ...[
                          Icon(Icons.circle, size: 8, color: scheme.tertiary),
                          const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: QFinalScoreText(
                            scoreLabel,
                            away: over ? score.awayScore : null,
                            home: over ? score.homeScore : null,
                            style: text.bodySmall!.copyWith(color: labelInk),
                          ),
                        ),
                      ],
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    matchingScore &&
                                            score.phase == GamePhase.finalScore
                                        ? 'Review game'
                                        : 'Explore game',
                                    style: text.labelLarge?.copyWith(
                                      color: labelInk,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(
                                  Icons.arrow_forward,
                                  size: 18,
                                  color: labelInk,
                                ),
                              ],
                            ),
                          ),
                          if (widget.selected)
                            Icon(Icons.check, size: 18, color: scheme.primary),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
    return Semantics(
      button: true,
      enabled: widget.onOpen != null,
      focusable: widget.onOpen != null,
      focused: focused,
      onDidGainAccessibilityFocus: focusNode.requestFocus,
      selected: widget.selected,
      label: label,
      onTap: widget.onOpen,
      child: ExcludeSemantics(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            focusNode: focusNode,
            onTap: widget.onOpen,
            onHover: (value) => setState(() => hover = value),
            onFocusChange: (value) => setState(() => focused = value),
            onHighlightChanged: (value) => setState(() => pressed = value),
            borderRadius: BorderRadius.circular(20),
            splashFactory: NoSplash.splashFactory,
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            child: content,
          ),
        ),
      ),
    );
  }
}

class _TeamLogo extends StatelessWidget {
  const _TeamLogo({required this.code, required this.ink, required this.extent});
  final String code;
  final Color ink;

  /// The most the logo is drawn at, a side of its box.
  final double extent;

  /// Decoded at the crest's own steps (QCrestMark.decodeWidth, which imports
  /// this file): the smallest of 64, 128 or 256 px that covers the drawn
  /// pixels, never the 500 px source, a megabyte a logo on a phone's scroll.
  static int? _decodeWidth(BuildContext context, double extent) {
    final pixels = extent * MediaQuery.devicePixelRatioOf(context);
    for (final step in const [64, 128, 256]) {
      if (pixels <= step) return step;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<TeamMedia>(
    future: TeamMedia.load(),
    initialData: TeamMedia.cached,
    builder: (context, snapshot) {
      final logo = snapshot.data?.logo(code, dark: ink == QuantlayColors.bone);
      final fallback = Icon(
        Icons.sports_football_outlined,
        size: 32,
        color: ink,
      );
      return logo == null
          ? fallback
          : Image.asset(
              logo,
              fit: BoxFit.contain,
              cacheWidth: _decodeWidth(context, extent),
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => fallback,
            );
    },
  );
}

/// The ratio and dataset are immutable through the interaction. The gap is
/// subtracted before laying out the two pigments at their saved proportions;
/// neither team gains area relative to the other when the seam opens.
class BrushedMatchupPainter extends CustomPainter {
  BrushedMatchupPainter({
    required this.bundle,
    required this.split,
    required this.away,
    required this.home,
    required this.background,
    required this.pathInk,
    required this.neutral,
    required this.tactile,
    required this.openness,
    required this.pressed,
    this.outline,
    this.railCorners,
    this.railEdge,
    this.railFocus = false,
    this.awayStrength = 1,
    this.homeStrength = 1,
    this.fieldInset = 3,
  });
  final ExplorerBundle bundle;
  final SavedGameSplit split;
  final Color away, home, background, pathInk, neutral;
  final QuantlayTactile tactile;
  final Color? outline;
  final double openness, pressed, awayStrength, homeStrength, fieldInset;
  final BorderRadius? railCorners;
  final Color? railEdge;
  final bool railFocus;

  static (Rect, Rect) panels(
    Size size,
    SavedGameSplit split,
    double openness, {
    double inset = 3,
  }) {
    final gap = math.min(76.0, size.width * .24) * openness;
    final available = size.width - inset * 2 - gap;
    final left = available * split.away / split.total;
    final right = available * split.home / split.total;
    return (
      Rect.fromLTWH(inset, inset, left, size.height - inset * 2),
      Rect.fromLTWH(
        size.width - inset - right,
        inset,
        right,
        size.height - inset * 2,
      ),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final (left, right) = panels(size, split, openness, inset: fieldInset);
    final outer = 42 - 12 * pressed, inner = 3 + 13 * pressed;
    final bounds =
        railCorners?.toRRect((Offset.zero & size).deflate(fieldInset)) ??
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(fieldInset),
          Radius.circular(outer),
        );
    canvas.save();
    canvas.clipRRect(bounds);
    canvas.drawRRect(bounds, Paint()..color = background);
    if (openness > 0) {
      _paths(
        canvas,
        Rect.fromLTRB(left.right, 18, right.left, size.height - 18),
      );
    } else if (split.ties > 0) {
      canvas.drawRect(
        Rect.fromLTRB(
          left.right,
          fieldInset,
          right.left,
          size.height - fieldInset,
        ),
        Paint()..color = neutral,
      );
    }
    final (restLeft, restRight) = panels(size, split, 0, inset: fieldInset);
    _panel(
      canvas,
      left,
      away,
      true,
      railCorners == null ? outer : 0,
      fieldInset == 0 ? 0 : inner,
      restLeft,
    );
    _panel(
      canvas,
      right,
      home,
      false,
      railCorners == null ? outer : 0,
      fieldInset == 0 ? 0 : inner,
      restRight,
    );
    // Settlement changes the strength of the existing team field, including
    // its texture. The pigments and geometry remain the same.
    if (awayStrength < 1) {
      canvas.drawRect(
        left,
        Paint()..color = background.withValues(alpha: 1 - awayStrength),
      );
    }
    if (homeStrength < 1) {
      canvas.drawRect(
        right,
        Paint()..color = background.withValues(alpha: 1 - homeStrength),
      );
    }
    canvas.restore();
    if (railEdge != null) {
      canvas.drawRRect(
        bounds,
        Paint()
          ..color = railEdge!
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
    if (railFocus) {
      canvas.drawRRect(
        bounds.inflate(2),
        Paint()
          ..color = railEdge ?? pathInk
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
    if (outline != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(.8),
          Radius.circular(outer + 3),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = outline!,
      );
    }
  }

  void _panel(
    Canvas canvas,
    Rect rect,
    Color color,
    bool isAway,
    double outer,
    double inner,
    Rect textureField,
  ) {
    final shape = RRect.fromRectAndCorners(
      rect,
      topLeft: Radius.circular(isAway ? outer : inner),
      bottomLeft: Radius.circular(isAway ? outer : inner),
      topRight: Radius.circular(isAway ? inner : outer),
      bottomRight: Radius.circular(isAway ? inner : outer),
    );
    canvas.save();
    canvas.clipRRect(shape);
    canvas.drawRRect(shape, Paint()..color = color);
    // A repeatable composition per matchup and team, not a new roll on every
    // build. Fixed coordinates keep the brushwork still as the seam opens.
    final identity =
        '${bundle.member.gameId}:${isAway ? bundle.awayCode : bundle.homeCode}';
    final seed = identity.codeUnits.fold<int>(
      17,
      (value, char) => (value * 31 + char) & 0x7fffffff,
    );
    canvas.translate(textureField.left, textureField.top);
    // Same brushed plaster as the player portraits; only the fixed seed varies.
    paintQuantlayTactile(
      canvas,
      textureField.size,
      tactile,
      scale: QuantlayTactile.mediaStrength,
      seed: seed,
    );
    canvas.restore();
  }

  void _paths(Canvas canvas, Rect field) {
    if (field.width < 1 || bundle.paths.isEmpty) return;
    final paths = sidePathPreview(bundle);
    final domain = bundle.domain(ExplorerMetric.margin);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8
      ..color = pathInk.withValues(alpha: .48 * openness);
    canvas.save();
    canvas.clipRect(field);
    for (final p in paths) {
      final line = Path()..addPolygon(sidePathPoints(p, field, domain), false);
      canvas.drawPath(line, pen);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(BrushedMatchupPainter old) =>
      old.bundle.snapshotKey != bundle.snapshotKey ||
      old.openness != openness ||
      old.pressed != pressed ||
      old.away != away ||
      old.home != home ||
      old.awayStrength != awayStrength ||
      old.homeStrength != homeStrength ||
      old.background != background ||
      old.pathInk != pathInk ||
      old.neutral != neutral ||
      old.tactile != tactile ||
      old.outline != outline ||
      old.railCorners != railCorners ||
      old.railEdge != railEdge ||
      old.railFocus != railFocus ||
      old.fieldInset != fieldInset;
}
