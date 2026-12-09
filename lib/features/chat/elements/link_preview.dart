import 'package:flutter/material.dart';

import '../../../layout/compact_layout.dart';
import '../../../model/game_clock.dart';
import '../../../theme.dart';
import 'element_parts.dart';

enum LinkKind { article, video }

/// A link the Desk found, as a card (assistant-ui's link preview, owner
/// 2026-09-30, in the site's own theme): the picture above the words (or,
/// [compact], a 64 square at the start), then the site with its initial and
/// the day it ran, the title and a line of what it says. The whole card is
/// the link and opens in a new tab; an address that is not https stays
/// words and never becomes a link.
///
/// The picture comes from the linked site. It is decoded at a card's width
/// (64 in the compact form), never at its own size, and until it arrives
/// (or when the site refuses it, as a site that does not share its images
/// across origins does) the frame keeps its size and shows the site's
/// initial, or a play mark for a video. Nothing waits on it.
class LinkPreviewCard extends StatelessWidget {
  const LinkPreviewCard({
    super.key,
    required this.title,
    required this.url,
    required this.site,
    this.snippet,
    this.thumbnail,
    this.kind = LinkKind.article,
    this.published,
    this.compact = false,
  });
  final String title, url, site;
  final String? snippet, thumbnail;
  final LinkKind kind;
  final DateTime? published;

  /// The dense form for an answer with many links: the picture at the start.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final shapes = context.qlShapes;
    final openable = isOpenableLink(url);
    final name = site.isEmpty ? siteOf(url) : site;
    final date = published == null ? null : GameClock.readerDate(published!);
    final radius = BorderRadius.circular(shapes.lg);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            SiteInitial(name, size: 16),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                [name, ?date].join(' · '),
                style: type.metadata,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          title,
          style: type.label,
          maxLines: compact ? 2 : 3,
          overflow: TextOverflow.ellipsis,
        ),
        if (snippet != null && snippet!.trim().isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            snippet!,
            style: type.caption,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ],
    );
    return Semantics(
      link: openable,
      label: [
        if (kind == LinkKind.video) 'Video',
        title,
        name,
        ?date,
        if (openable) 'opens in a new tab',
      ].join(', '),
      excludeSemantics: true,
      child: Material(
        // On the well's tone, never outlined.
        color: QuantlaySurfaces.of(context).well,
        shape: RoundedRectangleBorder(borderRadius: radius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: openable ? () => openLink(url) : null,
          child: compact
              ? Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(shapes.sm),
                        child: SizedBox.square(
                          dimension: 64,
                          child: _Picture(
                            url: thumbnail,
                            site: name,
                            kind: kind,
                            width: 64,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: words),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      // Decoded for the widest a card is drawn (a column
                      // of the wide list), never at the picture's own size.
                      child: _Picture(
                        url: thumbnail,
                        site: name,
                        kind: kind,
                        width: 400,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                      child: words,
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _Picture extends StatelessWidget {
  const _Picture({
    required this.url,
    required this.site,
    required this.kind,
    required this.width,
  });
  final String? url;
  final String site;
  final LinkKind kind;
  final double width;

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme;
    final video = kind == LinkKind.video;
    final stand = ColoredBox(
      color: scheme.surfaceContainerHigh,
      child: Center(
        child: video
            ? null
            : Text(
                SiteInitial.initialOf(site),
                style: context.qlType.headline.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
      ),
    );
    final address = url;
    final decode = (width * MediaQuery.devicePixelRatioOf(context)).round();
    return Stack(
      fit: StackFit.expand,
      children: [
        stand,
        if (address != null && isOpenableLink(address))
          Image.network(
            address,
            fit: BoxFit.cover,
            cacheWidth: decode,
            excludeFromSemantics: true,
            // The initial stands until the picture's first frame, and in
            // its place when the site will not give it.
            frameBuilder: (context, child, frame, sync) =>
                frame == null && !sync ? const SizedBox.shrink() : child,
            errorBuilder: (context, error, stack) => const SizedBox.shrink(),
          ),
        if (video)
          Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surface.withValues(alpha: .88),
                shape: BoxShape.circle,
              ),
              child: SizedBox.square(
                dimension: width < 100 ? 28 : 44,
                child: Icon(
                  Icons.play_arrow_rounded,
                  size: width < 100 ? 20 : 28,
                  color: scheme.onSurface,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The links under an answer: on a phone a row that scrolls sideways, each
/// card most of the screen wide so the next one shows at the edge; wider,
/// the cards wrap into as many columns as fit.
class LinkPreviewList extends StatelessWidget {
  const LinkPreviewList({super.key, required this.cards});
  final List<LinkPreviewCard> cards;

  @override
  Widget build(BuildContext context) {
    if (cards.isEmpty) return const SizedBox.shrink();
    const gap = 8.0;
    if (QCompact.of(context)) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, card) in cards.indexed) ...[
                if (i > 0) const SizedBox(width: gap),
                SizedBox(width: 248, child: card),
              ],
            ],
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        final columns = ((box.maxWidth + gap) / (240 + gap)).floor().clamp(
          1,
          4,
        );
        final width = (box.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final card in cards) SizedBox(width: width, child: card),
          ],
        );
      },
    );
  }
}
