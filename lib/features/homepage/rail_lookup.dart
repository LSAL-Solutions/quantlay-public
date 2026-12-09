import 'package:flutter/services.dart' show AssetBundle, rootBundle;

import '../../model/team_media.dart';
import '../../platform/main_thread_decode.dart';
import '../loading/saved_asset_bundle.dart';

/// What a fan might type for a club: its full name and nickname from the
/// team index, and the receivers the saved context names for it. Read once,
/// on the first keystroke, never on arrival.
class RailLookup {
  const RailLookup(this.teams, this.players);
  final Map<String, ({String name, String nick})> teams;
  final Map<String, List<String>> players;

  // One read per asset source, on the first keystroke, never on arrival.
  static final _loaded = Expando<Future<RailLookup>>('RailLookup');
  static Future<RailLookup> load({AssetBundle? assets}) {
    final source = SavedAssetBundle.of(assets ?? rootBundle);
    return _loaded[source] ??= _read(source);
  }

  static Future<RailLookup> _read(AssetBundle assets) async {
    final teams = <String, ({String name, String nick})>{};
    try {
      final media = await TeamMedia.load();
      for (final e in media.teams.entries) {
        teams[e.key] = (
          name: e.value['name'] as String? ?? e.key,
          nick: e.value['nick'] as String? ?? '',
        );
      }
    } catch (_) {
      // Without the index the lookup still reads a club by code and city.
    }
    final players = <String, List<String>>{};
    try {
      final j = decodeJson(
        await assets.loadString('assets/homepage/context.json', cache: false),
      ) as Map<String, dynamic>;
      for (final c in (j['contexts'] as List).cast<Map<String, dynamic>>()) {
        final parts = (c['gameId'] as String).split('_');
        if (parts.length < 4) continue;
        final sides = c['teams'] as Map<String, dynamic>;
        for (final (side, code) in [('away', parts[2]), ('home', parts[3])]) {
          for (final r in (sides[side]?['receivers'] as List?) ?? const []) {
            final name = (r as Map)['name'];
            if (name is String) {
              players.putIfAbsent(code, () => []).add(_titled(name));
            }
          }
        }
      }
    } catch (_) {
      // Without the context the lookup reads clubs alone.
    }
    return RailLookup(teams, players);
  }

  /// "JA'MARR CHASE" reads as "Ja'Marr Chase".
  static String _titled(String name) => name.toLowerCase().replaceAllMapped(
    RegExp(r"(^|[\s.'\-])([a-z])"),
    (m) => '${m[1]}${m[2]!.toUpperCase()}',
  );
}
