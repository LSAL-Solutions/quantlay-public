import 'package:flutter/material.dart';

/// What waits for the reader in the chat while it is closed (owner
/// 2026-10-01: "when there are messages add a badge to the ask button"): the
/// inbox's unread work, set by the chat's analyst and worn by the Ask pill.
abstract final class AskBadge {
  static final count = ValueNotifier<int>(0);
}

/// [child] wearing [AskBadge.count] as M3's badge: hidden at zero, 99+
/// past 99, the count read aloud with the button's own label.
class AskBadgeMark extends StatelessWidget {
  const AskBadgeMark({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: AskBadge.count,
    builder: (context, n, child) => Semantics(
      value: n == 0 ? null : '$n new',
      child: Badge(
        key: const ValueKey('ask-badge'),
        isLabelVisible: n > 0,
        label: Text(n > 99 ? '99+' : '$n'),
        child: child,
      ),
    ),
    child: child,
  );
}
