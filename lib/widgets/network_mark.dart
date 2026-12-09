import 'package:flutter/material.dart';

import '../features/homepage/slate_schedule.dart' show networkLogosOverride;
import '../features/live/live_feed.dart' show LiveFeedRepository;
import '../layout/compact_layout.dart' show QCompact;
import '../theme.dart';

/// Where a game's networks are, as the feed carries them from ESPN's
/// scoreboard; none until ESPN lists the game (the current week's games).
List<String> gameNetworks(LiveFeedRepository? feed, String gameId) =>
    feed?.scores.where((s) => s.gameId == gameId).firstOrNull?.networks ??
    const [];

/// Where a game airs: its first national broadcaster. Option 1 (the
/// default) sets every network as a wordmark in the site's kicker; option 2
/// ([networkLogosOverride], the theme menu's dev section) shows ESPN's own
/// logo images where ESPN serves one, on the light or dark version for the
/// tile's ground, and the wordmark for the rest.
class NetworkMark extends StatelessWidget {
  const NetworkMark({
    super.key,
    required this.networks,
    required this.ink,
    required this.ground,
    this.logo = false,
    this.height = QuantlayInfoTokens.inlineIconSize,
    this.alignment = Alignment.centerRight,
  });
  final List<String> networks;
  final Color ink, ground;

  /// The broadcaster's own logo wherever ESPN serves one, whatever the dev
  /// toggle says (owner 2026-10-17: the full-bleed scene's network "can be
  /// the logo"), at [height].
  final bool logo;
  final double height;

  /// Where a logo sits in its footprint: at the tile's inner edge by
  /// default; a line of words that it follows sets it at its start.
  final Alignment alignment;

  static const _words = {
    'Prime Video': 'PRIME',
    'NFL Net': 'NFLN',
    'Fox': 'FOX',
    'Disney+': 'DISNEY+',
  };

  /// A network's short name, as the site sets it.
  static String word(String network) =>
      _words[network] ?? network.toUpperCase();

  /// ESPN's logo images, as its scoreboard serves them (light, dark).
  static const _logos = {
    'ESPN': (
      'https://a.espncdn.com/guid/335fd2d2-97b9-336b-81ee-573eb6bdcffc/logos/default.png',
      null,
    ),
    'ABC': (
      'https://a.espncdn.com/guid/2acff74d-269f-36ac-96eb-9c66f8ba52ff/logos/default.png',
      'https://a.espncdn.com/guid/2acff74d-269f-36ac-96eb-9c66f8ba52ff/logos/default-dark.png',
    ),
    'NFL Net': (
      'https://a.espncdn.com/guid/8281947e-bd6c-3a8a-9b1d-6fc957d1709a/logos/default.png',
      'https://a.espncdn.com/guid/8281947e-bd6c-3a8a-9b1d-6fc957d1709a/logos/default-dark.png',
    ),
    'Disney+': (
      'https://a.espncdn.com/guid/2f3d8704-2682-3195-9920-bb3e38d3e845/logos/default.png',
      'https://a.espncdn.com/guid/2f3d8704-2682-3195-9920-bb3e38d3e845/logos/default-dark.png',
    ),
  };

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: networkLogosOverride,
    builder: (context, logos, _) {
      final name = networks.first;
      final word = Text(
        NetworkMark.word(name),
        maxLines: 1,
        style: context.qlType.kicker.copyWith(
          color: ink,
          fontWeight: FontWeight.w700,
          letterSpacing: .4,
        ),
      );
      final logo = _logos[name];
      if (!(this.logo || logos) || logo == null) return word;
      final dark =
          ThemeData.estimateBrightnessForColor(ground) == Brightness.dark;
      // A logo in the wordmark's footprint: its height, and no wider than
      // a crest pair's gap allows.
      return SizedBox(
        height: height,
        width: QCompact.touch * height / QuantlayInfoTokens.inlineIconSize,
        child: Image.network(
          dark ? logo.$2 ?? logo.$1 : logo.$1,
          fit: BoxFit.contain,
          alignment: alignment,
          errorBuilder: (_, _, _) => Align(alignment: alignment, child: word),
        ),
      );
    },
  );
}

