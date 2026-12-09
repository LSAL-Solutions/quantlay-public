import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../model/game_clock.dart';
import '../../../theme.dart';
import 'element_parts.dart';
import 'thread_search.dart';

/// A chat kept on this device: its title, the game it was about, when it
/// last changed and a line of it.
typedef SavedConversation = ({
  String id,
  String title,
  String gameLabel,
  DateTime updatedAt,
  String preview,
});

/// The reader's chats, searched (assistant-ui's thread search, owner
/// 2026-09-30, in the site's own theme): a field that finds a chat by its
/// title, its game or its words, case-insensitively, with the found words
/// marked; the chats grouped by when they last changed (Today, Yesterday,
/// This week, Earlier), newest first. Up and down move through the list
/// from the field, Enter opens the chat in hand. The chats are kept on this
/// device and searched here; nothing is sent to a server.
class ConversationSearch extends StatefulWidget {
  const ConversationSearch({
    super.key,
    required this.conversations,
    required this.onOpen,
    this.autofocus = false,
  });
  final List<SavedConversation> conversations;

  /// Opens the chat with this id.
  final ValueChanged<String> onOpen;
  final bool autofocus;

  @override
  State<ConversationSearch> createState() => _ConversationSearchState();
}

class _ConversationSearchState extends State<ConversationSearch> {
  final query = TextEditingController();
  late final focus = FocusNode(onKeyEvent: key);
  int active = -1;
  List<SavedConversation> shown = const [];
  final rowKeys = <String, GlobalKey>{};

  KeyEventResult key(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || shown.isEmpty) return KeyEventResult.ignored;
    final k = event.logicalKey;
    if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.arrowUp) {
      final step = k == LogicalKeyboardKey.arrowDown ? 1 : -1;
      setState(
        () => active = active < 0
            ? (step > 0 ? 0 : shown.length - 1)
            : (active + step) % shown.length,
      );
      // The row in hand comes into view in a long list.
      final id = shown[active].id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = rowKeys[id]?.currentContext;
        if (mounted && target != null) {
          Scrollable.ensureVisible(
            target,
            alignmentPolicy: step > 0
                ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
                : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
          );
        }
      });
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) {
      widget.onOpen(shown[active < 0 ? 0 : active].id);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    query.dispose();
    focus.dispose();
    super.dispose();
  }

  static String _group(DateTime at, DateTime now) {
    final day = GameClock.readerDay(at), today = GameClock.readerDay(now);
    final days = today.difference(day).inDays;
    if (days <= 0) return 'Today';
    if (days == 1) return 'Yesterday';
    if (days < 7) return 'This week';
    return 'Earlier';
  }

  /// A line of [text] around the first match, so the match is in view.
  static String _around(String text, String q) {
    final flat = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final first = matchRanges(flat, q).firstOrNull;
    if (first == null || first.start < 48) return flat;
    return '…${flat.substring(first.start - 32)}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme, type = context.qlType;
    final q = query.text.trim();
    final now = DateTime.now();
    shown = [
      for (final c in widget.conversations)
        if (q.isEmpty ||
            matchRanges(
              '${c.title}\n${c.gameLabel}\n${c.preview}',
              q,
            ).isNotEmpty)
          c,
    ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    if (active >= shown.length) active = shown.isEmpty ? -1 : shown.length - 1;
    final mark = searchMatchStyle(context);
    final rows = <Widget>[];
    String? group;
    for (final (i, c) in shown.indexed) {
      final g = _group(c.updatedAt, now);
      if (g != group) {
        group = g;
        rows.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Semantics(
              header: true,
              child: Text(g, style: type.kicker),
            ),
          ),
        );
      }
      rows.add(
        Semantics(
          key: rowKeys.putIfAbsent(c.id, GlobalKey.new),
          button: true,
          selected: i == active,
          label:
              '${c.title}, ${c.gameLabel}, ${agoLabel(c.updatedAt, now: now)}',
          excludeSemantics: true,
          child: Material(
            color: i == active
                ? scheme.surfaceContainerHigh
                : Colors.transparent,
            borderRadius: BorderRadius.circular(context.qlShapes.md),
            child: InkWell(
              onTap: () => widget.onOpen(c.id),
              borderRadius: BorderRadius.circular(context.qlShapes.md),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        highlightMatches(c.title, q, type.label, mark),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text.rich(
                        TextSpan(
                          children: [
                            highlightMatches(c.gameLabel, q, null, mark),
                            TextSpan(
                              text: ' · ${agoLabel(c.updatedAt, now: now)}',
                            ),
                          ],
                        ),
                        style: type.metadata,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (c.preview.trim().isNotEmpty)
                        Text.rich(
                          highlightMatches(
                            _around(c.preview, q),
                            q,
                            type.caption,
                            mark,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    final empty = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      child: Text(
        widget.conversations.isEmpty
            ? 'No saved chats on this device yet.'
            : 'No chats match “$q”.',
        style: type.caption,
      ),
    );
    final field = Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: TextField(
        controller: query,
        focusNode: focus,
        autofocus: widget.autofocus,
        onChanged: (_) => setState(() => active = -1),
        textInputAction: TextInputAction.search,
        onEditingComplete: () {},
        decoration: InputDecoration(
          hintText: 'Search your chats',
          helperText: 'Kept and searched on this device',
          prefixIcon: const Icon(Icons.search, size: 20),
          suffixIcon: q.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  onPressed: () => setState(() {
                    query.clear();
                    active = -1;
                  }),
                  icon: const Icon(Icons.close),
                ),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final body = rows.isEmpty ? [empty] : rows;
        if (!box.hasBoundedHeight) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [field, ...body],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            field,
            Expanded(
              child: ListView(padding: EdgeInsets.zero, children: body),
            ),
          ],
        );
      },
    );
  }
}
