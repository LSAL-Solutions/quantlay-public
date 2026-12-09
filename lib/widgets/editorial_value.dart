import 'package:flutter/material.dart';

import '../theme.dart';

/// A small, one-shot variable-type emphasis when an exact result changes.
/// Digits are never interpolated; they always show the actual settled result.
class EditorialValue extends StatefulWidget {
  const EditorialValue({super.key, required this.value, required this.style});
  final String value;
  final TextStyle style;
  @override
  State<EditorialValue> createState() => _EditorialValueState();
}

class _EditorialValueState extends State<EditorialValue>
    with SingleTickerProviderStateMixin {
  late final emphasis = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 220),
  );
  @override
  void didUpdateWidget(covariant EditorialValue oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value &&
        !MediaQuery.disableAnimationsOf(context)) {
      emphasis.forward(from: 0);
    }
  }

  @override
  void dispose() {
    emphasis.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: emphasis,
    builder: (context, _) => Text(
      widget.value,
      style: QuantlayTypography.editorialNumber(
        widget.style,
        MediaQuery.disableAnimationsOf(context)
            ? 1
            : Curves.easeOutCubic.transform(emphasis.value),
      ),
    ),
  );
}
