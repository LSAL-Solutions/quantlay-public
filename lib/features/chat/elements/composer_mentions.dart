import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../theme.dart';
import 'element_parts.dart';

/// What a mention names. Coaches are people, keyed by person (a coach is
/// never the team's slot); [member] and [desk] belong to a channel.
enum MentionKind {
  player('Players', Icons.sports_football_outlined),
  team('Teams', Icons.shield_outlined),
  game('Games', Icons.stadium_outlined),
  coach('Coaches', Icons.person_outline),
  member('Members', Icons.group_outlined),
  desk('The Desk', Icons.auto_awesome_outlined);

  const MentionKind(this.plural, this.icon);
  final String plural;
  final IconData icon;
}

/// One thing a reader can mention: its kind, its key, the name it shows,
/// a line under the name ("QB · KC") and an image address for its avatar.
@immutable
class MentionItem {
  const MentionItem({
    required this.kind,
    required this.id,
    required this.label,
    this.subtitle,
    this.avatar,
  });
  final MentionKind kind;
  final String id, label;
  final String? subtitle, avatar;

  /// The Desk itself (`@desk`).
  static const desk = MentionItem(
    kind: MentionKind.desk,
    id: 'desk',
    label: 'desk',
    subtitle: 'Ask the Desk in this channel',
  );

  /// The mention as the text carries it to the Desk: `@[label](kind:id)`.
  String get token => '@[$label](${kind.name}:$id)';

  @override
  bool operator ==(Object other) =>
      other is MentionItem && other.kind == kind && other.id == id;

  @override
  int get hashCode => Object.hash(kind, id);
}

/// Finds mentions: [kind] narrows to one kind (null: every kind) and
/// [query] is what the reader typed after the @ (empty: the kind's first
/// few).
typedef MentionSource = Future<List<MentionItem>> Function(
  MentionKind? kind,
  String query,
);

/// A mention in the text and the characters its chip covers.
typedef PlacedMention = ({MentionItem item, TextRange range});

class _Placed {
  _Placed(this.item, this.start, this.end);
  final MentionItem item;
  int start, end;
}

/// The composer's text with mentions in it (assistant-ui's composer
/// mentions, owner 2026-09-30, in the site's own theme). A mention stands in
/// the field as `@Name`, tinted as a chip, and is one piece: a backspace
/// into it takes the whole chip, and the caret steps over it. [mentions]
/// lists them with their ranges; [plainTextWithTokens] gives the text with
/// each as `@[label](kind:id)` for the Desk.
class MentionComposerController extends TextEditingController {
  MentionComposerController({super.text});
  final _placed = <_Placed>[];

  List<PlacedMention> get mentions => [
    for (final m in _placed)
      (item: m.item, range: TextRange(start: m.start, end: m.end)),
  ];

  /// The @ being typed at the caret: where the @ stands and the words
  /// after it. Null when the caret is not in one (an @ must open the text
  /// or follow a space, and the words after it end at a line's end).
  ({int at, String query})? get activeQuery {
    final selection = value.selection;
    if (!selection.isValid || !selection.isCollapsed) return null;
    final caret = selection.baseOffset, t = text;
    if (caret > t.length) return null;
    var spaces = 0;
    for (var i = caret - 1; i >= 0 && caret - i <= 40; i--) {
      final c = t[i];
      if (c == '@') {
        if (i > 0 && t[i - 1].trim().isNotEmpty) return null;
        if (_placed.any((m) => i >= m.start && i < m.end)) return null;
        final query = t.substring(i + 1, caret);
        if (query.startsWith(' ')) return null;
        return (at: i, query: query);
      }
      if (c == '\n') return null;
      if (c == ' ' && ++spaces > 2) return null;
    }
    return null;
  }

  /// Puts [item] in as a chip where the @ being typed stands (or at the
  /// caret), with a space after it, and leaves the caret past the space.
  void insertMention(MentionItem item) {
    final query = activeQuery;
    final selection = value.selection;
    final t = text;
    final start = query?.at ?? (selection.isValid ? selection.start : t.length);
    final end = query == null
        ? (selection.isValid ? selection.end : t.length)
        : query.at + 1 + query.query.length;
    final chip = '@${item.label}';
    final spaced = end < t.length && t[end] == ' ';
    final inserted = spaced ? chip : '$chip ';
    final delta = inserted.length - (end - start);
    _placed.removeWhere((m) => m.start < end && m.end > start);
    for (final m in _placed) {
      if (m.start >= end) {
        m.start += delta;
        m.end += delta;
      }
    }
    _placed
      ..add(_Placed(item, start, start + chip.length))
      ..sort((a, b) => a.start.compareTo(b.start));
    super.value = TextEditingValue(
      text: t.replaceRange(start, end, inserted),
      selection: TextSelection.collapsed(offset: start + chip.length + 1),
    );
  }

  /// The text with each mention written as its token, `@[label](kind:id)`.
  String plainTextWithTokens() {
    var out = text;
    for (final m in _placed.reversed) {
      out = out.replaceRange(m.start, m.end, m.item.token);
    }
    return out;
  }

  @override
  set value(TextEditingValue next) {
    final previous = super.value;
    if (_placed.isEmpty) {
      super.value = next;
      return;
    }
    if (next.text == previous.text) {
      super.value = next.copyWith(
        selection: _snap(next.selection, previous.selection),
      );
      return;
    }
    final old = previous.text, now = next.text;
    // The edit: the text between the common start and the common end.
    final most = math.min(old.length, now.length);
    var p = 0;
    while (p < most && old.codeUnitAt(p) == now.codeUnitAt(p)) {
      p++;
    }
    var s = 0;
    while (s < old.length - p &&
        s < now.length - p &&
        old.codeUnitAt(old.length - 1 - s) ==
            now.codeUnitAt(now.length - 1 - s)) {
      s++;
    }
    final oldEnd = old.length - s, newEnd = now.length - s;
    bool touches(_Placed m) =>
        (m.start < oldEnd && m.end > p) ||
        (oldEnd == p && p > m.start && p < m.end);
    final touched = _placed.where(touches).toList();
    final composing = next.composing.isValid && !next.composing.isCollapsed;
    if (touched.isNotEmpty && newEnd == p && !composing) {
      // A deletion into a chip takes the whole chip.
      final from = math.min(p, touched.map((m) => m.start).reduce(math.min));
      final to = math.max(oldEnd, touched.map((m) => m.end).reduce(math.max));
      _placed.removeWhere(touched.contains);
      for (final m in _placed) {
        if (m.start >= to) {
          m.start -= to - from;
          m.end -= to - from;
        }
      }
      super.value = TextEditingValue(
        text: old.replaceRange(from, to, ''),
        selection: TextSelection.collapsed(offset: from),
      );
      return;
    }
    // Typing inside a chip makes it words again; the rest move with the
    // edit.
    _placed.removeWhere(touched.contains);
    final delta = (newEnd - p) - (oldEnd - p);
    for (final m in _placed) {
      if (m.start >= oldEnd) {
        m.start += delta;
        m.end += delta;
      }
    }
    // A chip whose words no longer stand where it was is let go.
    _placed.removeWhere(
      (m) =>
          m.end > now.length ||
          now.substring(m.start, m.end) != '@${m.item.label}',
    );
    super.value = next.copyWith(
      selection: _snap(next.selection, previous.selection),
    );
  }

  /// The caret steps over a chip, never into it; a selection that cuts a
  /// chip takes all of it.
  TextSelection _snap(TextSelection next, TextSelection previous) {
    if (!next.isValid) return next;
    if (next.isCollapsed) {
      final at = next.baseOffset;
      for (final m in _placed) {
        if (at > m.start && at < m.end) {
          final from = previous.isValid ? previous.baseOffset : at;
          final offset = from <= m.start
              ? m.end
              : from >= m.end
              ? m.start
              : (at - m.start < m.end - at ? m.start : m.end);
          return TextSelection.collapsed(offset: offset);
        }
      }
      return next;
    }
    var start = next.start, end = next.end;
    for (final m in _placed) {
      if (start > m.start && start < m.end) start = m.start;
      if (end > m.start && end < m.end) end = m.end;
    }
    return next.baseOffset <= next.extentOffset
        ? TextSelection(baseOffset: start, extentOffset: end)
        : TextSelection(baseOffset: end, extentOffset: start);
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (_placed.isEmpty || (withComposing && value.isComposingRangeValid)) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final scheme = Theme.of(context).colorScheme;
    final chip = TextStyle(
      color: scheme.onPrimaryContainer,
      backgroundColor: scheme.primaryContainer,
    );
    final t = text;
    var at = 0;
    return TextSpan(
      style: style,
      children: [
        for (final m in _placed)
          if (m.end <= t.length) ...[
            if (m.start > at) TextSpan(text: t.substring(at, m.start)),
            TextSpan(text: t.substring(m.start, (at = m.end)), style: chip),
          ],
        if (at < t.length) TextSpan(text: t.substring(at)),
      ],
    );
  }
}

sealed class _Row {
  const _Row();
}

class _Heading extends _Row {
  const _Heading(this.kind);
  final MentionKind kind;
}

class _Shelf extends _Row {
  const _Shelf(this.kind);
  final MentionKind kind;
}

class _Item extends _Row {
  const _Item(this.item);
  final MentionItem item;
}

/// The mention list over the composer (assistant-ui's composer mentions,
/// in the site's own theme): typing @ opens it above the field. With
/// nothing typed yet it offers the kinds (Players, Teams, Games, Coaches,
/// and in a channel Members and the Desk itself); a kind opened, or words
/// typed, it lists what [source] finds, at most six, grouped under small
/// kind labels. Up and down move, Enter or Tab picks, Escape closes it;
/// on a phone a tap picks. Picking puts the chip into [controller] and
/// tells [onPicked].
///
/// Wrap the composer in it and hand it the field's [focusNode]: it reads
/// the keys on that node, ahead of the composer's own Enter.
class MentionOverlay extends StatefulWidget {
  const MentionOverlay({
    super.key,
    required this.controller,
    required this.source,
    required this.focusNode,
    required this.child,
    this.onPicked,
    this.kinds = const [
      MentionKind.player,
      MentionKind.team,
      MentionKind.game,
      MentionKind.coach,
    ],
    this.maxRows = 6,
  });
  final MentionComposerController controller;
  final MentionSource source;
  final FocusNode focusNode;
  final Widget child;
  final ValueChanged<MentionItem>? onPicked;

  /// The kinds offered, in order; a channel adds member and desk.
  final List<MentionKind> kinds;
  final int maxRows;

  @override
  State<MentionOverlay> createState() => _MentionOverlayState();
}

class _MentionOverlayState extends State<MentionOverlay> {
  final portal = OverlayPortalController();
  final link = LayerLink();
  FocusOnKeyEventCallback? previousKeys;
  ({int at, String query})? query;
  MentionKind? shelf;
  List<_Row> rows = const [];
  int highlighted = 0, serial = 0;
  int? dismissedAt;
  double width = 320;

  List<_Row> get picks => [
    for (final r in rows)
      if (r is! _Heading) r,
  ];

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(changed);
    widget.focusNode.addListener(changed);
    previousKeys = widget.focusNode.onKeyEvent;
    widget.focusNode.onKeyEvent = keys;
  }

  @override
  void didUpdateWidget(covariant MentionOverlay old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(changed);
      widget.controller.addListener(changed);
    }
    if (old.focusNode != widget.focusNode) {
      old.focusNode
        ..removeListener(changed)
        ..onKeyEvent = previousKeys;
      previousKeys = widget.focusNode.onKeyEvent;
      widget.focusNode
        ..addListener(changed)
        ..onKeyEvent = keys;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(changed);
    widget.focusNode.removeListener(changed);
    // A newer overlay on the same field may have taken the keys already.
    if (widget.focusNode.onKeyEvent == keys) {
      widget.focusNode.onKeyEvent = previousKeys;
    }
    super.dispose();
  }

  void hide() {
    serial++;
    if (portal.isShowing) portal.hide();
    if (rows.isNotEmpty || shelf != null) {
      setState(() {
        rows = const [];
        shelf = null;
      });
    }
  }

  void changed() {
    final q = widget.controller.activeQuery;
    if (q == null || !widget.focusNode.hasFocus) {
      query = null;
      dismissedAt = null;
      return hide();
    }
    if (q.at == dismissedAt) return hide();
    if (query != null && query!.at != q.at) shelf = null;
    if (query == q && portal.isShowing) return;
    query = q;
    find();
  }

  Future<void> find() async {
    final q = query;
    if (q == null) return;
    final ticket = ++serial;
    final words = q.query.trim();
    if (words.isEmpty && shelf == null) {
      return show([
        for (final k in widget.kinds)
          if (k == MentionKind.desk)
            const _Item(MentionItem.desk)
          else
            _Shelf(k),
      ]);
    }
    List<MentionItem> found;
    try {
      found = await widget.source(shelf, words);
    } catch (_) {
      found = const [];
    }
    if (!mounted || ticket != serial) return;
    final items = [
      for (final item in found)
        if (widget.kinds.contains(item.kind) &&
            (shelf == null || item.kind == shelf))
          item,
    ].take(widget.maxRows).toList();
    // Grouped by kind, the kinds in the order they are offered.
    final grouped = <_Row>[];
    for (final k in widget.kinds) {
      final of = items.where((i) => i.kind == k).toList();
      if (of.isEmpty) continue;
      grouped
        ..add(_Heading(k))
        ..addAll(of.map(_Item.new));
    }
    show(grouped);
  }

  void show(List<_Row> next) {
    if (next.isEmpty) return hide();
    setState(() {
      rows = next;
      highlighted = 0;
    });
    if (!portal.isShowing) portal.show();
  }

  void pick(_Row row) {
    switch (row) {
      case _Shelf(:final kind):
        shelf = kind;
        find();
      case _Item(:final item):
        widget.controller.insertMention(item);
        widget.onPicked?.call(item);
        hide();
      case _Heading():
        break;
    }
  }

  KeyEventResult keys(FocusNode node, KeyEvent event) {
    if (!mounted) {
      return previousKeys?.call(node, event) ?? KeyEventResult.ignored;
    }
    if (portal.isShowing && event is! KeyUpEvent && picks.isNotEmpty) {
      final k = event.logicalKey;
      if (k == LogicalKeyboardKey.arrowDown ||
          k == LogicalKeyboardKey.arrowUp) {
        final step = k == LogicalKeyboardKey.arrowDown ? 1 : -1;
        setState(() => highlighted = (highlighted + step) % picks.length);
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.enter ||
          k == LogicalKeyboardKey.numpadEnter ||
          k == LogicalKeyboardKey.tab) {
        pick(picks[highlighted.clamp(0, picks.length - 1)]);
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.escape) {
        dismissedAt = query?.at;
        hide();
        return KeyEventResult.handled;
      }
    }
    return previousKeys?.call(node, event) ?? KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (box.hasBoundedWidth) width = math.min(box.maxWidth, 420);
      return OverlayPortal(
        controller: portal,
        overlayChildBuilder: (context) => Positioned(
          left: 0,
          top: 0,
          width: width,
          child: CompositedTransformFollower(
            link: link,
            showWhenUnlinked: false,
            targetAnchor: Alignment.topLeft,
            followerAnchor: Alignment.bottomLeft,
            offset: const Offset(0, -6),
            // Inside the field's tap region: a tap on the list does not
            // take the field's focus away before it picks.
            child: TextFieldTapRegion(child: _panel(context)),
          ),
        ),
        child: CompositedTransformTarget(link: link, child: widget.child),
      );
    },
  );

  Widget _panel(BuildContext context) {
    final scheme = context.qlScheme, type = context.qlType;
    final selectable = picks;
    return Semantics(
      container: true,
      label: shelf == null ? 'Mention' : 'Mention: ${shelf!.plural}',
      child: Material(
        color: scheme.surfaceContainer,
        elevation: 3,
        shadowColor: scheme.shadow,
        borderRadius: BorderRadius.circular(context.qlShapes.md),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final row in rows)
                switch (row) {
                  _Heading(:final kind) => Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                    child: Text(kind.plural, style: type.kicker),
                  ),
                  _Shelf(:final kind) => _MentionRow(
                    highlighted: selectable.indexOf(row) == highlighted,
                    onTap: () => pick(row),
                    onHover: () =>
                        setState(() => highlighted = selectable.indexOf(row)),
                    leading: _Avatar(kind: kind),
                    label: kind.plural,
                    trailing: Icon(
                      Icons.chevron_right,
                      size: 18,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  _Item(:final item) => _MentionRow(
                    highlighted: selectable.indexOf(row) == highlighted,
                    onTap: () => pick(row),
                    onHover: () =>
                        setState(() => highlighted = selectable.indexOf(row)),
                    leading: _Avatar(kind: item.kind, item: item),
                    label: item.kind == MentionKind.desk ? '@desk' : item.label,
                    subtitle: item.subtitle,
                  ),
                },
            ],
          ),
        ),
      ),
    );
  }
}

class _MentionRow extends StatelessWidget {
  const _MentionRow({
    required this.highlighted,
    required this.onTap,
    required this.onHover,
    required this.leading,
    required this.label,
    this.subtitle,
    this.trailing,
  });
  final bool highlighted;
  final VoidCallback onTap, onHover;
  final Widget leading;
  final String label;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme, type = context.qlType;
    return Semantics(
      button: true,
      selected: highlighted,
      label: [label, ?subtitle].join(', '),
      excludeSemantics: true,
      child: ColoredBox(
        color: highlighted
            ? scheme.surfaceContainerHighest
            : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          onHover: (on) {
            if (on) onHover();
          },
          canRequestFocus: false,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  leading,
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: type.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (subtitle != null && subtitle!.isNotEmpty)
                          Text(
                            subtitle!,
                            style: type.caption,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                  ?trailing,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.kind, this.item});
  final MentionKind kind;
  final MentionItem? item;

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme;
    final avatar = item?.avatar;
    const size = 28.0;
    return ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: scheme.surfaceContainerHighest,
              child: Icon(kind.icon, size: 16, color: scheme.onSurfaceVariant),
            ),
            if (avatar != null && isOpenableLink(avatar))
              Image.network(
                avatar,
                fit: BoxFit.cover,
                cacheWidth: (size * MediaQuery.devicePixelRatioOf(context))
                    .round(),
                excludeFromSemantics: true,
                frameBuilder: (context, child, frame, sync) =>
                    frame == null && !sync ? const SizedBox.shrink() : child,
                errorBuilder: (context, error, stack) =>
                    const SizedBox.shrink(),
              ),
          ],
        ),
      ),
    );
  }
}
