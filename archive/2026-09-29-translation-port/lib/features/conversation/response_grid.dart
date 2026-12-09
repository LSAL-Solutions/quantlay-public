import 'package:flutter/material.dart';

/// Intrinsic-height tool cards in one response, never a permanent dashboard.
/// A single column at narrow widths or large text retains reading order.
class ResponseGrid extends StatelessWidget {
  const ResponseGrid({super.key, required this.children, this.minWidth = 340});
  final List<Widget> children;
  final double minWidth;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final columns =
          c.maxWidth >= minWidth * 2 + 20 &&
              MediaQuery.textScalerOf(context).scale(16) < 24
          ? 2
          : 1;
      final width = (c.maxWidth - (columns - 1) * 20) / columns;
      return Wrap(
        spacing: 20,
        runSpacing: 20,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );
}
