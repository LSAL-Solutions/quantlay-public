import '../markets/market_contract.dart';
import '../explorer/explorer_controller.dart';
import '../homepage/calibrated_gap.dart';
import '../state/state_words.dart';
import '../workspace/workspace_data.dart';
import 'player_portrait_reading.dart';

class PlayerDirectoryEntry {
  const PlayerDirectoryEntry(this.reading, this.gap, {this.hasPrice = false});
  final bool hasPrice;
  final PlayerPortraitReading reading;
  final CalibratedGap? gap;
  WorkspacePlayer get player => reading.player;
  bool get qualifies => gap?.inBand == true && reading.result != null;
  bool get hasLine => reading.hasLine;
  bool get waiting => !hasLine && reading.waiting;
  String get lineStatus =>
      waiting ? PlayerLineWords.rowWaiting : PlayerLineWords.rowNone;

  /// A saved line whose gap sits outside the usual range: the one row-level
  /// qualifier that is not true of every row, so it stays on the row.
  bool get tail => gap != null && !gap!.inBand;
  int get tier => qualifies
      ? 0
      : reading.definition != null
      ? 1
      : player.hasObservedWorkload
      ? 2
      : 3;
  String get status => !hasLine
      ? lineStatus
      : !hasPrice
      ? 'Saved line · no book price'
      : 'Saved line';
}

/// Every recorded player remains in the directory. The page owns its top-three
/// cap; prices and comparison bands never determine roster membership.
List<PlayerDirectoryEntry> playerDirectory(
  WorkspaceFacts facts,
  ExplorerController c,
) {
  final rows = <PlayerDirectoryEntry>[];
  for (final player in [...facts.away.players, ...facts.home.players]) {
    final gaps =
        c.gameGaps.where((g) => g.definition.entity == player.id).toList()
          ..sort((a, b) {
            if (a.inBand != b.inBand) return a.inBand ? -1 : 1;
            final gap = b.gapPoints.abs().compareTo(a.gapPoints.abs());
            return gap != 0
                ? gap
                : a.definition.identity.compareTo(b.definition.identity);
          });
    final gap = gaps.firstOrNull;
    final reading = PlayerPortraitReading.resolve(
      player,
      c.market.population,
      selected: gap?.definition,
      waiting: facts.playerLineDelivery.active,
      catalog: c.market.catalogAvailable
          ? (c.market.pendingCatalog ?? c.market.catalog)
          : null,
    );
    rows.add(
      PlayerDirectoryEntry(
        reading,
        gap,
        hasPrice:
            reading.posted != null || _hasPrice(reading, c) || gap != null,
      ),
    );
  }
  rows.sort((a, b) {
    final tier = a.tier.compareTo(b.tier);
    if (tier != 0) return tier;
    final gap = (b.gap?.gapPoints.abs() ?? 0).compareTo(
      a.gap?.gapPoints.abs() ?? 0,
    );
    return gap != 0 ? gap : a.player.name.compareTo(b.player.name);
  });
  return rows;
}

bool _hasPrice(PlayerPortraitReading reading, ExplorerController c) {
  final catalog = c.market.catalog, definition = reading.definition;
  if (catalog == null ||
      definition == null ||
      !c.market.catalogAvailable ||
      catalog.gameId != definition.gameId) {
    return false;
  }
  return (catalog.index.offersByIdentity[definition.identity] ??
          const <MarketOffer>[])
      .any(
        (offer) =>
            catalog.index
                .quotesFor(offer.id, source: offer.source)
                .firstOrNull
                ?.status ==
            MarketQuoteStatus.active,
      );
}

/// Football order: quarterback, back, receiver, tight end, then the rest.
/// A player without a position closes the list. Never alphabetical.
const positionOrder = ['QB', 'RB', 'FB', 'WR', 'TE', 'REC', 'K', 'P', 'DEF'];

int positionRank(String? position) {
  final rank = positionOrder.indexOf(position ?? '');
  return rank < 0 ? positionOrder.length : rank;
}

String positionName(String? position) => switch (position) {
  'QB' => 'Quarterback',
  'RB' => 'Running back',
  'FB' => 'Fullback',
  'WR' => 'Wide receiver',
  'TE' => 'Tight end',
  'REC' => 'Receiver',
  'K' => 'Kicker',
  'P' => 'Punter',
  'DEF' => 'Defence',
  null => 'Roster',
  _ => position,
};

class PlayerSheetPosition {
  const PlayerSheetPosition(this.position, this.entries);
  final String? position;
  final List<PlayerDirectoryEntry> entries;
}

class PlayerSheetGroup {
  const PlayerSheetGroup(
    this.team, {
    required this.home,
    required this.positions,
  });
  final WorkspaceTeam team;
  final bool home;
  final List<PlayerSheetPosition> positions;
}

/// The sheet joins all line-bearing identities, independently of the page's
/// three portraits. Numerical references and quoted contracts are separate
/// sources; either can supply a line, but only a population supplies a count.
List<PlayerDirectoryEntry> playerLines(
  WorkspaceFacts facts,
  ExplorerController c, {
  List<PlayerDirectoryEntry>? recorded,
}) {
  final rows = recorded ?? playerDirectory(facts, c);
  final population = c.market.population;
  final catalog = c.market.catalogAvailable
      ? (c.market.pendingCatalog ?? c.market.catalog)
      : null;
  final validCatalog = catalog?.gameId == facts.bundle.member.gameId
      ? catalog
      : null;
  final known = {for (final r in rows) r.player.id};
  final species = <String, Set<String>>{};
  for (final r in population?.references ?? const []) {
    final entity = r['entity'], s = r['species'];
    if (entity is! String ||
        s is! String ||
        r['line'] is! num ||
        known.contains(entity) ||
        !{
          MarketFamily.player,
          MarketFamily.touchdown,
        }.contains(familyOfSpecies(s, entity))) {
      continue;
    }
    (species[entity] ??= {}).add(s);
  }
  if (validCatalog != null) {
    for (final entry in validCatalog.playerIdentities.entries) {
      if (known.contains(entry.key)) continue;
      for (final offer
          in validCatalog.index.offersByEntity[entry.key] ??
              const <MarketOffer>[]) {
        final quote = validCatalog.index
            .quotesFor(offer.id, source: offer.source)
            .firstOrNull;
        if (quote?.status == MarketQuoteStatus.active) {
          (species[entry.key] ??= {}).add(offer.definition.species);
        }
      }
    }
  }
  final extra = <PlayerDirectoryEntry>[];
  for (final entry in species.entries) {
    final quoted = validCatalog?.playerIdentities[entry.key];
    final native = population?.identities[entry.key];
    final identity = quoted != null
        ? {
            'name': quoted.name,
            'team': quoted.team,
            'position': quoted.position,
          }
        : native;
    if (identity is! Map ||
        identity['name'] is! String ||
        !{facts.away.code, facts.home.code}.contains(identity['team'])) {
      continue;
    }
    final kinds = entry.value;
    final position =
        identity['position'] as String? ??
        (kinds.contains('PASS_YARDS')
            ? 'QB'
            : kinds.contains('RUSH_YARDS')
            ? 'RB'
            : kinds.contains('RECEIVING_YARDS') || kinds.contains('RECEPTIONS')
            ? 'REC'
            : null);
    final player = WorkspacePlayer({
      'id': entry.key,
      'name': identity['name'],
      'targets': 0,
      'priorTeams': <String>[],
      'hasObservedWorkload': false,
      'position': ?position,
    }, identity['team'] as String);
    final gaps =
        c.gameGaps.where((g) => g.definition.entity == player.id).toList()
          ..sort((a, b) => b.gapPoints.abs().compareTo(a.gapPoints.abs()));
    final gap = gaps.firstOrNull;
    final reading = PlayerPortraitReading.resolve(
      player,
      population,
      selected: gap?.definition,
      catalog: validCatalog,
    );
    if (!reading.hasLine) continue;
    extra.add(
      PlayerDirectoryEntry(
        reading,
        gap,
        hasPrice:
            reading.posted != null || _hasPrice(reading, c) || gap != null,
      ),
    );
  }
  return [...rows.where((row) => row.hasLine), ...extra];
}

/// The sheet, grouped rather than sorted-and-labelled: one group per team,
/// away first as the title reads, football order inside, then depth (the
/// saved-line count stands in where the roster's depth is unknown), then
/// name. Only players with a saved line enter this list. The gap sits
/// in the row and never sets the order unless the reader asks for it, and
/// then only inside a position.
List<PlayerSheetGroup> playerSheet(
  WorkspaceFacts facts,
  ExplorerController c, {
  bool byGap = false,
  String query = '',
  List<PlayerDirectoryEntry>? entries,
}) {
  entries ??= playerLines(facts, c);
  final lines = <String, int>{};
  for (final r in c.market.population?.references ?? const []) {
    final entity = r['entity'];
    if (entity is String) lines[entity] = (lines[entity] ?? 0) + 1;
  }
  int depth(PlayerDirectoryEntry e) => lines[e.player.id] ?? 0;
  int inside(PlayerDirectoryEntry a, PlayerDirectoryEntry b) {
    if (byGap) {
      final gap = (b.gap?.gapPoints.abs() ?? -1).compareTo(
        a.gap?.gapPoints.abs() ?? -1,
      );
      if (gap != 0) return gap;
    }
    final d = depth(b).compareTo(depth(a));
    return d != 0 ? d : a.player.name.compareTo(b.player.name);
  }

  final q = query.trim().toLowerCase();
  bool shown(PlayerDirectoryEntry e) =>
      q.isEmpty ||
      '${e.player.name} ${e.player.teamCode} ${e.player.position ?? ''}'
          .toLowerCase()
          .contains(q);
  final groups = <PlayerSheetGroup>[];
  for (final (team, home) in [(facts.away, false), (facts.home, true)]) {
    final byPosition = <String?, List<PlayerDirectoryEntry>>{};
    for (final e in entries) {
      if (e.player.teamCode != team.code || !shown(e)) continue;
      byPosition.putIfAbsent(e.player.position, () => []).add(e);
    }
    if (byPosition.isEmpty) continue;
    final positions = byPosition.keys.toList()
      ..sort((a, b) {
        final rank = positionRank(a).compareTo(positionRank(b));
        return rank != 0 ? rank : (a ?? '').compareTo(b ?? '');
      });
    groups.add(
      PlayerSheetGroup(
        team,
        home: home,
        positions: [
          for (final position in positions)
            PlayerSheetPosition(position, byPosition[position]!..sort(inside)),
        ],
      ),
    );
  }
  return groups;
}
