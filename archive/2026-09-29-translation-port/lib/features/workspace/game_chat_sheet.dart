import 'package:flutter/material.dart';

import '../../widgets/conversation_dock.dart';

/// The game adapter uses the same dock as the other destinations. Closing a
/// view preserves its thread and any work still running in its controller.
class GameChatSheet extends StatelessWidget {
  const GameChatSheet({
    super.key,
    required this.open,
    required this.onClose,
    required this.builder,
    required this.onOpen,
    required this.scope,
    this.busy = false,
    this.hasAnswer = false,
    this.trace,
    this.onTrace,
    this.onBuilds,
    this.onSaved,
    this.onNew,
    this.inputFocus,
    this.leading,
  });
  final bool open, busy, hasAnswer;
  final String scope;
  final String? trace;
  final VoidCallback onClose, onOpen;
  final VoidCallback? onTrace, onBuilds, onSaved, onNew;
  final FocusNode? inputFocus;
  final Widget? leading;
  final Widget Function(BuildContext, bool, VoidCallback) builder;

  @override
  Widget build(BuildContext context) => ConversationDock(
    open: open,
    scope: scope,
    busy: busy,
    hasAnswer: hasAnswer,
    trace: trace,
    onOpen: onOpen,
    onClose: onClose,
    onTrace: onTrace,
    onBuilds: onBuilds,
    onSaved: onSaved,
    onNew: onNew,
    inputFocus: inputFocus,
    leading: leading,
    builder: builder,
  );
}

/// Kept as an adapter for places which only need the collapsed action row.
class GameToolsBar extends StatelessWidget {
  const GameToolsBar({
    super.key,
    required this.chatOpen,
    required this.onCompare,
    required this.onChat,
    required this.onSaved,
    this.buildsOpen = false,
    this.scope = 'Saved games',
  });
  final bool chatOpen, buildsOpen;
  final String scope;
  final VoidCallback onCompare, onChat, onSaved;
  static double extent(BuildContext context) =>
      ConversationDock.footerSpace(context);
  static double visibleExtent(BuildContext context) =>
      ConversationDock.collapsedFootprint(context);

  @override
  Widget build(BuildContext context) => ConversationDockBar(
    scope: scope,
    onAsk: onChat,
    onBuilds: onCompare,
    onSaved: onSaved,
  );
}

/// The game's actions near the title; primary tools live in the pinned bar.
class CompactGameActions extends StatelessWidget {
  const CompactGameActions({
    super.key,
    required this.onCompare,
    required this.onChat,
    required this.onSaved,
    this.showTools = true,
    this.onGames,
  });
  final VoidCallback onCompare, onChat, onSaved;
  final bool showTools;
  final VoidCallback? onGames;
  @override
  Widget build(BuildContext context) => Wrap(
    key: const ValueKey('compact-game-actions'),
    spacing: 8,
    runSpacing: 4,
    children: [
      if (showTools) ...[
        TextButton.icon(
          onPressed: onCompare,
          icon: const Icon(Icons.layers_outlined),
          label: const Text('Builds'),
        ),
        TextButton.icon(
          key: const ValueKey('game-tool-chat'),
          onPressed: onChat,
          icon: const Icon(Icons.chat_bubble_outline),
          label: const Text('Chat'),
        ),
        TextButton.icon(
          onPressed: onSaved,
          icon: const Icon(Icons.bookmarks_outlined),
          label: const Text('Saved'),
        ),
      ],
      if (onGames != null)
        TextButton(onPressed: onGames, child: const Text('Switch game')),
    ],
  );
}
