import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Who wins as one soft bar (owner 2026-10-05, the Mobile Refined board's
/// "Chiefs 59 · 41 Raiders"): a 12 px pill split by the two teams' own
/// colours, a hair of the card between them, a tie (when there is one) in
/// the card's quiet tone between. [grow] runs each side out from its own
/// end, 0 to 1, as the board's card counts in.
class TeamSplitBar extends StatelessWidget {
  const TeamSplitBar({
    super.key,
    required this.away,
    required this.home,
    required this.awayColor,
    required this.homeColor,
    this.tie = 0,
    this.grow = 1,
    this.height,
  });
  final num away, home, tie;
  final Color awayColor, homeColor;
  final double grow;

  /// The pill's thickness; the bar tokens' [QuantlayBarTokens.pill] without.
  final double? height;

  /// The two teams' bar colours ([QuantlayBarTokens.teamPair]).
  static (Color, Color) colors(String away, String home) =>
      QuantlayBarTokens.teamPair(away, home);

  @override
  Widget build(BuildContext context) {
    final bars = QuantlayBarTokens.of(context);
    return ExcludeSemantics(
      child: SizedBox(
        height: height ?? bars.pill,
        child: CustomPaint(
          painter: _SplitPainter(
            gap: bars.gap,
            away: away.toDouble(),
            home: home.toDouble(),
            tie: tie.toDouble(),
            awayColor: awayColor,
            homeColor: homeColor,
            tieColor: context.qlScheme.outlineVariant,
            track: bars.track,
            grow: grow.clamp(0.0, 1.0),
          ),
        ),
      ),
    );
  }
}

class _SplitPainter extends CustomPainter {
  _SplitPainter({
    required this.away,
    required this.home,
    required this.tie,
    required this.awayColor,
    required this.homeColor,
    required this.tieColor,
    required this.track,
    required this.grow,
    required this.gap,
  });
  final double away, home, tie, grow;
  final Color awayColor, homeColor, tieColor, track;

  /// The hair of card between the parts.
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final pill = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height / 2),
    );
    canvas
      ..save()
      ..clipRRect(pill)
      ..drawRRect(pill, Paint()..color = track);
    final total = math.max(1.0, away + tie + home);
    final parts = (tie > 0 ? 2 : 1) * gap;
    final room = math.max(0.0, size.width - parts);
    final a = room * away / total, t = room * tie / total;
    final h = room * home / total;
    // Away runs out from the left end, home from the right; the tie holds
    // its place between them.
    canvas.drawRect(
      Rect.fromLTWH(0, 0, a * grow, size.height),
      Paint()..color = awayColor,
    );
    if (t > 0) {
      canvas.drawRect(
        Rect.fromLTWH(a + gap, 0, t, size.height),
        Paint()..color = tieColor.withValues(alpha: grow),
      );
    }
    canvas.drawRect(
      Rect.fromLTWH(size.width - h * grow, 0, h * grow, size.height),
      Paint()..color = homeColor,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SplitPainter old) =>
      old.away != away ||
      old.home != home ||
      old.tie != tie ||
      old.grow != grow ||
      old.awayColor != awayColor ||
      old.homeColor != homeColor ||
      old.tieColor != tieColor ||
      old.track != track ||
      old.gap != gap;
}
