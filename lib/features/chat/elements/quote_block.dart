import 'package:flutter/material.dart';
import 'package:markdown/markdown.dart' as md;

import '../../../layout/spacing.dart';
import '../../../model/game_clock.dart';
import '../../../theme.dart';
import 'element_parts.dart';

/// Where quoted words come from: the piece's title and address, the site
/// that ran it and, when known, the day it ran.
@immutable
class QuoteSource {
  const QuoteSource({
    required this.title,
    required this.url,
    required this.site,
    this.published,
  });
  final String title, url, site;
  final DateTime? published;
}

/// Words the Desk quotes from a piece it read (assistant-ui's quote, owner
/// 2026-09-30, in the site's own theme): a rule in the primary at the left,
/// the quoted words in the answer's own body style, and under them the
/// source line (the site, the title as a link, the day it ran). The whole
/// source line is the link, on a 48 target, and opens in a new tab.
class QuoteBlock extends StatelessWidget {
  const QuoteBlock(String this.text, {super.key, this.source}) : child = null;

  /// Quoted words already laid out (a markdown quote's paragraphs).
  const QuoteBlock.rich({super.key, required Widget this.child, this.source})
    : text = null;
  final String? text;
  final Widget? child;
  final QuoteSource? source;

  @override
  Widget build(BuildContext context) {
    // A quotation on the well's tone, never a bar down its side (owner
    // 2026-10-17, the polish pass: no rules or accent borders).
    return DecoratedBox(
      decoration: BoxDecoration(
        color: QuantlaySurfaces.of(context).well,
        borderRadius: BorderRadius.circular(QuantlaySurfaces.tileRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: QColumn(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          gap: QSpace.hair,
          children: [
            child ?? Text(text!, style: context.qlText.bodyLarge),
            if (source != null) _SourceLine(source!),
          ],
        ),
      ),
    );
  }
}

class _SourceLine extends StatelessWidget {
  const _SourceLine(this.source);
  final QuoteSource source;

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme, type = context.qlType;
    final openable = isOpenableLink(source.url);
    final date = source.published == null
        ? null
        : GameClock.readerDate(source.published!);
    final site = source.site.isEmpty ? siteOf(source.url) : source.site;
    return Semantics(
      link: openable,
      label: [
        'Source: $site',
        source.title,
        ?date,
        if (openable) 'opens in a new tab',
      ].join(', '),
      excludeSemantics: true,
      child: InkWell(
        onTap: openable ? () => openLink(source.url) : null,
        borderRadius: BorderRadius.circular(context.qlShapes.sm),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(
                style: type.caption,
                children: [
                  TextSpan(text: '— $site · '),
                  TextSpan(
                    text: source.title,
                    style: openable
                        ? TextStyle(
                            color: scheme.primary,
                            decoration: TextDecoration.underline,
                            decorationColor: scheme.primary,
                          )
                        : null,
                  ),
                  if (date != null) TextSpan(text: ' · $date'),
                ],
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
  }
}

final _attribution = RegExp(r'(^|\n)[ \t]*(?:—|–|--)[ \t]*$');

/// A markdown blockquote's own words and, when its last line is
/// `— [Title](url)` (or `-- [Title](url)`), the source it quotes, with that
/// line taken out of the words. A quote without that line keeps every word
/// and has no source. ChatMarkdown draws every blockquote through this and
/// [QuoteBlock].
({List<md.Node> body, QuoteSource? source}) splitQuoteAttribution(
  md.Element blockquote,
) {
  final kids = blockquote.children ?? const <md.Node>[];
  final none = (body: kids, source: null);
  if (kids.isEmpty) return none;
  final last = kids.last;
  if (last is! md.Element || last.tag != 'p' || last.children == null) {
    return none;
  }
  final inline = last.children!;
  // The link, with nothing but spaces after it.
  var link = inline.length - 1;
  while (link >= 0 &&
      inline[link] is md.Text &&
      (inline[link] as md.Text).text.trim().isEmpty) {
    link--;
  }
  if (link < 1) return none;
  final a = inline[link];
  if (a is! md.Element || a.tag != 'a') return none;
  // The words before the link, back to the start of the dash's line.
  var from = link;
  while (from > 0 && inline[from - 1] is md.Text) {
    from--;
  }
  final before = inline.sublist(from, link).map((n) => n.textContent).join();
  final dash = _attribution.firstMatch(before);
  if (dash == null) return none;
  final kept = before.substring(0, dash.start);
  final words = [
    ...inline.sublist(0, from),
    if (kept.isNotEmpty) md.Text(kept),
  ];
  final paragraph = md.Element('p', words)..attributes.addAll(last.attributes);
  final url = a.attributes['href'] ?? '';
  return (
    body: [
      ...kids.sublist(0, kids.length - 1),
      if (paragraph.textContent.trim().isNotEmpty) paragraph,
    ],
    source: QuoteSource(
      title: a.textContent.trim().isEmpty ? siteOf(url) : a.textContent.trim(),
      url: url,
      site: siteOf(url),
    ),
  );
}
