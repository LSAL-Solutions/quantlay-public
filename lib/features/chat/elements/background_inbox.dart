import 'package:flutter/material.dart';

import '../../../theme.dart';
import 'element_parts.dart';

/// What finished in the background: a set of links, a ticket read into
/// legs, or a report.
enum InboxKind { links, ticket, report }

typedef InboxItem = ({
  String id,
  InboxKind kind,
  String title,
  String subtitle,
  DateTime time,
  bool unread,
});

/// The inbox's button (assistant-ui's background inbox, owner 2026-09-30,
/// in the site's own theme): an M3 icon button on a 48 target with the
/// count of unread work in the site's badge.
class InboxButton extends StatelessWidget {
  const InboxButton({super.key, required this.count, required this.onPressed});
  final int count;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: count == 0 ? 'Inbox' : 'Inbox, $count new',
    onPressed: onPressed,
    icon: Badge(
      isLabelVisible: count > 0,
      label: Text(count > 99 ? '99+' : '$count'),
      child: const Icon(Icons.inbox_outlined),
    ),
  );
}

/// The work the Desk finished while the reader was elsewhere, for a sheet:
/// a header with how many are new, then one row per piece of work (its
/// kind's mark, title, a line of what it holds, when it landed and a dot
/// while unread) that opens it, with a dismiss at its end. Newest first, as
/// given.
class InboxSheet extends StatelessWidget {
  const InboxSheet({
    super.key,
    required this.items,
    required this.onOpen,
    required this.onDismiss,
  });
  final List<InboxItem> items;
  final ValueChanged<String> onOpen, onDismiss;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final unread = items.where((i) => i.unread).length;
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                'Inbox',
                style: weighted(
                  context.qlText.titleMedium ?? type.finding,
                  FontWeight.w600,
                ),
              ),
            ),
          ),
          Text(
            unread > 0
                ? '$unread new'
                : items.isEmpty
                ? ''
                : 'All read',
            style: type.metadata,
          ),
        ],
      ),
    );
    final empty = Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Text(
        'Nothing waiting. Links, tickets and reports the Desk finishes while '
        'you are elsewhere land here.',
        style: type.caption,
      ),
    );
    final rows = [
      for (final item in items)
        _InboxRow(
          key: ValueKey('inbox-${item.id}'),
          item: item,
          onOpen: () => onOpen(item.id),
          onDismiss: () => onDismiss(item.id),
        ),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        if (items.isEmpty || !box.hasBoundedHeight) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [header, if (items.isEmpty) empty, ...rows],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            Expanded(
              child: ListView(padding: EdgeInsets.zero, children: rows),
            ),
          ],
        );
      },
    );
  }
}

class _InboxRow extends StatelessWidget {
  const _InboxRow({
    super.key,
    required this.item,
    required this.onOpen,
    required this.onDismiss,
  });
  final InboxItem item;
  final VoidCallback onOpen, onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme, type = context.qlType;
    final (icon, kind) = switch (item.kind) {
      InboxKind.links => (Icons.link, 'Links'),
      InboxKind.ticket => (Icons.confirmation_number_outlined, 'Ticket'),
      InboxKind.report => (Icons.article_outlined, 'Report'),
    };
    final when = agoLabel(item.time);
    return Row(
      children: [
        Expanded(
          child: Semantics(
            button: true,
            label: [
              if (item.unread) 'Unread',
              kind,
              item.title,
              item.subtitle,
              when,
            ].where((s) => s.isNotEmpty).join(', '),
            excludeSemantics: true,
            child: InkWell(
              onTap: onOpen,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 64),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
                  child: Row(
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHigh,
                          shape: BoxShape.circle,
                        ),
                        child: SizedBox.square(
                          dimension: 40,
                          child: Icon(
                            icon,
                            size: 20,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.title,
                                    style: item.unread
                                        ? weighted(type.label, FontWeight.w700)
                                        : type.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(when, style: type.metadata),
                                if (item.unread) ...[
                                  const SizedBox(width: 6),
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: scheme.primary,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const SizedBox.square(dimension: 8),
                                  ),
                                ],
                              ],
                            ),
                            if (item.subtitle.isNotEmpty)
                              Text(
                                item.subtitle,
                                style: type.caption,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Dismiss ${item.title}',
          onPressed: onDismiss,
          iconSize: 18,
          color: scheme.onSurfaceVariant,
          icon: const Icon(Icons.close),
        ),
        const SizedBox(width: 4),
      ],
    );
  }
}
