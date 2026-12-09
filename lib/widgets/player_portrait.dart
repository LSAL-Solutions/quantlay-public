import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'team_identity_mark.dart';
import 'meaningful_shapes.dart';

/// Original headshots on neutral site grounds. Team identity occupies a small
/// ring/bar; probability uses the chart accent. Photographs are never recolored.
class PlayerPortrait extends StatelessWidget {
  const PlayerPortrait({
    super.key,
    required this.name,
    required this.teamCode,
    this.image,
    this.position,
    this.chance,
    this.muted = false,
    this.selected = false,
    this.framed = true,
    this.number,
    this.variation = 0,
    this.background,
    this.imageHeight,
    this.padding = const EdgeInsets.fromLTRB(10, 12, 10, 0),
  });
  final String name, teamCode;
  final String? image, number, position;
  final double? chance;
  final bool muted, selected, framed;
  final int variation;
  final Color? background;
  final double? imageHeight;
  final EdgeInsets padding;

  static String initials(String name) => name
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .take(2)
      .map((part) => part[0])
      .join();

  @override
  Widget build(BuildContext context) {
    final colors = PlayerPortraitColors.of(
      context,
      teamCode,
      muted: muted,
      variation: variation,
    );
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, bounds) {
          final corners = framed
              ? playerCardCorners(bounds.maxWidth)
              : BorderRadius.zero;
          Widget fallback() => Center(
            child: QIdentityMark(
              label: name,
              initials: number ?? initials(name),
              role: position,
              size: math.min(bounds.maxWidth * .6, bounds.maxHeight * .6),
            ),
          );
          final photo = Padding(
            padding: padding,
            child: image == null
                ? fallback()
                : Image.asset(
                    image!,
                    fit: BoxFit.contain,
                    alignment: Alignment.bottomCenter,
                    excludeFromSemantics: true,
                    errorBuilder: (_, _, _) => fallback(),
                  ),
          );
          return CustomPaint(
            foregroundPainter: framed
                ? PortraitProbabilityArc(chance, colors.arc, corners)
                : null,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Only the ground follows the frame. The image is never clipped.
                ClipRRect(
                  borderRadius: corners,
                  child: ColoredBox(color: background ?? colors.tint),
                ),
                if (imageHeight == null)
                  photo
                else
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: SizedBox(
                      height: imageHeight,
                      width: double.infinity,
                      child: photo,
                    ),
                  ),
                if (bounds.biggest.shortestSide <= 56)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: QTeamIdentityScope.ink(
                              context,
                              teamCode,
                              background: background ?? colors.tint,
                            ),
                            width: QuantlayTeamColorTheme.of(context).ringWidth,
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  PositionedDirectional(
                    bottom: context.qlSpacing.vertical(QSpace.tight),
                    end: context.qlSpacing.horizontal(QSpace.tight),
                    child: QTeamIdentityBar(
                      teamCode: teamCode,
                      background: background ?? colors.tint,
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class PlayerPortraitColors {
  const PlayerPortraitColors(this.tint, this.ink, this.arc);
  final Color tint, ink, arc;
  factory PlayerPortraitColors.of(
    BuildContext context,
    String code, {
    bool muted = false,
    int variation = 0,
  }) {
    // Legacy callers keep this API; every player now resolves the same site
    // surface and data accent. Neither team nor row parity changes a field.
    return PlayerPortraitColors(
      QuantlaySurfaces.of(context).well,
      context.qlScheme.onSurface,
      QuantlayChartTheme.of(context).accent,
    );
  }
}

Color playerPortraitMarker(BuildContext context) =>
    QuantlayChartTheme.of(context).accent;

/// The portrait card owns the arch; photographs retain their source shape.
BorderRadius playerCardCorners(double width) =>
    BorderRadius.vertical(top: Radius.circular(width / 2), bottom: Radius.zero);

/// The probability traces the upper frame, clear of the original headshot.
class PortraitProbabilityArc extends CustomPainter {
  const PortraitProbabilityArc(this.chance, this.color, this.corners);
  final double? chance;
  final Color color;
  final BorderRadius corners;
  @override
  void paint(Canvas canvas, Size size) {
    if (chance == null || !chance!.isFinite || chance! <= 0 || size.width < 8) {
      return;
    }
    final left = math.min(corners.topLeft.x, size.width / 2);
    final right = math.min(corners.topRight.x, size.width / 2);
    final frame = Path()
      ..moveTo(2, math.max(2, left))
      ..arcToPoint(
        Offset(math.max(2, left), 2),
        radius: Radius.circular(math.max(0, left - 2)),
      )
      ..lineTo(size.width - math.max(2, right), 2)
      ..arcToPoint(
        Offset(size.width - 2, math.max(2, right)),
        radius: Radius.circular(math.max(0, right - 2)),
      );
    final metric = frame.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * chance!.clamp(0, 1)),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(PortraitProbabilityArc old) =>
      old.chance != chance || old.color != color || old.corners != corners;
}
