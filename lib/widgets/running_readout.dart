import 'package:flutter/material.dart';

import '../theme/quantlay_population_type.dart';
import '../platform/ambient_clock.dart';

/// The running readout: a word beside a counting numerator against its
/// declared target, as in RUNNING · 5,914 / 8,192. Two motions, never mixed:
/// - a quantity filling sets the word's weight and width by how much of it
///   has landed ([progress]), easing once to each count and stopping when
///   the count lands, never breathing on its own;
/// - only a game in play breathes ([breathing]), 480 to 760 and back over
///   3.2 seconds: no spinner, no clock, a page that is awake.
/// Under reduced motion a breath holds the heavier weight and progress
/// jumps to its value. Never a percentage, never a spinner, and never beside
/// a skeleton on the same block.
class RunningReadout extends StatefulWidget {
  const RunningReadout({
    super.key,
    required this.word,
    required this.rest,
    this.breathing = false,
    this.progress,
    this.style,
  });

  /// The word, with whatever spacing the line wants after it.
  final String word;

  /// What follows the word: the numerator against its target, or a sentence.
  final List<InlineSpan> rest;

  /// True only while a game is in play.
  final bool breathing;

  /// How much of the quantity has landed, 0 to 1; null leaves the word at
  /// the line's own weight.
  final double? progress;
  final TextStyle? style;

  @override
  State<RunningReadout> createState() => _RunningReadoutState();
}

class _RunningReadoutState extends State<RunningReadout>
    with SingleTickerProviderStateMixin {
  /// Half a breath; the reverse half makes the full 3.2 second cycle.
  late final breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
    value: 1,
  );

  bool get still => MediaQuery.disableAnimationsOf(context);

  // A phone breathes on the shared ambient clock, and only while the line
  // is on screen: each breath re-lays the line out at a new weight.
  bool _ambient = false;
  void _breathe() {
    if (!mounted || !AmbientClock.onScreen(context)) return;
    breath.value = AmbientClock.pingPong(
      AmbientClock.elapsed,
      breath.duration!,
    );
  }

  /// Whether the readout is on a shown page: an offstage section's tickers
  /// are off, and so is its breath.
  bool visible = true;
  void sync() {
    if (widget.breathing && !still && visible) {
      if (AmbientClock.shared) {
        if (!_ambient) {
          _ambient = true;
          AmbientClock.add(_breathe);
        }
      } else if (!breath.isAnimating) {
        breath.repeat(reverse: true);
      }
    } else {
      // Reduced motion, or not a game in play: the heavier weight, held.
      if (_ambient) {
        _ambient = false;
        AmbientClock.remove(_breathe);
      }
      breath.stop();
      breath.value = 1;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    visible = TickerMode.valuesOf(context).enabled;
    sync();
  }

  @override
  void didUpdateWidget(covariant RunningReadout old) {
    super.didUpdateWidget(old);
    sync();
  }

  @override
  void dispose() {
    AmbientClock.remove(_breathe);
    breath.dispose();
    super.dispose();
  }

  Widget line(TextStyle word) => Text.rich(
    TextSpan(
      children: [
        TextSpan(text: widget.word, style: word),
        ...widget.rest,
      ],
    ),
    style: widget.style,
  );

  @override
  Widget build(BuildContext context) {
    if (widget.breathing) {
      // Its own layer: each breath redraws the line alone, never the block
      // it sits in.
      return RepaintBoundary(
        child: AnimatedBuilder(
          animation: breath,
          builder: (context, _) => line(
            TextStyle(
              fontVariations: [
                FontVariation(
                  'wght',
                  480 + 280 * Curves.easeInOut.transform(breath.value),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final progress = widget.progress;
    if (progress == null) return line(const TextStyle());
    final population = const QuantlayPopulationType();
    return TweenAnimationBuilder<double>(
      tween: Tween(end: progress.clamp(0.0, 1.0)),
      duration: still ? Duration.zero : population.duration,
      curve: population.curve,
      builder: (context, value, _) =>
          line(population.apply(const TextStyle(), value)),
    );
  }
}
