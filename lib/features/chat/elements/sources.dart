import 'package:flutter/material.dart';

import '../../../theme.dart';
import 'element_parts.dart';

/// One source an answer read, numbered as the answer cites it ([index] is
/// the number the reader sees, from 1).
@immutable
class SourceRef {
  const SourceRef({
    required this.index,
    required this.title,
    required this.url,
    required this.site,
    this.snippet,
    this.thumbnail,
  });
  final int index;
  final String title, url, site;
  final String? snippet;

  /// An image address for the source. The bar draws site initials and
  /// never fetches it; it is carried for a caller's own preview.
  final String? thumbnail;
}

/// The sources beneath an answer (assistant-ui's sources, owner 2026-09-30,
/// in the site's own theme): closed, one M3 chip with up to three site
/// initials stacked and "N sources"; open, a numbered list of the sources,
/// each opening in a new tab. [open] and [onToggle] belong to the caller,
/// so an inline citation can open the list.
class SourcesBar extends StatelessWidget {
  const SourcesBar({
    super.key,
    required this.sources,
    required this.open,
    required this.onToggle,
  });
  final List<SourceRef> sources;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    if (sources.isEmpty) return const SizedBox.shrink();
    final scheme = context.qlScheme, type = context.qlType;
    final n = sources.length;
    final sites = {
      for (final s in sources) s.site.isEmpty ? siteOf(s.url) : s.site,
    }.take(3).toList();
    final chipColor = scheme.surfaceContainerHigh;
    final label = '$n ${n == 1 ? 'source' : 'sources'}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Semantics(
            button: true,
            expanded: open,
            label: open ? '$label, hide the list' : '$label, show the list',
            excludeSemantics: true,
            child: ActionChip(
              onPressed: onToggle,
              backgroundColor: chipColor,
              side: BorderSide.none,
              shape: const StadiumBorder(),
              materialTapTargetSize: MaterialTapTargetSize.padded,
              labelPadding: const EdgeInsets.only(left: 2, right: 2),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 20.0 + (sites.length - 1) * 12,
                    height: 20,
                    child: Stack(
                      children: [
                        for (final (i, site) in sites.indexed)
                          Positioned(
                            left: i * 12.0,
                            child: SiteInitial(site, edge: chipColor),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(label, style: type.labelMedium),
                  const SizedBox(width: 2),
                  Icon(
                    open ? Icons.expand_less : Icons.expand_more,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
        grow(
          context,
          AnimatedSize(
            duration: context.qlMotion,
            curve: Easing.standard,
            alignment: Alignment.topCenter,
            child: !open
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [for (final s in sources) SourceRow(s)],
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

/// One source in a list: its number, title, site and a line of what it
/// says, the whole row a link that opens in a new tab.
class SourceRow extends StatelessWidget {
  const SourceRow(this.source, {super.key});
  final SourceRef source;

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme, type = context.qlType;
    final openable = isOpenableLink(source.url);
    final site = source.site.isEmpty ? siteOf(source.url) : source.site;
    return Semantics(
      link: openable,
      label: [
        'Source ${source.index}: ${source.title}',
        site,
        if (openable) 'opens in a new tab',
      ].join(', '),
      excludeSemantics: true,
      child: InkWell(
        onTap: openable ? () => openLink(source.url) : null,
        borderRadius: BorderRadius.circular(context.qlShapes.sm),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IndexBadge(source.index),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        source.title,
                        style: type.label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(site, style: type.metadata),
                      if (source.snippet case final snippet?
                          when snippet.trim().isNotEmpty)
                        Text(
                          snippet,
                          style: type.caption,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                if (openable)
                  Padding(
                    padding: const EdgeInsets.only(left: 8, top: 2),
                    child: Icon(
                      Icons.open_in_new,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A source's number in a small tonal square, as the list and the inline
/// citations show it.
class IndexBadge extends StatelessWidget {
  const IndexBadge(this.index, {super.key, this.size = 22});
  final int index;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(context.qlShapes.xs),
      ),
      child: SizedBox(
        height: size,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: size),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Center(
              widthFactor: 1,
              child: Text(
                '$index',
                style: context.qlType.dataCompact.copyWith(
                  fontSize: size * .5,
                  height: 1,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An inline citation: the source's number as a small chip in the words
/// (assistant-ui's inline citation). Its accessible name carries the
/// source's title, so the number never has to carry it alone; a pointer
/// over it shows the title.
class CitationChip extends StatelessWidget {
  const CitationChip({super.key, required this.index, this.onTap, this.title});
  final int index;
  final VoidCallback? onTap;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final chip = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(context.qlShapes.xs),
        child: IndexBadge(index, size: 18),
      ),
    );
    return Semantics(
      button: onTap != null,
      label: title == null ? 'Source $index' : 'Source $index: $title',
      excludeSemantics: true,
      child: title == null ? chip : Tooltip(message: title!, child: chip),
    );
  }
}
