import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme.dart';

/// The Desk's words as they arrive (assistant-ui's message pair, owner
/// 2026-09-30, in the site's own theme): the newest two words wear the
/// site's primary and settle to the text's ink over 700 ms, and a cursor
/// blinks after the last word until the answer is done. Under reduced motion
/// the words arrive settled and the cursor stands still.
class StreamingWords extends StatefulWidget {
  const StreamingWords({super.key, required this.text, this.style});
  final String text;
  final TextStyle? style;

  @override
  State<StreamingWords> createState() => _StreamingWordsState();
}

class _StreamingWordsState extends State<StreamingWords>
    with SingleTickerProviderStateMixin {
  late final settle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
    value: 1,
  );
  Timer? blink;
  bool cursorOn = true;

  /// Where the newest two words begin in the text.
  static int _recent(String text) {
    final trimmed = text.trimRight();
    var i = trimmed.length, words = 0;
    while (i > 0 && words < 2) {
      while (i > 0 && trimmed[i - 1].trim().isEmpty) {
        i--;
      }
      while (i > 0 && trimmed[i - 1].trim().isNotEmpty) {
        i--;
      }
      words++;
    }
    return i;
  }

  @override
  void initState() {
    super.initState();
    blink = Timer.periodic(const Duration(milliseconds: 530), (_) {
      if (mounted) setState(() => cursorOn = !cursorOn);
    });
  }

  @override
  void didUpdateWidget(covariant StreamingWords old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text && !MediaQuery.disableAnimationsOf(context)) {
      settle.forward(from: 0);
    }
  }

  @override
  void dispose() {
    blink?.cancel();
    settle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.style ?? context.qlText.bodyLarge ?? const TextStyle();
    final ink = base.color ?? context.qlScheme.onSurface;
    final tint = context.qlScheme.primary;
    final still = MediaQuery.disableAnimationsOf(context);
    final split = _recent(widget.text);
    return Semantics(
      liveRegion: true,
      label: widget.text,
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: settle,
        builder: (context, _) => Text.rich(
          TextSpan(
            style: base,
            children: [
              TextSpan(text: widget.text.substring(0, split)),
              TextSpan(
                text: widget.text.substring(split),
                style: TextStyle(
                  color: Color.lerp(tint, ink, still ? 1 : settle.value),
                ),
              ),
              TextSpan(
                text: ' ●',
                style: TextStyle(
                  fontSize: (base.fontSize ?? 16) * .6,
                  color: still || cursorOn ? tint : Colors.transparent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
