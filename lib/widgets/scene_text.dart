import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Scene-only type and backing. Editorial copy and statistics stay on paper.
abstract final class SceneText {
  static const ink = Color(0xfffaf7ef);

  static TextStyle style(TextStyle base) =>
      QuantlayTypography.onScene(base, ink);

  static Color carrierInk(Color ground) {
    double contrast(Color a, Color b) {
      final x = a.computeLuminance(), y = b.computeLuminance();
      return (math.max(x, y) + .05) / (math.min(x, y) + .05);
    }

    final dark = QuantlayColors.carbon, light = ink;
    final candidate = contrast(dark, ground) > contrast(light, ground)
        ? dark
        : light;
    if (contrast(candidate, ground) >= 4.5) return candidate;
    return contrast(Colors.black, ground) > contrast(Colors.white, ground)
        ? Colors.black
        : Colors.white;
  }
}

class SceneReplayButton extends StatelessWidget {
  const SceneReplayButton({
    super.key,
    required this.onPressed,
    required this.ink,
    this.ground,
  });
  final VoidCallback onPressed;
  final Color ink;
  final Color? ground;
  @override
  Widget build(BuildContext context) {
    final fill = context.qlHeroHeader.controlGround(
      ground ?? Theme.of(context).colorScheme.surface,
    );
    return SizedBox(
      width: 44,
      height: 44,
      child: Tooltip(
        message: 'Replay game-day weather',
        child: Semantics(
          button: true,
          label: 'Replay game-day weather',
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(8),
            child: Center(
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.replay,
                  size: 16,
                  color: SceneText.carrierInk(fill),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
