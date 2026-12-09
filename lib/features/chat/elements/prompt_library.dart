import 'package:flutter/material.dart';

import '../../../layout/compact_layout.dart';
import '../../../theme.dart';
import 'thread_search.dart';

/// A shelf of ready questions: its title ("Game picks", "Player props"),
/// its mark and its questions.
typedef PromptCategory = ({String title, IconData icon, List<String> prompts});

/// Ready questions by kind (assistant-ui's prompt library, owner
/// 2026-09-30, in the site's own theme), for the chat's empty state and the
/// composer's sheet: the shelves as M3 choice chips (a sideways row on a
/// phone, wrapping wider), then the chosen shelf's questions as rows on 48
/// targets. With [searchable] a field above finds a question on any shelf,
/// its words marked. Tapping a question hands it to [onPick]; the library
/// never sends anything itself.
class PromptLibrary extends StatefulWidget {
  const PromptLibrary({
    super.key,
    required this.categories,
    required this.onPick,
    this.searchable = false,
    this.initialCategory = 0,
  });
  final List<PromptCategory> categories;
  final ValueChanged<String> onPick;
  final bool searchable;
  final int initialCategory;

  @override
  State<PromptLibrary> createState() => _PromptLibraryState();
}

class _PromptLibraryState extends State<PromptLibrary> {
  late int chosen = widget.initialCategory;
  final query = TextEditingController();

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final categories = widget.categories;
    if (categories.isEmpty) return const SizedBox.shrink();
    final scheme = context.qlScheme, type = context.qlType;
    final shelf = chosen.clamp(0, categories.length - 1);
    final q = query.text.trim();
    final List<(String, String?)> rows = q.isEmpty
        ? [for (final p in categories[shelf].prompts) (p, null)]
        : [
            for (final c in categories)
              for (final p in c.prompts)
                if (matchRanges(p, q).isNotEmpty) (p, c.title),
          ];
    final chips = [
      for (final (i, c) in categories.indexed)
        ChoiceChip(
          key: ValueKey('prompt-shelf-$i'),
          avatar: Icon(c.icon, size: 18),
          label: Text(c.title),
          selected: q.isEmpty && i == shelf,
          showCheckmark: false,
          materialTapTargetSize: MaterialTapTargetSize.padded,
          onSelected: (_) => setState(() {
            chosen = i;
            query.clear();
          }),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.searchable) ...[
          TextField(
            controller: query,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search questions',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: q.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () => setState(query.clear),
                      icon: const Icon(Icons.close),
                    ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        // The translation layer's M3 selection chips: 8 corners, the
        // outline at rest, the clay's container when chosen.
        QuantlayComponentThemes.readingSelection(
          child: QCompact.of(context)
              ? SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final (i, chip) in chips.indexed) ...[
                        if (i > 0) const SizedBox(width: 8),
                        chip,
                      ],
                    ],
                  ),
                )
              : Wrap(spacing: 8, children: chips),
        ),
        const SizedBox(height: 4),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            child: Text(
              q.isEmpty ? 'No questions here yet.' : 'No questions match “$q”.',
              style: type.caption,
            ),
          ),
        for (final (prompt, shelfTitle) in rows)
          Semantics(
            button: true,
            label: shelfTitle == null ? prompt : '$prompt, $shelfTitle',
            excludeSemantics: true,
            child: InkWell(
              onTap: () => widget.onPick(prompt),
              borderRadius: BorderRadius.circular(context.qlShapes.md),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text.rich(
                              highlightMatches(
                                prompt,
                                q,
                                type.body.copyWith(color: scheme.onSurface),
                                searchMatchStyle(context),
                              ),
                            ),
                            if (shelfTitle != null)
                              Text(shelfTitle, style: type.metadata),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        Icons.north_west,
                        size: 16,
                        color: scheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
