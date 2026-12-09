import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data.dart';
import '../theme.dart';
import 'common.dart';
import '../features/explorer/explorer_bundle.dart';
import 'slate_rail.dart';
import 'game_card.dart';
import 'matchup_rail.dart';
import 'matchup_scene.dart';
import 'matchup_geometry.dart';
import 'matchup_row.dart';

class GamesSection extends StatefulWidget {
  const GamesSection({
    super.key,
    required this.compact,
    required this.onOpen,
    this.items = games,
    this.savedWeek,
    this.bundles = const [],
  });
  final List<Game> items;
  final List<ExplorerBundle> bundles;
  final int? savedWeek;
  final bool compact;
  final ValueChanged<Game> onOpen;
  @override
  State<GamesSection> createState() => _GamesSectionState();

  /// The carousel's item extent: uniform cards of about 320 logical pixels,
  /// with a glimpse of the next card to show the row continues. The number of
  /// cards on screen therefore follows the available width, and neighbouring
  /// cards keep their image areas aligned.
  static const cardTarget = 336.0, glimpse = 64.0, cardGap = 16.0;

  /// Compact preview count; the complete week uses the page scroller.
  static const visibleRows = 3, rowGlimpse = 16.0;

  static double itemExtentFor(double width) {
    final count = ((width - glimpse) / cardTarget).round().clamp(1, 8).toInt();
    return (width - glimpse) / count;
  }

  /// The pigment band, which the readable card carries above its caption and
  /// the edge token is centred on. It does not grow with text; the caption
  /// below it does.
  static double mediaHeightFor(double width) =>
      width >= 1100 ? 176 : (width >= 600 ? 160 : 140);

  /// The caption's reserved height, measured for the longest matchup in the
  /// slate at the readable width, so a wrapping title never bounces the row.
  static double captionHeightFor(
    BuildContext context,
    double width,
    List<Game> items,
  ) {
    final text = context.qlText;
    final inset = QuantlayMatchupShapes.captionInset;
    final available = math.max(0.0, width - inset.horizontal);
    var block = 0.0;
    for (final game in items) {
      final tallest =
          measureRailText(
            context,
            '${game.away} at ${game.home}',
            text.titleLarge!,
            available,
          ) +
          6 +
          measureRailText(context, game.time, text.bodySmall!, available) +
          6 +
          measureRailText(
            context,
            GameCard.readoutFor(game),
            text.bodySmall!,
            available,
          );
      if (tallest > block) block = tallest;
    }
    return inset.vertical +
        block +
        10 +
        measureRailText(
          context,
          'Selected',
          text.labelSmall!,
          available,
          maxLines: 1,
        ) +
        2;
  }

  /// How many cards the full grid puts in a row, at the same card size.
  static int columnsFor(double width) =>
      (width / cardTarget).floor().clamp(1, 6).toInt();
}

class _GamesSectionState extends State<GamesSection> {
  List<Game> get games => widget.items;
  String get heading => widget.savedWeek == null
      ? 'This week’s games'
      : 'Saved Week ${widget.savedWeek} games';
  bool all = false;
  int index = 0;
  String? selectedId;
  final carousel = CarouselController();

  @override
  void dispose() {
    carousel.dispose();
    super.dispose();
  }

  void open(Game game, int position) {
    setState(() {
      index = position;
      selectedId = game.id;
    });
    widget.onOpen(game);
    // If the rail stays on screen, the activated game comes into a readable
    // slot; a token is never left as the active game's only presentation.
    if (mounted && carousel.hasClients) {
      final target = math.min(position, lastLead);
      if (railStill(context)) {
        carousel.jumpTo(leadExtent * target);
      } else {
        carousel.animateToItem(
          target,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
      }
    }
  }

  /// The leading slot's extent and the last index that can lead, from the
  /// last layout, for the arrows and for revealing an activated game.
  double leadExtent = 0;
  int lastLead = 0;

  /// Browsing only: the rail moves by one game. No active game changes, no
  /// forecast is reloaded, nothing is run.
  void page(int delta, double leadExtent) {
    if (!carousel.hasClients) return;
    final next = (index + delta).clamp(0, lastLead);
    if (next == index) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      carousel.jumpTo(
        (leadExtent * next).clamp(
          carousel.position.minScrollExtent,
          carousel.position.maxScrollExtent,
        ),
      );
      setState(() => index = next);
      return;
    }
    carousel.animateToItem(
      next,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  /// The row of matchups: broad readable cards that contract into compact
  /// identities and then into this game's own X or O at the edge. Every game
  /// is here, in its own slot, exactly once.
  MatchupRailProfile profileFor(double width) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return MatchupRailProfile.savedGames(
      width,
      textScale: scale,
      minReadable: minReadableFor(GamesSection.mediaHeightFor(width), scale),
    );
  }

  final _reportedFit = <(double, double), double?>{};

  /// The card's own minimum readable width for this slate: its widest pair
  /// of codes in each assigned contour family at this band height and text
  /// size, asked of the card once per band and scale. Null when the card
  /// reports nothing fits up to its ceiling.
  double? minReadableFor(double media, double scale) =>
      _reportedFit.putIfAbsent((media, scale), () {
        if (games.isEmpty) return null;
        Game widest = games.first;
        var length = 0;
        for (final g in games) {
          final away = QuantlayTeams.of(g.away),
              home = QuantlayTeams.of(g.home);
          final l =
              MatchupRailItem.codeOf(away).length +
              MatchupRailItem.codeOf(home).length;
          if (l > length) {
            length = l;
            widest = g;
          }
        }
        final away = QuantlayTeams.of(widest.away),
            home = QuantlayTeams.of(widest.home);
        double? worst;
        for (final family in {for (final g in games) matchupFamilyFor(g.id)}) {
          final width = MatchupFieldFit.minReadableWidth(
            context,
            family: family,
            mediaHeight: media,
            away: away,
            home: home,
          );
          if (width == null) return MatchupRailProfile.cap;
          worst = math.max(worst ?? 0, width);
        }
        return worst;
      });

  Widget browse(double width) {
    final profile = profileFor(width);
    final readable = profile.readableExtent;
    final media = GamesSection.mediaHeightFor(width);
    leadExtent = profile.extentsFor(games.length).first + profile.gap;
    lastLead = profile.lastLeadFor(games.length);
    return MatchupRail(
      key: const ValueKey('games-carousel'),
      profile: profile,
      count: games.length,
      controller: carousel,
      height: media + GamesSection.captionHeightFor(context, readable, games),
      onIndexChanged: (value) => setState(() => index = value),
      itemBuilder: (context, position, openness) {
        final game = games[position];
        final away = QuantlayTeams.of(game.away),
            home = QuantlayTeams.of(game.home);
        final title = '${game.away} at ${game.home}';
        final text = context.qlText;
        return MatchupRailItem(
          key: ValueKey(game.id),
          tapKey: ValueKey('game-${game.id}'),
          gameKey: game.id,
          away: away,
          home: home,
          awayCode: MatchupRailItem.codeOf(away),
          homeCode: MatchupRailItem.codeOf(home),
          season: int.tryParse(game.id.split('_').first),
          openness: openness,
          selected: game.id == selectedId,
          onTap: () => open(game, position),
          mediaHeight: media,
          glyphSize: profile.glyphSize,
          seatAtBoundary: profile.seatGlyphAtBoundary,
          edgeExtent: profile.edgeExtent,
          semanticsLabel: 'Explore $title',
          semanticsValue: '${game.time}. ${GameCard.readoutFor(game)}',
          caption: Padding(
            padding: QuantlayMatchupShapes.captionInset,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.titleLarge),
                const SizedBox(height: 6),
                Text(
                  game.time,
                  style: text.bodySmall?.copyWith(
                    color: context.qlScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Text(GameCard.readoutFor(game), style: text.bodySmall),
                const SizedBox(height: 10),
                if (game.id == selectedId)
                  Text(
                    'Selected',
                    style: text.labelSmall?.copyWith(
                      color: context.qlNav.selectedLabel,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Every game at once, at the same card size as the row.
  Widget grid(double width) {
    final columns = GamesSection.columnsFor(width);
    final cell = (width - GamesSection.cardGap * (columns - 1)) / columns;
    return Wrap(
      spacing: GamesSection.cardGap,
      runSpacing: GamesSection.cardGap,
      children: [
        for (final (i, game) in games.indexed)
          SizedBox(
            width: cell,
            height: GameCard.heightFor(context, cell, items: games),
            child: GameCard(
              game: game,
              selected: game.id == selectedId,
              onOpen: (game) => open(game, i),
            ),
          ),
      ],
    );
  }

  /// A finite preview in the page scroller; the complete week is explicit.
  Widget list(double width) => Column(
    key: const ValueKey('games-rows'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: MatchupRow.gap,
    children: [
      for (final (position, game) in (all ? games : games.take(3)).indexed)
        MatchupRow(
          game: game,
          selected: game.id == selectedId,
          onOpen: (game) => open(game, position),
        ),
    ],
  );

  /// Whether the heading and its count share a line at this width and the
  /// reader's text scale.
  bool wideHeader(double width) =>
      width >= 560 * MediaQuery.textScalerOf(context).scale(1);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      if (widget.bundles.isNotEmpty) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            Text(heading, style: context.qlText.headlineMedium),
            SlateRail(
              bundles: widget.bundles,
              onOpen: (bundle) => widget.onOpen(
                games.firstWhere((game) => game.id == bundle.member.gameId),
              ),
            ),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 20,
        children: [
          widget.compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        heading,
                        style: context.qlText.headlineSmall!,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${games.length} ${widget.savedWeek == null ? 'sample games' : 'retained game worlds'}',
                      style: QuantlayTypography.context(Theme.of(context)),
                    ),
                  ],
                )
              : Flex(
                  // The heading keeps its line: the count stands beside it
                  // where the row is wide, beneath it where it is not.
                  direction: wideHeader(c.maxWidth)
                      ? Axis.horizontal
                      : Axis.vertical,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        heading,
                        style: context.qlText.headlineMedium!,
                      ),
                    ),
                    if (wideHeader(c.maxWidth)) const Spacer(),
                    Text(
                      '${games.length} ${widget.savedWeek == null ? 'sample games' : 'retained worlds'} · explore the possibilities',
                      style: context.qlText.labelSmall!,
                    ),
                  ],
                ),
          if (!widget.compact) const Divider(height: 1),
          if (all)
            widget.compact ? list(c.maxWidth) : grid(c.maxWidth)
          else
            browse(c.maxWidth),
          widget.compact
              ? Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => setState(() => all = !all),
                    child: Text(
                      all
                          ? 'Show fewer games'
                          : 'View all ${games.length} games',
                    ),
                  ),
                )
              : Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 20,
                  children: [
                    Text(
                      all
                          ? widget.savedWeek == null
                                ? 'Sample matchups for development.'
                                : 'Same saved population on every read.'
                          : 'Scroll or drag to browse · every game is here',
                      style: context.qlText.labelSmall!,
                    ),
                    // The pager and the link wrap apart before either
                    // overflows a narrow row at large text.
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (!all)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                onPressed: () => page(-1, leadExtent),
                                tooltip: 'Previous games',
                                icon: const Icon(Icons.arrow_back, size: 18),
                              ),
                              Text(
                                '${(index + 1).toString().padLeft(2, '0')} / '
                                '${games.length}',
                                style: QuantlayTypography.number(
                                  context.qlText.labelSmall!,
                                ),
                              ),
                              IconButton(
                                onPressed: () => page(1, leadExtent),
                                tooltip: 'Next games',
                                icon: const Icon(Icons.arrow_forward, size: 18),
                              ),
                            ],
                          ),
                        ActionLink(
                          all ? 'SHOW LESS' : 'SEE ALL 16',
                          onTap: () => setState(() => all = !all),
                        ),
                      ],
                    ),
                  ],
                ),
        ],
      );
    },
  );
}
