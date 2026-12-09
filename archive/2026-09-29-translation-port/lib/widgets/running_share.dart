import 'package:flutter/material.dart';

import '../theme.dart';

/// A share of the saved games, running to where it lands with the theme's
/// running expression: a point for a complete forecast, the range a partial
/// run allows for a sealed summary. As more of the run resolves the range
/// runs in; it never jumps, and under reduced motion it simply lands.
class RunningShare extends StatelessWidget {
  const RunningShare({
    super.key,
    this.chance,
    this.bounds,
    required this.style,
    this.digits = 1,
    this.textAlign = TextAlign.right,
  });

  /// A point share, when the population is complete.
  final double? chance;

  /// The resolved share and that plus every unresolved game, otherwise.
  final (double, double)? bounds;
  final TextStyle style;
  final int digits;
  final TextAlign textAlign;

  String _percent(double v) => (v * 100).toStringAsFixed(digits);

  @override
  Widget build(BuildContext context) {
    final motion = context.qlExpression.motionOf(context, QExpression.gap);
    final range = chance == null ? bounds : (chance!, chance!);
    if (range == null) {
      return Text('—', textAlign: textAlign, maxLines: 1, style: style);
    }
    return TweenAnimationBuilder<Offset>(
      tween: Tween(end: Offset(range.$1, range.$2)),
      duration: motion.duration,
      curve: motion.curve,
      builder: (context, value, _) {
        final low = _percent(value.dx), high = _percent(value.dy);
        return Text(
          low == high ? '$low%' : '$low–$high%',
          textAlign: textAlign,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
          semanticsLabel: chance != null
              ? '${_percent(range.$1)}%'
              : '${_percent(range.$1)} to ${_percent(range.$2)}%',
        );
      },
    );
  }
}
