import 'package:flutter/material.dart';

import '../data.dart';
import '../theme.dart';
import '../features/homepage/players_in_view.dart';
import '../widgets/matchup_rail.dart';
import '../widgets/matchup_scene.dart';

/// A fixture for the matchup rails: the same item at every openness and the
/// awkward cases the product will meet — a long title, a team without a
/// vouched mark, two near pigments, a selection that starts off screen.
/// Illustrative only: the extra pairings are synthetic and carry no forecast.
class MatchupRailPreview extends StatefulWidget {
  const MatchupRailPreview({super.key});

  static QuantlayTeamIdentity byCode(String code) =>
      QuantlayTeams.table.values.firstWhere((t) => t.abbreviation == code);

  /// A team with no entry in the media manifest: its code is its mark.
  static QuantlayTeamIdentity get unvouched => QuantlayTeamIdentity(
    abbreviation: 'QLY',
    primary: byCode('DEN').primary,
    secondary: byCode('DEN').secondary,
  );

  static List<MatchupFixture> slate() => [
    for (final g in games)
      MatchupFixture(
        id: g.id,
        away: QuantlayTeams.of(g.away),
        home: QuantlayTeams.of(g.home),
        title: '${g.away} at ${g.home}',
        detail: g.time,
      ),
    MatchupFixture(
      id: 'fixture_long_title',
      away: byCode('JAX'),
      home: byCode('WAS'),
      title:
          'Jacksonville at Washington, with the longest title a slate '
          'is likely to carry',
      detail: 'Synthetic pairing',
    ),
    MatchupFixture(
      id: 'fixture_unvouched_mark',
      away: unvouched,
      home: byCode('KC'),
      title: 'Unvouched at Kansas City',
      detail: 'Synthetic pairing · no mark in the manifest',
    ),
    MatchupFixture(
      id: 'fixture_near_pigments',
      away: byCode('DEN'),
      home: byCode('SEA'),
      title: 'Denver at Seattle',
      detail: 'Synthetic pairing · two near pigments',
    ),
  ];

  @override
  State<MatchupRailPreview> createState() => _MatchupRailPreviewState();
}

class MatchupFixture {
  const MatchupFixture({
    required this.id,
    required this.away,
    required this.home,
    required this.title,
    required this.detail,
  });
  final String id, title, detail;
  final QuantlayTeamIdentity away, home;
}

class _MatchupRailPreviewState extends State<MatchupRailPreview> {
  final slate = MatchupRailPreview.slate();
  late String selected = slate[slate.length - 2].id;

  MatchupRailItem item(
    MatchupFixture f, {
    required double openness,
    required double mediaHeight,
    required double glyphSize,
    Widget? caption,
    double? captionWidth,
    VoidCallback? onTap,
    bool interactive = true,
  }) => MatchupRailItem(
    key: ValueKey('fixture-${f.id}-$openness'),
    gameKey: f.id,
    away: f.away,
    home: f.home,
    awayCode: MatchupRailItem.codeOf(f.away),
    homeCode: MatchupRailItem.codeOf(f.home),
    season: 2026,
    openness: openness,
    selected: f.id == selected,
    onTap: interactive
        ? (onTap ?? () => setState(() => selected = f.id))
        : null,
    mediaHeight: mediaHeight,
    glyphSize: glyphSize,
    semanticsLabel: f.title,
    caption: caption,
    captionWidth: captionWidth,
  );

  Widget section(String title, Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: 32),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Text(title, style: context.qlText.labelMedium),
        child,
      ],
    ),
  );

  /// The same item at five opennesses, at the slot width each implies in the
  /// 1280 Saved games profile.
  Widget ladder(MatchupFixture f) {
    const unit = 1280 / 9, media = 176.0, height = 272.0;
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        for (final o in [0.0, .25, .5, .75, 1.0])
          SizedBox(
            width: (1 + 2 * o) * unit - 12,
            height: height,
            child: item(
              f,
              openness: o,
              mediaHeight: media,
              glyphSize: 80,
              captionWidth: 3 * unit - 12,
              caption: Padding(
                padding: QuantlayMatchupShapes.captionInset,
                child: Text(f.title, style: context.qlText.titleLarge),
              ),
            ),
          ),
      ],
    );
  }

  Widget savedRail() => LayoutBuilder(
    builder: (context, c) {
      final width = c.maxWidth;
      final profile = MatchupRailProfile.savedGames(width);
      final weights = profile.weightsFor(slate.length);
      final unit = width / weights.reduce((a, b) => a + b);
      final readable = unit * 3 - profile.gap;
      const media = 176.0;
      final text = context.qlText;
      return MatchupRail(
        profile: profile,
        count: slate.length,
        height: media + 120,
        itemBuilder: (context, i, openness) => item(
          slate[i],
          openness: openness,
          mediaHeight: media,
          glyphSize: profile.glyphSize,
          captionWidth: readable,
          caption: Padding(
            padding: QuantlayMatchupShapes.captionInset,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(slate[i].title, style: text.titleLarge),
                const SizedBox(height: 6),
                Text(slate[i].detail, style: text.bodySmall),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget band() => LayoutBuilder(
    builder: (context, c) {
      final profile = MatchupRailProfile.band(c.maxWidth);
      final start = slate.indexWhere((f) => f.id == selected);
      return MatchupRail(
        key: ValueKey('band-$selected'),
        profile: profile,
        count: slate.length,
        height: 88,
        controller: CarouselController(initialItem: start < 0 ? 0 : start),
        itemBuilder: (context, i, openness) => item(
          slate[i],
          openness: openness,
          mediaHeight: 88,
          glyphSize: profile.glyphSize,
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final byGlyph = {
      for (final f in slate) QuantlayMatchupShapes.glyphFor(f.id): f,
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Matchup rail fixture')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: Text(
              'Illustrative fixture · sample games plus synthetic pairings; '
              'tapping a tile selects it everywhere, browsing selects nothing',
              style: context.qlText.labelMedium,
            ),
          ),
          for (final entry in byGlyph.entries)
            section(
              'Openness ladder · ${entry.key.name.toUpperCase()} · 0, .25, .5, .75, 1',
              ladder(entry.value),
            ),
          section(
            'Saved games rail · long title, unvouched mark, near pigments',
            savedRail(),
          ),
          section(
            'Game page band · uniform compact tiles, current game marked, '
            'opening on a game that starts off screen',
            band(),
          ),
          section(
            'Hero · players in this view · sample values, not a forecast',
            SizedBox(
              height: 216,
              child: MatchupFrame(
                gameKey: 'fixture_hero',
                prominence: MatchupProminence.featured,
                mediaHeight: 216,
                child: MatchupScene(
                  away: MatchupRailPreview.byCode('DEN'),
                  home: MatchupRailPreview.byCode('KC'),
                  details: true,
                  season: 2026,
                  players: PlayersInView.fixture('DEN', 'KC'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
