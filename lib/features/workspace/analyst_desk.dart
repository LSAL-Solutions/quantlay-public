/// The chat's own tools beside the thread (owner 2026-09-30, assistant-ui's
/// elements in the site's own theme): the background inbox in the header,
/// the reader's tasks, what the Desk remembers, and the conversations kept
/// on this device. Each opens as an M3 bottom sheet over the chat.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import '../chat/desk_api.dart';
import '../chat/desk_cards.dart';
import '../chat/desk_device.dart';
import '../chat/elements/background_inbox.dart';
import '../chat/elements/chat_markdown.dart';
import '../chat/elements/conversation_search.dart';
import '../chat/elements/link_preview.dart';
import '../chat/elements/memory_chips.dart';
import '../chat/elements/research_report.dart';
import '../chat/elements/task_proposal.dart';
import 'analyst_controller.dart';

Future<T?> _sheet<T>(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (context) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .85,
        ),
        child: builder(context),
      ),
    );

/// The inbox's button for the chat's header: unread work, device-kept.
class DeskInboxButton extends StatelessWidget {
  const DeskInboxButton({super.key, required this.analyst, this.hooks});
  final WorkspaceAnalyst analyst;
  final DeskCardHooks? hooks;

  @override
  Widget build(BuildContext context) {
    final inbox = analyst.inbox;
    if (inbox == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: inbox,
      builder: (context, _) => InboxButton(
        key: const ValueKey('chat-inbox'),
        count: inbox.unreadCount,
        onPressed: () => showDeskInbox(context, analyst, hooks: hooks),
      ),
    );
  }
}

/// The inbox as a sheet: what finished in the background, newest first,
/// and the reader's tasks at its foot.
Future<void> showDeskInbox(
  BuildContext context,
  WorkspaceAnalyst analyst, {
  DeskCardHooks? hooks,
}) {
  final inbox = analyst.inbox;
  if (inbox == null) return Future.value();
  inbox.refresh();
  return _sheet<void>(
    context,
    (context) => ListenableBuilder(
      listenable: inbox,
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: InboxSheet(
              items: [
                for (final e in inbox.items)
                  (
                    id: e.id,
                    kind: e.kind,
                    title: e.title,
                    subtitle: e.subtitle,
                    time: e.created,
                    unread: inbox.unread(e),
                  ),
              ],
              onOpen: (id) {
                final entry = inbox.items.where((e) => e.id == id).firstOrNull;
                if (entry == null) return;
                inbox.open(entry);
                showDeskInboxItem(
                  context,
                  entry,
                  hooks ??
                      DeskCardHooks(
                        readings: analyst.readings,
                        createTask: analyst.createTask,
                      ),
                );
              },
              onDismiss: inbox.dismiss,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const ValueKey('chat-tasks'),
                onPressed: () => showDeskTasks(context, analyst),
                icon: const Icon(Icons.schedule),
                label: const Text('Your tasks'),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// One inbox item, opened: its links as previews, its report, its cards.
Future<void> showDeskInboxItem(
  BuildContext context,
  InboxEntry e,
  DeskCardHooks hooks,
) => _sheet<void>(
  context,
  (context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
    child: QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.base,
      children: [
        Semantics(
          header: true,
          child: Text(e.title, style: context.qlText.titleMedium),
        ),
        if (e.subtitle.isNotEmpty)
          Text(e.subtitle, style: context.qlType.caption),
        if (e.links.isNotEmpty)
          LinkPreviewList(
            cards: [
              for (final l in e.links)
                LinkPreviewCard(
                  title: l.title,
                  url: l.url,
                  site: l.site,
                  snippet: l.snippet,
                  thumbnail: l.thumbnail,
                  kind: l.kind,
                  published: l.published,
                ),
            ],
          ),
        if (e.summary != null || e.sections.isNotEmpty)
          ResearchReport(
            title: e.title,
            summary: e.summary ?? '',
            sections: e.sections,
            sources: e.sources,
          ),
        if (e.markdown != null) ChatMarkdown(e.markdown!),
        if (!e.cards.isEmpty) DeskCards(trees: [e.cards], hooks: hooks),
      ],
    ),
  ),
);

/// The reader's tasks: when each runs, and a delete.
Future<void> showDeskTasks(BuildContext context, WorkspaceAnalyst analyst) =>
    _sheet<void>(context, (context) => _TasksSheet(analyst: analyst));

class _TasksSheet extends StatefulWidget {
  const _TasksSheet({required this.analyst});
  final WorkspaceAnalyst analyst;

  @override
  State<_TasksSheet> createState() => _TasksSheetState();
}

class _TasksSheetState extends State<_TasksSheet> {
  late Future<List<DeskTask>?> tasks = read();

  Future<List<DeskTask>?> read() {
    final api = widget.analyst.api, chat = widget.analyst.chat;
    if (api == null || chat == null) return Future.value(null);
    return api.tasks(chat.ownerRef);
  }

  @override
  Widget build(BuildContext context) {
    final analyst = widget.analyst;
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Semantics(
              header: true,
              child: Text('Your tasks', style: context.qlText.titleMedium),
            ),
          ),
          FutureBuilder<List<DeskTask>?>(
            future: tasks,
            builder: (context, snap) => DeskTaskList(
              tasks: snap.connectionState != ConnectionState.done
                  ? null
                  : [
                      for (final t in snap.data ?? const <DeskTask>[])
                        (id: t.id, title: t.title, when: t.when, runs: t.runs),
                    ],
              message:
                  snap.connectionState == ConnectionState.done &&
                      snap.data == null
                  ? analyst.api == null
                        ? 'Tasks need the Desk to be connected.'
                        : 'Sign in with the Season Pass to see your tasks.'
                  : null,
              onDelete: (id) async {
                final api = analyst.api, chat = analyst.chat;
                if (api == null || chat == null) return;
                await api.deleteTask(chat.ownerRef, id);
                if (mounted) setState(() => tasks = read());
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// A note's key in words: "favorite_team" reads "Favorite team".
String _noteWords(String key) {
  final words = key.replaceAll('_', ' ').trim();
  return words.isEmpty ? key : '${words[0].toUpperCase()}${words.substring(1)}';
}

/// What the Desk remembers, as the chips show it.
List<ChatMemory> deskMemories(DeskDevice device) => [
  for (final e in device.notes.entries)
    (
      id: e.key,
      text: '${_noteWords(e.key)}: ${e.value}',
      fresh: device.fresh.contains(e.key),
    ),
];

/// What the Desk remembers about the reader, kept on this device.
Future<void> showDeskMemory(BuildContext context, WorkspaceAnalyst analyst) =>
    _sheet<void>(
      context,
      (context) => ListenableBuilder(
        listenable: analyst.device,
        builder: (context, _) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            gap: QSpace.snug,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'What the Desk remembers',
                  style: context.qlText.titleMedium,
                ),
              ),
              Text(
                analyst.device.notes.isEmpty
                    ? 'Nothing yet. Tell the Desk what you follow ("I’m a '
                          'Bills fan", "I like player props") and it keeps a '
                          'note here, on this device, for your next questions.'
                    : 'The Desk reads these with each question. They stay on '
                          'this device; remove any you’d rather it forgot.',
                style: context.qlType.caption,
              ),
              if (analyst.device.notes.isNotEmpty)
                MemoryChips(
                  memories: deskMemories(analyst.device),
                  onRemove: analyst.device.forget,
                ),
            ],
          ),
        ),
      ),
    );

/// The conversations kept on this device, searched; opening one brings its
/// game to the page and its turns back into the chat.
Future<void> showDeskConversations(
  BuildContext context,
  WorkspaceAnalyst analyst, {
  VoidCallback? onOpened,
}) => _sheet<void>(
  context,
  (context) => SizedBox(
    height: math.min(640, MediaQuery.sizeOf(context).height * .8),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: ConversationSearch(
        autofocus: MediaQuery.sizeOf(context).width >= 820,
        conversations: [
          for (final c in analyst.device.chats)
            (
              id: c.id,
              title: c.title,
              gameLabel: c.gameLabel,
              updatedAt: c.updatedAt,
              preview: c.preview,
            ),
        ],
        onOpen: (id) async {
          final saved = analyst.device.chats
              .where((c) => c.id == id)
              .firstOrNull;
          if (saved == null) return;
          final messenger = ScaffoldMessenger.maybeOf(context);
          Navigator.pop(context);
          if (await analyst.restoreConversation(saved)) {
            onOpened?.call();
          } else {
            messenger?.showSnackBar(
              SnackBar(content: Text('${saved.gameLabel} couldn’t be opened.')),
            );
          }
        },
      ),
    ),
  ),
);
