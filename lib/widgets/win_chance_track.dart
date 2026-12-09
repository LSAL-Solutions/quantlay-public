import 'package:flutter/material.dart';

import '../theme.dart';
import 'team_identity_mark.dart';

/// A probability track with explicit seams for the split and the tie; the
/// numerical reading remains visible above it. The track stays neutral;
/// team identity is confined to its small caps, with local pair separation.
class QWinChanceTrack extends StatelessWidget {
  const QWinChanceTrack({
    super.key,
    required this.away,
    required this.home,
    required this.ties,
    required this.awayLabel,
    required this.homeLabel,
    required this.awayColor,
    required this.homeColor,
    this.showLabels = true,
    this.unresolved = 0,
    this.trackKey,
  }) : assert(away >= 0 && home >= 0 && ties >= 0);
  final num away, home, ties, unresolved;
  final String awayLabel, homeLabel;
  final Color awayColor, homeColor;
  final bool showLabels;
  final Key? trackKey;
  @override
  Widget build(BuildContext context) {
    final layers = QuantlayVisualLayers.of(context),
        total = away + home + ties + unresolved;
    String percent(num n) =>
        total == 0 ? 'Not counted' : '${(100 * n / total).toStringAsFixed(1)}%';
    final description =
        '$awayLabel ${percent(away)} · Tie ${percent(ties)} · $homeLabel ${percent(home)}';
    final ground = QTeamIdentityScope.ground(context);
    final identity = QuantlayTeamColorTheme.of(context)
        .resolve([awayLabel, homeLabel], ground);
    Color cap(String code, Color fallback) =>
        identity[QuantlayTeams.byCode(code)?.abbreviation]?.color ??
        layers.identity(fallback, background: ground);
    return Semantics(
      label: '$description, from $total saved games',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: context.qlSpacing.vertical(QSpace.tight),
        children: [
          if (showLabels) Text(description, style: context.qlType.data),
          SizedBox(
            height: 12,
            child: LayoutBuilder(
              builder: (context, box) => Stack(
                key: trackKey,
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: layers.contextData.withValues(
                      alpha: layers.contextOpacity,
                    ),
                  ),
                  PositionedDirectional(
                    start: 0,
                    top: 0,
                    bottom: 0,
                    width: layers.identityCap,
                    child: ColoredBox(
                      key: const ValueKey('win-chance-away-cap'),
                      color: cap(awayLabel, awayColor),
                    ),
                  ),
                  PositionedDirectional(
                    end: 0,
                    top: 0,
                    bottom: 0,
                    width: layers.identityCap,
                    child: ColoredBox(
                      key: const ValueKey('win-chance-home-cap'),
                      color: cap(homeLabel, homeColor),
                    ),
                  ),
                  if (total > 0 && box.maxWidth >= 1)
                    PositionedDirectional(
                      start: (box.maxWidth * away / total).clamp(
                        0,
                        box.maxWidth - 1,
                      ),
                      top: 0,
                      bottom: 0,
                      width: (box.maxWidth * (ties + unresolved) / total).clamp(
                        1,
                        box.maxWidth,
                      ),
                      child: ColoredBox(
                        key: const ValueKey('win-chance-seam'),
                        color: layers.ground,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
