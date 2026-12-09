import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart';
import '../../theme.dart';

/// One action under an answer: an icon, its name as the tooltip and the
/// accessible label, and whether it is on (a pinned answer, open sources).
typedef MessageAction = ({
  IconData icon,
  String label,
  VoidCallback? onPressed,
  bool selected,
  Key? key,
});

/// An answer with its actions beneath it (assistant-ui's message pair, owner
/// 2026-09-30): the bar shows while a pointer is over the answer or one of
/// its actions has focus, and always on a touch screen, which has no hover.
/// Hidden, the bar keeps its room, so the thread never jumps.
class MessageWithActions extends StatefulWidget {
  const MessageWithActions({
    super.key,
    required this.child,
    required this.actions,
  });
  final Widget child;
  final List<MessageAction> actions;

  @override
  State<MessageWithActions> createState() => _MessageWithActionsState();
}

class _MessageWithActionsState extends State<MessageWithActions> {
  bool hovered = false, focused = false;

  @override
  Widget build(BuildContext context) {
    final touch = QCompact.of(context);
    final shown = touch || hovered || focused;
    final scheme = context.qlScheme;
    return MouseRegion(
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          widget.child,
          Focus(
            skipTraversal: true,
            canRequestFocus: false,
            onFocusChange: (has) => setState(() => focused = has),
            child: Visibility(
              visible: shown,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              maintainInteractivity: true,
              child: Row(
                children: [
                  for (final a in widget.actions)
                    IconButton(
                      key: a.key,
                      tooltip: a.label,
                      isSelected: a.selected,
                      onPressed: a.onPressed,
                      visualDensity: VisualDensity.compact,
                      iconSize: 18,
                      color: scheme.onSurfaceVariant,
                      selectedIcon: Icon(a.icon, color: scheme.primary),
                      icon: Icon(a.icon),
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
