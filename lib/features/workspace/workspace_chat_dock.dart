import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../widgets/conversation_dock.dart';
import 'analyst_controller.dart';
import 'analyst_desk.dart';
import 'analyst_panel.dart';

/// Reuses the saved-game conversation on pages which do not own game tools.
/// Controllers live above destinations so moving between pages keeps the work.
class WorkspaceChatDock extends StatefulWidget {
  const WorkspaceChatDock({
    super.key,
    required this.analyst,
    required this.onExplore,
    required this.onBuilds,
    this.onBeforeOpen,
    this.onOpenChanged,
    this.tucked,
  });
  final WorkspaceAnalyst analyst;

  /// Wide: true while the floating composer steps out of the reader's way.
  final ValueListenable<bool>? tucked;
  final VoidCallback? onBeforeOpen;

  /// Reports the sheet opening and closing, so a shell can clear its bars.
  final ValueChanged<bool>? onOpenChanged;
  final VoidCallback onExplore, onBuilds;
  @override
  State<WorkspaceChatDock> createState() => WorkspaceChatDockState();
}

class WorkspaceChatDockState extends State<WorkspaceChatDock> {
  final focus = FocusNode(debugLabel: 'Page chat composer');
  final panel = GlobalKey<AnalystPanelState>();
  bool open = false, disposing = false;
  LocalHistoryEntry? entry;

  void show({String initial = ''}) {
    if (initial.isNotEmpty) widget.analyst.insertSuggestion(initial);
    if (open) return;
    widget.onBeforeOpen?.call();
    entry = LocalHistoryEntry(
      onRemove: () {
        entry = null;
        if (mounted && !disposing) {
          focus.unfocus();
          setState(() => open = false);
          widget.onOpenChanged?.call(false);
        }
      },
    );
    ModalRoute.of(context)?.addLocalHistoryEntry(entry!);
    setState(() => open = true);
    widget.onOpenChanged?.call(true);
  }

  void close() {
    focus.unfocus();
    entry?.remove();
    if (mounted && open) {
      setState(() => open = false);
      widget.onOpenChanged?.call(false);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (open && !TickerMode.valuesOf(context).enabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) close();
      });
    }
  }

  @override
  void dispose() {
    disposing = true;
    final old = entry;
    entry = null;
    old?.remove();
    focus.dispose();
    super.dispose();
  }

  Future<void> restore(WorkspaceAnswer answer) async {
    final analyst = widget.analyst;
    if (!analyst.canApply(answer)) {
      await analyst.explorer.load(
        answer.game.member.gameId,
        expectedDigest: answer.bundle?.member.digest,
      );
    }
    if (!mounted || !analyst.canApply(answer)) return;
    analyst.recall(answer);
    show();
    panel.currentState?.revealAnswer(answer);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.analyst, widget.analyst.explorer]),
    builder: (context, _) {
      final analyst = widget.analyst, explorer = analyst.explorer;
      // The game the page is on: its card, or, for a game the backend reads
      // without one (a saved or unpublished game has no card identity), its
      // published member. The chat opens either way (owner 2026-10-13: "chat
      // compose no longer opening on mobile"); its panel says what it can
      // answer for the game it has.
      final member =
          explorer.cardIdentity?.member ??
          explorer.publishedMember(explorer.requestedGameId);
      void builds() {
        if (analyst.explorer.bundle == null) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(
              content: Text(
                'Builds need a complete saved game. This game has a partial forecast.',
              ),
            ),
          );
          return;
        }
        close();
        widget.onBuilds();
      }

      void explore() {
        close();
        widget.onExplore();
      }

      void history() =>
          showWorkspaceHistory(context, analyst, restore, onBuilds: builds);
      return ConversationDock(
        open: open,
        tucked: widget.tucked,
        scope: [
          if (analyst.selectedPlayer case final player?) player.name,
          if (member != null) '${member.awayCode} at ${member.homeCode}',
        ].join(' · '),
        busy: analyst.loading,
        hasAnswer:
            analyst.thread.isNotEmpty ||
            analyst.answer != null ||
            analyst.error != null,
        trace: analyst.answer?.conclusion,
        onOpen: show,
        onClose: close,
        onBuilds: builds,
        onSaved: history,
        onNew: analyst.loading ? null : analyst.newConversation,
        onTrace: () {
          show();
          if (analyst.answer case final answer?) {
            panel.currentState?.revealAnswer(answer);
          }
        },
        inputFocus: focus,
        // The chat's own tools: the background inbox in its header (none
        // while the Desk is free-flowing chat), and in its menu find, past
        // conversations and memory.
        actions: [DeskInboxButton(analyst: analyst)],
        menu: [
          (label: 'Find in this chat', onTap: () => panel.currentState?.startFind()),
          (
            label: 'Search past chats',
            onTap: () => showDeskConversations(context, analyst, onOpened: show),
          ),
          (
            label: 'What the Desk remembers',
            onTap: () => showDeskMemory(context, analyst),
          ),
        ],
        builder: (context, full, resize) => AnalystPanel(
          key: panel,
          analyst: analyst,
          focus: focus,
          active: open,
          fullHeight: full,
          docked: true,
          onResize: resize,
          onClose: close,
          onHistory: history,
          onBuild: builds,
          onShowChart: explore,
          onMarket: explore,
          onRestore: restore,
        ),
      );
    },
  );
}
