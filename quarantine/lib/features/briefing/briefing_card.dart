import '../loading/loading_surface.dart';

import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../platform/external_link.dart';
import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_repository.dart';
import 'briefing_item.dart';

class BriefingCard extends StatefulWidget {
  const BriefingCard({
    super.key,
    required this.repository,
    required this.onOpen,
    this.briefing,
  });
  final ExplorerRepository repository;
  final BriefingRepository? briefing;
  final Future<void> Function(ExplorerMember member, BriefingItem? context)
  onOpen;
  @override
  State<BriefingCard> createState() => _BriefingCardState();
}

class _BriefingCardState extends State<BriefingCard> {
  late Future<List<ExplorerBundle>> outlooks = _outlooks();
  late final Future<List<BriefingItem>> stories =
      (widget.briefing ?? BriefingRepository()).load();
  late final catalog = widget.repository.catalog();
  int active = 0;
  bool opening = false;
  String? error;
  Future<List<ExplorerBundle>> _outlooks() async => Future.wait([
    for (final id in [leadGameId, '2026_01_BUF_HOU', '2026_01_SF_LA'])
      widget.repository.load(id),
  ]);
  Future<void> open(ExplorerMember member, BriefingItem? item) async {
    setState(() {
      opening = true;
      error = null;
    });
    try {
      await widget.onOpen(member, item);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'This saved version is unavailable. It has not been replaced with another outlook.',
        );
      }
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<BriefingItem>>(
    future: stories,
    builder: (context, news) {
      final items = news.data ?? const <BriefingItem>[];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 18,
        children: [
          Text(
            items.isEmpty ? 'SAVED GAME OUTLOOKS' : 'THE BRIEFING',
            style: context.qlText.labelSmall,
          ),
          Semantics(
            header: true,
            child: Text(
              'Around the games.',
              style: context.qlText.displaySmall,
            ),
          ),
          if (items.isEmpty)
            FutureBuilder<List<ExplorerBundle>>(
              future: outlooks,
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return LoadingSurface(
                    label: 'Saved brief',
                    height: 200,
                    error: snapshot.hasError
                        ? 'Saved outlooks are unavailable.'
                        : null,
                    onRetry: () => setState(() => outlooks = _outlooks()),
                  );
                }
                if (snapshot.data!.isEmpty) {
                  return const Text('No saved outlooks are available.');
                }
                final list = snapshot.data!,
                    b = list[active.clamp(0, list.length - 1)];
                final count = b.countFor(ExplorerQuestion.over);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 20,
                  children: [
                    const Divider(),
                    Text(
                      'Week ${b.week} · ${b.season} · saved ${b.dateLabel}',
                      style: context.qlText.labelMedium,
                    ),
                    Text(b.title, style: context.qlText.headlineLarge),
                    Text(
                      '${grouped(count)} of ${grouped(b.populationCount)} retained paths finish above 47.5 points.',
                      style: context.qlText.bodyLarge,
                    ),
                    Text(
                      'Revisit the possibilities in this saved, fixed-personnel simulation.',
                      style: context.qlText.bodyMedium?.copyWith(
                        color: context.qlScheme.onSurfaceVariant,
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton.icon(
                        onPressed: opening ? null : () => open(b.member, null),
                        icon: const Icon(Icons.north_east),
                        label: Text(
                          opening ? 'Opening saved game…' : 'Explore this game',
                        ),
                      ),
                    ),
                    const Divider(),
                    for (final (i, other) in list.indexed)
                      if (i != active)
                        TextButton(
                          onPressed: () => setState(() => active = i),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  spacing: 4,
                                  children: [
                                    Text(
                                      other.title,
                                      style: context.qlText.titleMedium,
                                    ),
                                    Text(
                                      'Saved ${other.dateLabel}',
                                      style: context.qlText.labelSmall,
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.arrow_forward, size: 18),
                            ],
                          ),
                        ),
                  ],
                );
              },
            )
          else
            _news(items),
          if (error != null) Text(error!, style: context.qlText.bodyMedium),
        ],
      );
    },
  );
  Widget _news(List<BriefingItem> items) {
    final featured = items[active.clamp(0, items.length - 1)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Text(
          '${featured.publisher} · ${snapshotDate(featured.publishedAt)} · ${featured.publishedAt.toUtc().hour.toString().padLeft(2, '0')}:${featured.publishedAt.toUtc().minute.toString().padLeft(2, '0')} UTC',
          style: context.qlText.labelMedium,
        ),
        FutureBuilder<List<ExplorerMember>>(
          future: catalog,
          builder: (context, snapshot) {
            final matches = snapshot.data?.where(featured.snapshot.matches);
            final member = matches != null && matches.isNotEmpty
                ? matches.first
                : null;
            return Text(
              member == null
                  ? 'Saved game version unavailable'
                  : '${member.title} · outlook saved ${snapshotDate(member.issueAt)}',
              style: context.qlText.labelMedium,
            );
          },
        ),
        Text(featured.headline, style: context.qlText.headlineMedium),
        Text(featured.summary, style: context.qlText.bodyLarge),
        for (final line in featured.inclusionLines)
          Text(line, style: context.qlText.labelMedium),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            TextButton(
              onPressed: () => openExternalLink(featured.url),
              child: Text('Read at ${featured.publisher}'),
            ),
            FilledButton(
              onPressed: opening
                  ? null
                  : () async {
                      try {
                        final members = await catalog;
                        if (!mounted) return;
                        final found = members.where(featured.snapshot.matches);
                        if (found.isEmpty) {
                          if (mounted) {
                            setState(
                              () =>
                                  error = 'This saved version is unavailable.',
                            );
                          }
                          return;
                        }
                        await open(found.single, featured);
                      } catch (_) {
                        if (mounted) {
                          setState(
                            () => error = 'This saved version is unavailable.',
                          );
                        }
                      }
                    },
              child: const Text('Explore this game'),
            ),
          ],
        ),
        const Divider(),
        for (final (i, item) in items.take(3).indexed)
          if (i != active)
            TextButton(
              onPressed: () => setState(() => active = i),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(item.headline),
              ),
            ),
      ],
    );
  }
}
