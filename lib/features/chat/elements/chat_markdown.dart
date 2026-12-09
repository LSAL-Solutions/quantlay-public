import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:markdown/markdown.dart' as md;

import '../../../layout/spacing.dart';
import '../../../platform/external_link.dart';
import '../../../theme.dart';
import 'element_parts.dart';
import 'quote_block.dart';
import 'sources.dart';
import 'thread_search.dart';

/// The Desk's answer as it writes it: markdown (assistant-ui's markdown
/// text, owner 2026-09-30, in the site's own theme). Paragraphs in the
/// answer's body style; headings as bold titles, never display sizes;
/// bullet, numbered and task lists; quotes as [QuoteBlock]s (a last line
/// `— [Title](url)` becomes the quote's source); code in the data face on
/// the high container; rules; strong, emphasis and struck words; https
/// links open in a new tab through the site's link helper (any other
/// address stays words); tables as plain rows that scroll sideways.
///
/// [streaming]: the newest two words wear the primary and settle to the
/// text's ink over 700 ms, restarting on each new text, and a cursor blinks
/// after the last word (as [StreamingWords] does). Under reduced motion the
/// words arrive settled and the cursor stands still.
///
/// [highlight]: a find-in-thread query; its matches are marked, the one at
/// [activeMatch] (0-based, in this answer) marked strongest. Count them with
/// [ChatMarkdown.countMatches].
///
/// [onCite]: when given, `[1]`, `[2]`… in the words become citation chips
/// that call it with the number; [sources] names them for screen readers.
class ChatMarkdown extends StatefulWidget {
  const ChatMarkdown(
    this.text, {
    super.key,
    this.streaming = false,
    this.style,
    this.highlight,
    this.activeMatch = -1,
    this.onCite,
    this.sources = const [],
    this.onLink,
  });
  final String text;
  final bool streaming;

  /// The body style; the answer's bodyLarge by default.
  final TextStyle? style;
  final String? highlight;
  final int activeMatch;
  final ValueChanged<int>? onCite;
  final List<SourceRef> sources;

  /// Opens a tapped link; the site's external link helper by default.
  final ValueChanged<Uri>? onLink;

  /// How many matches of [query] an answer shows, counted as the answer
  /// marks them (inside the drawn words, not the markdown's marks). Pass
  /// [citations] as whether the answer is drawn with an [onCite]: citation
  /// numbers are chips then, and are not searched.
  static int countMatches(
    String markdown,
    String query, {
    bool citations = true,
  }) {
    final counter = _Count();
    _prepare(markdown, citations: citations, query: query, count: counter);
    return counter.n;
  }

  /// The answer's words without their markdown, one block to a line.
  static String plainText(String markdown) =>
      _parse(markdown).map((n) => n.textContent).join('\n');

  @override
  State<ChatMarkdown> createState() => _ChatMarkdownState();
}

class _ChatMarkdownState extends State<ChatMarkdown>
    with SingleTickerProviderStateMixin {
  late final settle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
    value: 1,
  );
  final cursorOn = ValueNotifier(true);
  late final motion = Listenable.merge([settle, cursorOn]);
  Timer? blink;
  List<md.Node> nodes = const [];

  /// One recognizer per link of the current words, kept while they stand.
  final taps = Map<md.Element, TapGestureRecognizer>.identity();

  @override
  void initState() {
    super.initState();
    prepare();
    syncBlink();
  }

  @override
  void didUpdateWidget(covariant ChatMarkdown old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text ||
        old.streaming != widget.streaming ||
        old.highlight != widget.highlight ||
        (old.onCite == null) != (widget.onCite == null)) {
      prepare();
    }
    if (!widget.streaming) {
      settle.value = 1;
    } else if (old.text != widget.text &&
        !MediaQuery.disableAnimationsOf(context)) {
      settle.forward(from: 0);
    }
    syncBlink();
  }

  void prepare() {
    for (final r in taps.values) {
      r.dispose();
    }
    taps.clear();
    nodes = _prepare(
      widget.text,
      citations: widget.onCite != null,
      query: widget.highlight,
      streaming: widget.streaming,
    );
  }

  void syncBlink() {
    if (widget.streaming && blink == null) {
      blink = Timer.periodic(const Duration(milliseconds: 530), (_) {
        if (mounted) cursorOn.value = !cursorOn.value;
      });
    } else if (!widget.streaming) {
      blink?.cancel();
      blink = null;
      cursorOn.value = true;
    }
  }

  TapGestureRecognizer tapFor(md.Element link, Uri uri) => taps.putIfAbsent(
    link,
    () =>
        TapGestureRecognizer()
          ..onTap = () => (widget.onLink ?? openExternalLink)(uri),
  );

  @override
  void dispose() {
    blink?.cancel();
    settle.dispose();
    cursorOn.dispose();
    for (final r in taps.values) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base =
        widget.style ?? context.qlText.bodyLarge ?? context.qlType.bodyLarge;
    final paint = _Paint(this, context, base);
    return Semantics(
      liveRegion: widget.streaming,
      container: true,
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: paint.blocks(nodes, base, 0),
      ),
    );
  }
}

/// Block tags: a word never runs across their edges, and the cursor goes
/// into the last of them.
const _blockTags = {
  'p',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'ul',
  'ol',
  'li',
  'blockquote',
  'x-quote',
  'pre',
  'hr',
  'table',
  'thead',
  'tbody',
  'tr',
  'th',
  'td',
};

final _extensions = md.ExtensionSet(
  const [
    md.FencedCodeBlockSyntax(),
    md.TableSyntax(),
    md.UnorderedListWithCheckboxSyntax(),
    md.OrderedListWithCheckboxSyntax(),
  ],
  [md.StrikethroughSyntax(), md.AutolinkExtensionSyntax()],
);

List<md.Node> _parse(String text) => md.Document(
  extensionSet: _extensions,
  encodeHtml: false,
).parseLines(const LineSplitter().convert(text));

class _Count {
  int n = 0;
}

/// The words as they are drawn: parsed, then marked for quotes, citations,
/// search matches and (while streaming) the newest words and the cursor.
List<md.Node> _prepare(
  String text, {
  required bool citations,
  String? query,
  bool streaming = false,
  _Count? count,
}) {
  var nodes = _normalize(_parse(text));
  if (citations) nodes = _cite(nodes);
  final q = query?.trim() ?? '';
  final counter = count ?? _Count();
  if (q.isNotEmpty) nodes = _mark(nodes, q, counter);
  if (streaming) {
    nodes = _fresh(nodes, _Words());
    nodes = _withCursor(nodes);
  }
  return nodes;
}

md.Element _copy(md.Element e, List<md.Node>? children) {
  final out = children == null
      ? md.Element.empty(e.tag)
      : md.Element(e.tag, children);
  out.attributes.addAll(e.attributes);
  return out;
}

/// Adjacent words joined into one leaf; a code block's closing line break
/// dropped; every blockquote read into its words and source ('x-quote').
List<md.Node> _normalize(List<md.Node> nodes) {
  final out = <md.Node>[];
  for (final n in nodes) {
    if (n is md.Text) {
      if (out.isNotEmpty && out.last is md.Text) {
        out.add(md.Text((out.removeLast() as md.Text).text + n.text));
      } else {
        out.add(n);
      }
    } else if (n is md.Element) {
      if (n.tag == 'code' && n.children != null) {
        final words = n.textContent;
        out.add(
          _copy(n, [
            md.Text(
              words.endsWith('\n')
                  ? words.substring(0, words.length - 1)
                  : words,
            ),
          ]),
        );
      } else if (n.tag == 'blockquote') {
        final split = splitQuoteAttribution(n);
        final quote = md.Element('x-quote', _normalize(split.body));
        if (split.source case final s?) {
          quote.attributes
            ..['title'] = s.title
            ..['url'] = s.url
            ..['site'] = s.site;
        }
        out.add(quote);
      } else {
        out.add(n.children == null ? n : _copy(n, _normalize(n.children!)));
      }
    } else {
      out.add(n);
    }
  }
  return out;
}

/// Every text leaf outside [skip] mapped through [leaf].
List<md.Node> _mapText(
  List<md.Node> nodes,
  List<md.Node> Function(md.Text) leaf, {
  Set<String> skip = const {},
}) => [
  for (final n in nodes)
    if (n is md.Text)
      ...leaf(n)
    else if (n is md.Element && n.children != null && !skip.contains(n.tag))
      _copy(n, _mapText(n.children!, leaf, skip: skip))
    else
      n,
];

final _citation = RegExp(r'\[(\d{1,3})\]');

List<md.Node> _cite(List<md.Node> nodes) => _mapText(nodes, (t) {
  final out = <md.Node>[];
  var at = 0;
  for (final m in _citation.allMatches(t.text)) {
    if (m.start > at) out.add(md.Text(t.text.substring(at, m.start)));
    out.add(md.Element('x-cite', [md.Text(m[0]!)])..attributes['n'] = m[1]!);
    at = m.end;
  }
  if (at == 0) return [t];
  if (at < t.text.length) out.add(md.Text(t.text.substring(at)));
  return out;
}, skip: const {'code', 'pre', 'a'});

List<md.Node> _mark(List<md.Node> nodes, String query, _Count count) =>
    _mapText(nodes, (t) {
      final ranges = matchRanges(t.text, query);
      if (ranges.isEmpty) return [t];
      final out = <md.Node>[];
      var at = 0;
      for (final r in ranges) {
        if (r.start > at) out.add(md.Text(t.text.substring(at, r.start)));
        out.add(
          md.Element('x-mark', [md.Text(r.textInside(t.text))])
            ..attributes['n'] = '${count.n++}',
        );
        at = r.end;
      }
      if (at < t.text.length) out.add(md.Text(t.text.substring(at)));
      return out;
    }, skip: const {'x-cite'});

/// Counting words back from the end of the answer.
class _Words {
  int words = 0;
  bool inWord = false, done = false;

  /// A space, or a block's edge: it ends the word being counted. True once
  /// two words are counted.
  bool space() {
    if (inWord) {
      inWord = false;
      if (++words == 2) done = true;
    }
    return done;
  }
}

/// The newest two words of the answer wrapped as 'x-fresh', walking back
/// from its end.
List<md.Node> _fresh(List<md.Node> nodes, _Words w) {
  final out = <md.Node>[];
  for (var i = nodes.length - 1; i >= 0; i--) {
    final n = nodes[i];
    if (w.done) {
      out.add(n);
    } else if (n is md.Text) {
      final t = n.text;
      var split = -1;
      for (var j = t.length - 1; j >= 0; j--) {
        if (t[j].trim().isEmpty) {
          if (w.space()) {
            split = j + 1;
            break;
          }
        } else {
          w.inWord = true;
        }
      }
      if (split < 0) {
        out.add(md.Element('x-fresh', [n]));
      } else {
        if (split < t.length) {
          out.add(md.Element('x-fresh', [md.Text(t.substring(split))]));
        }
        out.add(md.Text(t.substring(0, split)));
      }
    } else if (n is md.Element) {
      final block = _blockTags.contains(n.tag);
      if (block && w.space()) {
        out.add(n);
        continue;
      }
      out.add(
        n.children == null || n.tag == 'x-cite'
            ? n
            : _copy(n, _fresh(n.children!, w)),
      );
      if (block) w.space();
    } else {
      out.add(n);
    }
  }
  return out.reversed.toList();
}

/// The blinking cursor after the last word: in the last block that holds
/// words, or in a paragraph of its own.
List<md.Node> _withCursor(List<md.Node> nodes) {
  if (nodes.isNotEmpty) {
    final last = nodes.last;
    if (last is md.Element &&
        last.children != null &&
        _blockTags.contains(last.tag)) {
      return [...nodes.sublist(0, nodes.length - 1), _cursorInto(last)];
    }
  }
  return [
    ...nodes,
    md.Element('p', [md.Element.empty('x-cursor')]),
  ];
}

md.Element _cursorInto(md.Element e) {
  final kids = e.children!;
  if (kids.isNotEmpty) {
    final last = kids.last;
    if (last is md.Element &&
        last.children != null &&
        (_blockTags.contains(last.tag) ||
            (e.tag == 'pre' && last.tag == 'code'))) {
      return _copy(e, [...kids.sublist(0, kids.length - 1), _cursorInto(last)]);
    }
  }
  return _copy(e, [...kids, md.Element.empty('x-cursor')]);
}

/// Walks the prepared words into widgets and spans.
class _Paint {
  _Paint(this.state, this.context, this.base);
  final _ChatMarkdownState state;
  final BuildContext context;
  final TextStyle base;
  late final scheme = context.qlScheme;
  late final type = context.qlType;
  late final shapes = context.qlShapes;
  late final still = MediaQuery.disableAnimationsOf(context);

  /// The data face, sized to the words around it, with no ink of its own
  /// (a fresh word's tint reaches inside it).
  TextStyle mono(TextStyle around, {double scale = .9}) => TextStyle(
    fontFamily: type.data.fontFamily,
    fontFamilyFallback: type.data.fontFamilyFallback,
    fontSize: (around.fontSize ?? 15) * scale,
    fontVariations: const [],
    fontWeight: FontWeight.w400,
  );

  List<Widget> blocks(List<md.Node> nodes, TextStyle style, int depth) {
    final out = <Widget>[];
    final run = <md.Node>[];
    void flush() {
      if (run.every((n) => n is md.Text && n.text.trim().isEmpty)) {
        run.clear();
        return;
      }
      out.add(inline(List.of(run), style));
      run.clear();
    }

    for (final n in nodes) {
      if (n is md.Element && _blockTags.contains(n.tag)) {
        flush();
        out.add(block(n, style, depth));
      } else {
        run.add(n);
      }
    }
    flush();
    return out;
  }

  Widget column(List<Widget> children, {QSpace gap = QSpace.snug}) =>
      children.length == 1
      ? children.single
      : QColumn(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          gap: gap,
          children: children,
        );

  Widget block(md.Element e, TextStyle style, int depth) {
    final kids = e.children ?? const <md.Node>[];
    final ink = style.color ?? scheme.onSurface;
    switch (e.tag) {
      case 'p':
        return inline(kids, style);
      case 'h1':
        return heading(
          kids,
          context.qlText.titleMedium ?? type.finding,
          ink,
          FontWeight.w600,
        );
      case 'h2':
        return heading(
          kids,
          context.qlText.titleSmall ?? type.bodyEmphasis,
          ink,
          FontWeight.w700,
        );
      case 'h3' || 'h4' || 'h5' || 'h6':
        return heading(kids, type.label, ink, FontWeight.w700);
      case 'ul' || 'ol':
        return list(e, style, depth);
      case 'x-quote':
        final url = e.attributes['url'];
        return QuoteBlock.rich(
          source: url == null
              ? null
              : QuoteSource(
                  title: e.attributes['title'] ?? url,
                  url: url,
                  site: e.attributes['site'] ?? siteOf(url),
                ),
          child: column(blocks(kids, style, depth)),
        );
      case 'pre':
        final code = kids.whereType<md.Element>().where((c) => c.tag == 'code');
        return DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(shapes.md),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(12),
            child: inline(
              code.isEmpty ? kids : code.first.children ?? const [],
              style.merge(mono(style)).copyWith(height: 1.5),
            ),
          ),
        );
      case 'hr':
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: const Divider(),
        );
      case 'table':
        return table(e, style);
      default:
        return column(blocks(kids, style, depth));
    }
  }

  Widget heading(List<md.Node> kids, TextStyle role, Color ink, FontWeight w) =>
      Semantics(
        header: true,
        child: inline(kids, weighted(role, w).copyWith(color: ink)),
      );

  Widget list(md.Element e, TextStyle style, int depth) {
    final ordered = e.tag == 'ol';
    final start = int.tryParse(e.attributes['start'] ?? '') ?? 1;
    final items = [
      for (final c in e.children ?? const <md.Node>[])
        if (c is md.Element && c.tag == 'li') c,
    ];
    final size = style.fontSize ?? 15;
    final lineHeight = size * (style.height ?? 1.5);
    final marker = ordered
        ? '${start + items.length - 1}.'.length * size * .62 + 8
        : size * 1.3;
    final markerStyle = style.copyWith(color: scheme.onSurfaceVariant);
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.hair,
      children: [
        for (final (i, item) in items.indexed)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: marker,
                child: switch (item.children?.firstOrNull) {
                  md.Element(tag: 'input', :final attributes) => SizedBox(
                    height: lineHeight,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Icon(
                        attributes['checked'] == 'true'
                            ? Icons.check_box
                            : Icons.check_box_outline_blank,
                        size: size * 1.1,
                        color: scheme.onSurfaceVariant,
                        semanticLabel: attributes['checked'] == 'true'
                            ? 'Done'
                            : 'Not done',
                      ),
                    ),
                  ),
                  _ => ExcludeSemantics(
                    child: Text(
                      ordered
                          ? '${start + i}.'
                          : depth.isEven
                          ? '•'
                          : '–',
                      style: markerStyle,
                    ),
                  ),
                },
              ),
              Expanded(
                child: column(
                  blocks(
                    [
                      for (final c in item.children ?? const <md.Node>[])
                        if (!(c is md.Element && c.tag == 'input')) c,
                    ],
                    style,
                    depth + 1,
                  ),
                  gap: QSpace.tight,
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget table(md.Element e, TextStyle style) {
    final rows = <(bool, List<md.Element>)>[];
    for (final section
        in (e.children ?? const <md.Node>[]).whereType<md.Element>()) {
      for (final tr
          in (section.children ?? const <md.Node>[]).whereType<md.Element>()) {
        rows.add((
          section.tag == 'thead',
          (tr.children ?? const <md.Node>[]).whereType<md.Element>().toList(),
        ));
      }
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    final columns = rows
        .map((r) => r.$2.length)
        .reduce((a, b) => a > b ? a : b);
    final cellStyle = type.body.copyWith(color: style.color);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        defaultVerticalAlignment: TableCellVerticalAlignment.top,
        border: TableBorder(
          horizontalInside: BorderSide(color: scheme.outlineVariant),
          bottom: BorderSide(color: scheme.outlineVariant),
        ),
        children: [
          for (final (head, cells) in rows)
            TableRow(
              children: [
                for (var c = 0; c < columns; c++)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 6, 16, 6),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 240),
                      child: c < cells.length
                          ? inline(
                              cells[c].children ?? const [],
                              head
                                  ? weighted(cellStyle, FontWeight.w600)
                                  : cellStyle,
                              align: switch (cells[c].attributes['align']) {
                                'right' => TextAlign.right,
                                'center' => TextAlign.center,
                                _ => TextAlign.start,
                              },
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  static bool _live(List<md.Node> nodes) => nodes.any(
    (n) =>
        n is md.Element &&
        (n.tag == 'x-fresh' ||
            n.tag == 'x-cursor' ||
            (n.children != null && _live(n.children!))),
  );

  Widget inline(
    List<md.Node> nodes,
    TextStyle style, {
    TextAlign align = TextAlign.start,
  }) {
    Widget draw() => Text.rich(
      TextSpan(
        style: style,
        children: spans(nodes, style.color ?? scheme.onSurface, null),
      ),
      textAlign: align,
    );
    if (!_live(nodes)) return draw();
    return AnimatedBuilder(animation: state.motion, builder: (_, _) => draw());
  }

  List<InlineSpan> spans(
    List<md.Node> nodes,
    Color ink,
    TapGestureRecognizer? tap,
  ) => [for (final n in nodes) span(n, ink, tap)];

  InlineSpan span(md.Node n, Color ink, TapGestureRecognizer? tap) {
    if (n is md.Text) {
      return TextSpan(
        text: n.text,
        recognizer: tap,
        mouseCursor: tap == null ? null : SystemMouseCursors.click,
      );
    }
    final e = n as md.Element;
    final kids = e.children ?? const <md.Node>[];
    switch (e.tag) {
      case 'strong' || 'b':
        return TextSpan(
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontVariations: [FontVariation('wght', 700)],
          ),
          children: spans(kids, ink, tap),
        );
      case 'em' || 'i':
        return TextSpan(
          style: const TextStyle(fontStyle: FontStyle.italic),
          children: spans(kids, ink, tap),
        );
      case 'del' || 's':
        return TextSpan(
          style: const TextStyle(decoration: TextDecoration.lineThrough),
          children: spans(kids, ink, tap),
        );
      case 'code':
        return TextSpan(
          style: mono(base)
              .copyWith(backgroundColor: scheme.surfaceContainerHigh),
          children: spans(kids, ink, tap),
        );
      case 'a':
        final uri = Uri.tryParse(e.attributes['href'] ?? '');
        final openable =
            uri != null &&
            (uri.scheme == 'https' ||
                (state.widget.onLink != null && uri.scheme == 'http'));
        if (!openable) return TextSpan(children: spans(kids, ink, tap));
        return TextSpan(
          style: TextStyle(
            color: scheme.primary,
            decoration: TextDecoration.underline,
            decorationColor: scheme.primary,
          ),
          children: spans(kids, scheme.primary, state.tapFor(e, uri)),
        );
      case 'br':
        return const TextSpan(text: '\n');
      case 'img':
        return TextSpan(text: e.attributes['alt'] ?? '', recognizer: tap);
      case 'input':
        return TextSpan(
          text: e.attributes['checked'] == 'true' ? '[x] ' : '[ ] ',
        );
      case 'x-fresh':
        return TextSpan(
          style: TextStyle(
            color: Color.lerp(
              scheme.primary,
              ink,
              still ? 1 : state.settle.value,
            ),
          ),
          children: spans(kids, ink, tap),
        );
      case 'x-mark':
        final active = e.attributes['n'] == '${state.widget.activeMatch}';
        final mark = searchMatchStyle(context, active: active);
        return TextSpan(
          style: mark,
          children: spans(kids, mark.color ?? ink, tap),
        );
      case 'x-cite':
        final index = int.parse(e.attributes['n']!);
        final onCite = state.widget.onCite;
        final title = state.widget.sources
            .where((s) => s.index == index)
            .firstOrNull
            ?.title;
        return WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: CitationChip(
            index: index,
            title: title,
            onTap: onCite == null ? null : () => onCite(index),
          ),
        );
      case 'x-cursor':
        return TextSpan(
          text: ' ●',
          semanticsLabel: '',
          style: TextStyle(
            fontSize: (base.fontSize ?? 15) * .6,
            color: still || state.cursorOn.value
                ? scheme.primary
                : Colors.transparent,
          ),
        );
      default:
        return TextSpan(children: spans(kids, ink, tap));
    }
  }
}
