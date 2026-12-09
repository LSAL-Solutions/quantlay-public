import 'package:flutter/material.dart';

import '../../../theme.dart';
import '../../state/words_text.dart' show sentenceCase;
import 'element_parts.dart';

/// Where a proposed task stands on the card.
enum TaskProposalState { proposed, working, accepted, failed }

/// A job the Desk proposes to run later (assistant-ui's generative
/// create-task, owner 2026-09-30, in the site's own theme; the same family
/// as the line tracker): when it runs, its title, the instruction in the
/// reader's words and what it covers (teams, games, people) as small chips,
/// with Accept / Not now while it is proposed. Accepted, it reads "Set up ·
/// the Desk will run it {when}".
class TaskProposalCard extends StatelessWidget {
  const TaskProposalCard({
    super.key,
    required this.title,
    required this.instruction,
    required this.when,
    this.scope = const [],
    this.state = TaskProposalState.proposed,
    this.message,
    this.onAccept,
    this.onDismiss,
  });
  final String title, instruction, when;

  /// What it covers, in words ("KC", "KC at LV", "Patrick Mahomes").
  final List<String> scope;
  final TaskProposalState state;

  /// Why it failed, in the reader's words.
  final String? message;
  final VoidCallback? onAccept, onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme, type = context.qlType;
    final proposing =
        state == TaskProposalState.proposed ||
        state == TaskProposalState.working ||
        state == TaskProposalState.failed;
    return Semantics(
      container: true,
      label: 'Task: $title. Runs $when.',
      child: DecoratedBox(
        decoration: elementSurface(context, radius: context.qlShapes.lgInc),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ExcludeSemantics(
                child: Row(
                  children: [
                    Icon(
                      Icons.schedule,
                      size: 14,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Task · ${sentenceCase(when)}',
                        style: type.kicker,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Text(title, style: weighted(type.bodyEmphasis, FontWeight.w600)),
              if (instruction.trim().isNotEmpty &&
                  instruction.trim() != title.trim()) ...[
                const SizedBox(height: 2),
                Text(
                  instruction,
                  style: type.body.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
              if (scope.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final s in scope)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(
                            context.qlShapes.sm,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          child: Text(s, style: type.labelMedium),
                        ),
                      ),
                  ],
                ),
              ],
              if (state == TaskProposalState.failed && message != null) ...[
                const SizedBox(height: 10),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    message!,
                    style: type.caption.copyWith(color: scheme.error),
                  ),
                ),
              ],
              if (proposing) ...[
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    TextButton(
                      onPressed: state == TaskProposalState.working
                          ? null
                          : onDismiss,
                      child: const Text('Not now'),
                    ),
                    FilledButton(
                      onPressed: state == TaskProposalState.working
                          ? null
                          : onAccept,
                      child: Text(
                        state == TaskProposalState.working
                            ? 'Setting up…'
                            : 'Accept',
                      ),
                    ),
                  ],
                ),
              ] else ...[
                const SizedBox(height: 10),
                Semantics(
                  liveRegion: true,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.event_available,
                        size: 18,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Set up · the Desk will run it $when',
                          style: type.label,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One of the reader's tasks, as the list shows it.
typedef TaskRow = ({String id, String title, String when, int runs});

/// The reader's tasks: each with when it runs and how often it has, and a
/// delete on a 48 target. The tasks belong to the reader's account.
class DeskTaskList extends StatelessWidget {
  const DeskTaskList({
    super.key,
    required this.tasks,
    required this.onDelete,
    this.message,
  });

  /// Null while they load.
  final List<TaskRow>? tasks;
  final ValueChanged<String> onDelete;

  /// Why the list cannot be shown (signed out, not connected).
  final String? message;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final list = tasks;
    if (message != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(message!, style: type.caption),
      );
    }
    if (list == null) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (list.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          'No tasks yet. Ask the Desk to do something later ("when next '
          'week’s projections are out, build me a view of the Bills") and '
          'accept its card.',
          style: type.caption,
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final t in list)
          Semantics(
            container: true,
            label: '${t.title}, runs ${t.when}',
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Row(
                children: [
                  const SizedBox(width: 16),
                  Icon(
                    Icons.schedule,
                    size: 20,
                    color: context.qlScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ExcludeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.title,
                            style: type.label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            [
                              t.when,
                              if (t.runs > 0) 'ran ${t.runs}×',
                            ].join(' · '),
                            style: type.metadata,
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Delete ${t.title}',
                    onPressed: () => onDelete(t.id),
                    icon: const Icon(Icons.delete_outline),
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
