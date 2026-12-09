/// What a reader can @mention in the composer, found the way the site's
/// finder finds things ([fuzzyScore]): the clubs and their players from the
/// rail's lookup ([RailLookup]), the week's games from the published
/// readings, and the page's game's coaches, people keyed by person (a coach
/// is never his team's slot). Everything is read on the first @, never on
/// arrival, and kept for the visit.
library;

import 'package:flutter/services.dart';

import '../homepage/rail_lookup.dart';
import '../reading/finder_props.dart' show fuzzyScore;
import '../reading/game_reading_repository.dart';
import 'elements/composer_mentions.dart';

/// A person's or a club's key as the gateway reads mention ids
/// (`[\w.:-]`): "KC:travis_kelce".
String mentionKey(String team, String name) =>
    '$team:${name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_|_$'), '')}';

class DeskMentions {
  DeskMentions({
    required this.assets,
    required this.readings,
    required this.gameOnPage,
  });
  final AssetBundle assets;
  final GameReadingRepository readings;

  /// The game the page shows (`2026_04_KC_LV`), when there is one.
  final String? Function() gameOnPage;

  Future<List<MentionItem>>? _everyone;
  String? _coachesOf;
  Future<List<MentionItem>>? _coaches;

  Future<List<MentionItem>> _read() async {
    final lookup = await RailLookup.load(assets: assets);
    final items = <MentionItem>[
      for (final MapEntry(key: code, value: team) in lookup.teams.entries)
        MentionItem(
          kind: MentionKind.team,
          id: code,
          label: team.name,
          subtitle: [code, if (team.nick.isNotEmpty) team.nick].join(' · '),
        ),
      for (final MapEntry(key: code, value: names) in lookup.players.entries)
        for (final name in names.toSet())
          MentionItem(
            kind: MentionKind.player,
            id: mentionKey(code, name),
            label: name,
            subtitle: code,
          ),
    ];
    try {
      final rows = await readings.rows();
      if (rows.isNotEmpty) {
        final newest = rows.map((r) => r.week).reduce((a, b) => a > b ? a : b);
        for (final row in rows) {
          final parts = row.gameId.split('_');
          if (row.week != newest || parts.length < 4) continue;
          items.add(
            MentionItem(
              kind: MentionKind.game,
              id: row.gameId,
              label: '${parts[2]} at ${parts[3]}',
              subtitle: 'Week ${row.week}',
            ),
          );
        }
      }
    } catch (_) {
      // Without the week's index the games are not offered.
    }
    return items;
  }

  /// The page's game's coaches, from its published reading.
  Future<List<MentionItem>> _staff(String? gameId) {
    if (gameId == null) return Future.value(const []);
    if (_coachesOf == gameId && _coaches != null) return _coaches!;
    _coachesOf = gameId;
    return _coaches = () async {
      try {
        final reading = await readings.load(gameId);
        return [
          for (final team in reading.teams.values)
            if (team.staff case final staff?)
              for (final (name, role) in [
                (staff.headCoach, 'Head coach'),
                (staff.offense, 'Offensive coordinator'),
                (staff.defense, 'Defensive coordinator'),
              ])
                if (name != null && name.trim().isNotEmpty)
                  MentionItem(
                    kind: MentionKind.coach,
                    id: mentionKey(team.team, name),
                    label: name,
                    subtitle: '$role · ${team.team}',
                  ),
        ];
      } catch (_) {
        return const <MentionItem>[];
      }
    }();
  }

  /// The [MentionSource] the composer's overlay asks.
  Future<List<MentionItem>> find(MentionKind? kind, String query) async {
    final page = gameOnPage();
    final all = [...await (_everyone ??= _read()), ...await _staff(page)];
    final teams = page == null
        ? const <String>{}
        : page.split('_').skip(2).toSet();
    final wanted = [
      for (final item in all)
        if (kind == null || item.kind == kind) item,
    ];
    final q = query.trim();
    if (q.isEmpty) {
      // Nothing typed yet: the page's game first (its clubs, players and
      // coaches), then the rest as the lookup lists them.
      bool near(MentionItem i) =>
          teams.contains(i.id) ||
          teams.contains(i.subtitle) ||
          teams.any((t) => i.id.startsWith('$t:')) ||
          i.id == page;
      return [
        ...wanted.where(near),
        ...wanted.where((i) => !near(i)),
      ].take(24).toList();
    }
    final scored = [
      for (final item in wanted)
        (item, fuzzyScore(q, '${item.label} ${item.subtitle ?? ''}')),
    ].where((s) => s.$2 > 0).toList()..sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final (item, _) in scored.take(24)) item];
  }
}
