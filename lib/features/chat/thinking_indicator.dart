import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme.dart';

/// What the Desk is doing while no words are on the screen: assistant-ui's
/// thinking indicator (owner 2026-09-30), in the site's own theme. A pulsing
/// dot, the label ("Thinking" while it reasons, then the tool it runs:
/// "Reading the game", "Counting the sims") and the seconds since the
/// question. It shows what is happening now, never the reasoning itself, and
/// leaves as soon as the answer's words arrive. Under reduced motion the dot
/// stands still.
class ThinkingIndicator extends StatefulWidget {
  const ThinkingIndicator({
    super.key,
    required this.label,
    required this.since,
  });
  final String label;
  final DateTime since;

  @override
  State<ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<ThinkingIndicator>
    with SingleTickerProviderStateMixin {
  late final pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  late final scale = Tween<double>(
    begin: .6,
    end: 1,
  ).animate(CurvedAnimation(parent: pulse, curve: Easing.standard));
  Timer? clock;

  @override
  void initState() {
    super.initState();
    clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      pulse
        ..stop()
        ..value = 1;
    } else if (!pulse.isAnimating) {
      pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    clock?.cancel();
    pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme, type = context.qlType;
    final seconds = DateTime.now().difference(widget.since).inSeconds;
    return Semantics(
      liveRegion: true,
      label: 'The Desk: ${widget.label}',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: 12,
            child: Center(
              child: ScaleTransition(
                scale: scale,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    shape: BoxShape.circle,
                  ),
                  child: const SizedBox.square(dimension: 10),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              widget.label,
              style: type.body.copyWith(color: scheme.onSurfaceVariant),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (seconds >= 1) ...[
            const SizedBox(width: 8),
            DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(context.qlShapes.xs),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                child: Text('${seconds}s', style: type.caption),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
