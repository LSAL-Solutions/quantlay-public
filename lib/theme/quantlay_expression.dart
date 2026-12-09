import 'package:flutter/material.dart';

/// The drawn vocabulary: nine figures, one construction. An expression names
/// how a quantity is drawn and how it moves when it changes. Components read
/// the expression for the action they are showing instead of choosing a
/// duration or a curve of their own, so the same motion is inherited across
/// the site and the term never appears in the interface.
enum QExpression {
  /// Every way it can go: a population of states.
  everyWay,

  /// Where it landed: one outcome out of many.
  landed,

  /// Bent by what's in it: coupling made visible.
  bent,

  /// How far out we are: time read as distance.
  distance,

  /// Sides swapped, same game: relabelling changes nothing.
  swapped,

  /// Where most of them land: density, core and tails; any count out of a
  /// hundred.
  density,

  /// The gap: two readings on one axis, wherever our number sits beside a
  /// price.
  gap,

  /// A view is a shadow: fewer dimensions than the thing.
  shadow,

  /// It moves in steps: levels, not a slider; every threshold.
  steps,
}

/// How a change is shown: how long it takes and the shape of the motion.
@immutable
class QExpressionMotion {
  const QExpressionMotion(this.duration, this.curve);
  final Duration duration;
  final Curve curve;

  /// The same shape with no time: the reader asked for reduced motion.
  QExpressionMotion get still => QExpressionMotion(Duration.zero, curve);

  QExpressionMotion lerp(
    QExpressionMotion other,
    double t,
  ) => QExpressionMotion(
    Duration(
      milliseconds:
          (duration.inMilliseconds +
                  (other.duration.inMilliseconds - duration.inMilliseconds) * t)
              .round(),
    ),
    t < .5 ? curve : other.curve,
  );
}

/// Levels, not a slider: the motion rests on a few flat steps on its way.
class QStepsCurve extends Curve {
  const QStepsCurve(this.levels) : assert(levels > 0);
  final int levels;
  @override
  double transformInternal(double t) => (t * levels).ceil() / levels;
}

@immutable
class QuantlayExpression extends ThemeExtension<QuantlayExpression> {
  const QuantlayExpression({
    this.running = const QExpressionMotion(
      Duration(milliseconds: 400),
      Curves.easeOutCubic,
    ),
    this.steps = const QExpressionMotion(
      Duration(milliseconds: 200),
      QStepsCurve(4),
    ),
    this.settle = const QExpressionMotion(
      Duration(milliseconds: 400),
      Curves.easeOutCubic,
    ),
  });

  /// A count runs to where it lands: density and the gap.
  final QExpressionMotion running;

  /// A threshold moves in levels: steps.
  final QExpressionMotion steps;

  /// Everything else settles once, without idling.
  final QExpressionMotion settle;

  QExpressionMotion motion(QExpression expression) => switch (expression) {
    QExpression.steps => steps,
    QExpression.density || QExpression.gap => running,
    _ => settle,
  };

  /// The motion for an expression here, still when the reader asked for
  /// reduced motion or navigates with assistance.
  QExpressionMotion motionOf(BuildContext context, QExpression expression) {
    final media = MediaQuery.of(context);
    final chosen = motion(expression);
    return media.disableAnimations || media.accessibleNavigation
        ? chosen.still
        : chosen;
  }

  static QuantlayExpression of(BuildContext context) =>
      Theme.of(context).extension<QuantlayExpression>() ??
      const QuantlayExpression();

  @override
  QuantlayExpression copyWith({
    QExpressionMotion? running,
    QExpressionMotion? steps,
    QExpressionMotion? settle,
  }) => QuantlayExpression(
    running: running ?? this.running,
    steps: steps ?? this.steps,
    settle: settle ?? this.settle,
  );

  @override
  QuantlayExpression lerp(covariant QuantlayExpression? other, double t) =>
      other == null
      ? this
      : QuantlayExpression(
          running: running.lerp(other.running, t),
          steps: steps.lerp(other.steps, t),
          settle: settle.lerp(other.settle, t),
        );
}

extension QuantlayExpressionContext on BuildContext {
  QuantlayExpression get qlExpression => QuantlayExpression.of(this);
}
