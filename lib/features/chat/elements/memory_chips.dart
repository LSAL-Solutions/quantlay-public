import 'package:flutter/material.dart';

import '../../../theme.dart';

/// One thing the Desk keeps about the reader ("Follows the Chiefs", "Likes
/// player props"). [fresh] marks what it kept from this turn.
typedef ChatMemory = ({String id, String text, bool fresh});

/// What the Desk remembers (assistant-ui's memory chips, owner 2026-09-30,
/// in the site's own theme): a header ("Memory", or "Remembered 2" when this
/// turn kept something) with "Kept on this device", then each memory as an
/// M3 input chip, the fresh ones in the primary's container. With
/// [onRemove] each chip has its forget mark. Memories live on the reader's
/// device only (the owner's rule: no reader data on the servers).
class MemoryChips extends StatelessWidget {
  const MemoryChips({super.key, required this.memories, this.onRemove});
  final List<ChatMemory> memories;

  /// Forgets the memory with this id; without it the chips are words only.
  final ValueChanged<String>? onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme, type = context.qlType;
    final fresh = memories.where((m) => m.fresh).length;
    final heading = fresh == 0 ? 'Memory' : 'Remembered $fresh';
    return Semantics(
      container: true,
      label: '$heading, kept on this device',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Row(
              children: [
                Icon(
                  Icons.psychology_outlined,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Text(heading, style: type.labelMedium),
                Flexible(
                  child: Text(
                    ' · Kept on this device',
                    style: type.caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          if (memories.isNotEmpty) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                for (final m in memories)
                  InputChip(
                    key: ValueKey('memory-${m.id}'),
                    label: Text(
                      m.text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    labelStyle: context.qlText.labelLarge?.copyWith(
                      color: m.fresh
                          ? scheme.onPrimaryContainer
                          : scheme.onSurface,
                    ),
                    backgroundColor: m.fresh
                        ? scheme.primaryContainer
                        : scheme.surfaceContainerHigh,
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(context.qlShapes.sm),
                    ),
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    isEnabled: true,
                    onDeleted: onRemove == null ? null : () => onRemove!(m.id),
                    deleteIcon: const Icon(Icons.close, size: 16),
                    deleteIconColor: m.fresh
                        ? scheme.onPrimaryContainer
                        : scheme.onSurfaceVariant,
                    deleteButtonTooltipMessage: 'Forget “${m.text}”',
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
