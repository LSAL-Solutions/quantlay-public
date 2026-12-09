import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../theme.dart';

/// Where [query] falls in [text]: every literal, case-insensitive match in
/// order, never overlapping. An empty query finds nothing. The search runs
/// over what this device holds; nothing is sent anywhere.
List<TextRange> matchRanges(String text, String query) {
  final q = query.trim();
  if (q.isEmpty || text.isEmpty) return const [];
  return [
    for (final m in RegExp(
      RegExp.escape(q),
      caseSensitive: false,
      unicode: true,
    ).allMatches(text))
      if (m.end > m.start) TextRange(start: m.start, end: m.end),
  ];
}

/// The mark a match wears: the primary's container behind it, and the
/// primary itself behind the match the reader is on.
TextStyle searchMatchStyle(BuildContext context, {bool active = false}) {
  final scheme = context.qlScheme;
  return TextStyle(
    backgroundColor: active ? scheme.primary : scheme.primaryContainer,
    color: active ? scheme.onPrimary : scheme.onPrimaryContainer,
  );
}

/// [text] with every match of [query] marked in [highlightStyle]; the match
/// at [activeIndex] (0-based, in order) wears [activeStyle] instead when it
/// is given. [style] is the words' own style, as a span's root style.
TextSpan highlightMatches(
  String text,
  String query,
  TextStyle? style,
  TextStyle highlightStyle, {
  int activeIndex = -1,
  TextStyle? activeStyle,
}) {
  final ranges = matchRanges(text, query);
  if (ranges.isEmpty) return TextSpan(text: text, style: style);
  var at = 0;
  return TextSpan(
    style: style,
    children: [
      for (final (i, r) in ranges.indexed) ...[
        if (r.start > at) TextSpan(text: text.substring(at, r.start)),
        TextSpan(
          text: text.substring(r.start, (at = r.end)),
          style: i == activeIndex
              ? (activeStyle ?? highlightStyle)
              : highlightStyle,
        ),
      ],
      if (at < text.length) TextSpan(text: text.substring(at)),
    ],
  );
}

/// Find in this chat (assistant-ui's conversation search, owner 2026-09-30,
/// in the site's own theme): one compact bar with the field, where the
/// reader is among the matches ("2 of 5"), the previous and next match and
/// a close. Enter goes to the next match, Shift+Enter to the previous and
/// Escape closes. The thread it searches is kept on this device; nothing is
/// searched on a server.
///
/// It is controlled: [query] is the words searched for, [matchCount] how
/// many matches the thread holds and [current] the 0-based match in view.
class ThreadSearchBar extends StatefulWidget {
  const ThreadSearchBar({
    super.key,
    required this.query,
    required this.matchCount,
    required this.current,
    required this.onChanged,
    required this.onNext,
    required this.onPrevious,
    required this.onClose,
    this.autofocus = true,
    this.hint = 'Find in this chat',
  });
  final String query;
  final int matchCount;

  /// The match in view, 0-based; shown as "current + 1 of matchCount".
  final int current;
  final ValueChanged<String> onChanged;
  final VoidCallback onNext, onPrevious, onClose;
  final bool autofocus;
  final String hint;

  @override
  State<ThreadSearchBar> createState() => _ThreadSearchBarState();
}

class _ThreadSearchBarState extends State<ThreadSearchBar> {
  late final field = TextEditingController(text: widget.query);
  late final focus = FocusNode(onKeyEvent: key);

  KeyEventResult key(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      widget.onClose();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      if (widget.matchCount > 0) {
        HardwareKeyboard.instance.isShiftPressed
            ? widget.onPrevious()
            : widget.onNext();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void didUpdateWidget(covariant ThreadSearchBar old) {
    super.didUpdateWidget(old);
    if (widget.query != field.text) {
      field.value = TextEditingValue(
        text: widget.query,
        selection: TextSelection.collapsed(offset: widget.query.length),
      );
    }
  }

  @override
  void dispose() {
    field.dispose();
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme, type = context.qlType;
    final searching = widget.query.trim().isNotEmpty;
    final count = !searching
        ? ''
        : widget.matchCount == 0
        ? 'No matches'
        : '${(widget.current.clamp(0, widget.matchCount - 1)) + 1} of ${widget.matchCount}';
    final can = widget.matchCount > 0;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(context.qlShapes.xl),
      ),
      child: Padding(
        padding: const EdgeInsets.only(left: 16),
        child: Row(
          children: [
            Icon(Icons.search, size: 20, color: scheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: field,
                focusNode: focus,
                autofocus: widget.autofocus,
                onChanged: widget.onChanged,
                textInputAction: TextInputAction.search,
                // Enter is read as a key (next or previous), so the field
                // keeps its focus instead of closing the keyboard.
                onEditingComplete: () {},
                // 16 or more, so Safari never zooms into the field.
                style: type.bodyLarge.copyWith(color: scheme.onSurface),
                // The bar is the field: no box of its own inside it.
                decoration: InputDecoration(
                  isDense: true,
                  filled: false,
                  contentPadding: EdgeInsets.zero,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  hintText: widget.hint,
                  hintStyle: type.body.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            ),
            if (count.isNotEmpty)
              Semantics(
                liveRegion: true,
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(
                    count,
                    style: type.dataCompact.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            IconButton(
              tooltip: 'Previous match',
              onPressed: can ? widget.onPrevious : null,
              icon: const Icon(Icons.keyboard_arrow_up),
            ),
            IconButton(
              tooltip: 'Next match',
              onPressed: can ? widget.onNext : null,
              icon: const Icon(Icons.keyboard_arrow_down),
            ),
            IconButton(
              tooltip: 'Close search',
              onPressed: widget.onClose,
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }
}
