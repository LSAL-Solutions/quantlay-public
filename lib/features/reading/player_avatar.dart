import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme.dart';
import '../../widgets/player_portrait.dart';
import 'game_reading.dart';

/// A player on the reading pages, as M3's list avatar: his headshot on the
/// well in a circle, or his initials while no headshot is published. His
/// position is said in words beside him, not by a shape (owner 2026-10-17:
/// the position shapes around players "no added value").
class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar({super.key, required this.player, this.size = 40});
  final ReadingPlayer player;
  final double size;

  /// The headshots this build carries, read once from the asset manifest,
  /// so a player without one never costs a failed request.
  static Set<String>? _known;
  static final Future<Set<String>> _headshots =
      AssetManifest.loadFromAssetBundle(rootBundle).then(
        (m) => _known = {
          for (final key in m.listAssets())
            if (key.startsWith('assets/homepage/players/')) key,
        },
      );

  String get _path => headshotPath(player.id);

  static String headshotPath(String id) => 'assets/homepage/players/$id.png';

  /// A player's headshot, where this build carries one; null while the
  /// manifest is unread or when it carries none.
  static String? headshot(String id) {
    final known = _known;
    if (known == null) {
      _headshots.ignore();
      return null;
    }
    return known.contains(headshotPath(id)) ? headshotPath(id) : null;
  }

  @override
  Widget build(BuildContext context) {
    final known = _known;
    return Semantics(
      label: player.name,
      image: true,
      excludeSemantics: true,
      child: known != null
          ? _shaped(context, known.contains(_path))
          : FutureBuilder<Set<String>>(
              future: _headshots,
              builder: (context, read) =>
                  _shaped(context, read.data?.contains(_path) ?? false),
            ),
    );
  }

  Widget _shaped(BuildContext context, bool headshot) {
    final initials = Center(
      child: Text(
        PlayerPortrait.initials(player.name),
        style: context.qlType.teamAbbreviation.copyWith(
          color: context.qlScheme.onSurface,
          fontSize: size * .34,
        ),
      ),
    );
    final px = (size * MediaQuery.devicePixelRatioOf(context)).ceil();
    return SizedBox.square(
      dimension: size,
      child: ClipOval(
        child: ColoredBox(
          color: QuantlaySurfaces.of(context).well,
          child: headshot
              ? Image.asset(
                  _path,
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                  cacheWidth: px,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => initials,
                )
              : initials,
        ),
      ),
    );
  }
}
