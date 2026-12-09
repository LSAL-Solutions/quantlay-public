import 'package:flutter/material.dart';

import '../explorer/explorer_bundle.dart';
import '../markets/market_contract.dart';
import '../markets/market_population.dart';
import '../workspace/workspace_data.dart';

/// What one player's line on the hero says, and where the number comes from.
///
/// A sportsbook price is never folded into a simulated chance: the chance is
/// this product's own reading of its saved outcomes, the price is somebody
/// else's, and each is shown as itself or not at all.
enum PlayerStatKind {
  /// Recorded involvement — targets in the saved 2025 sample. The target
  /// icon.
  involvement,

  /// A receiving-yards line and the simulated chance of clearing it.
  line,

  /// The simulated chance of a touchdown.
  touchdown,
}

class PlayerStat {
  const PlayerStat({
    required this.kind,
    required this.label,
    required this.value,
    required this.basis,
    this.price,
    this.sample = false,
    this.chance,
  });

  final PlayerStatKind kind;
  final double? chance;

  /// The short label beside the icon: `O 16.5`, `Anytime TD`, `Targets`.
  final String label;

  /// The figure: `67% sim`, `95 · 2025`.
  final String value;

  /// A verified sportsbook price, kept apart from the simulated chance, or
  /// null when the reference carries none.
  final String? price;

  /// Where the figure comes from, for the accessible name and the caption.
  final String basis;

  /// A clearly labelled sample value, for fixtures only.
  final bool sample;

  IconData get icon => switch (kind) {
    PlayerStatKind.involvement => Icons.track_changes,
    PlayerStatKind.line => Icons.straighten,
    PlayerStatKind.touchdown => Icons.sports_football,
  };

  String get spoken =>
      '$label $value${sample ? ' (sample value)' : ''}'
      '${price == null ? '' : ', sportsbook $price'}';
}

class PlayerInView {
  const PlayerInView({
    required this.id,
    required this.name,
    required this.teamCode,
    required this.stat,
    this.position,
    this.portrait,
    this.featured = false,
    this.muted = false,
  });
  final String id, name, teamCode;
  final String? position, portrait;
  final PlayerStat stat;
  final bool featured, muted;

  /// The surname, for the strip's one-line name.
  String get shortName {
    final parts = name.split(' ').where((s) => s.isNotEmpty).toList();
    if (parts.length <= 1) return name;
    final last = parts.last;
    // Suffixes ride with the surname: "Walker III", "Smith Jr.".
    const suffixes = {'Jr.', 'Sr.', 'II', 'III', 'IV', 'V'};
    if (suffixes.contains(last) && parts.length >= 3) {
      return '${parts[parts.length - 2]} $last';
    }
    return last;
  }

  String get initials => name
      .split(' ')
      .where((s) => s.isNotEmpty)
      .take(2)
      .map((s) => s[0])
      .join();

  String get spoken =>
      '$name${position == null ? '' : ', $position'} — ${stat.spoken}';
}

/// The players most relevant to this matchup and the selected market: one
/// featured and two supporting per team, each with one useful figure.
///
/// The figures are read from the saved population's own measures — the
/// simulated chance of clearing a referenced receiving line, the simulated
/// touchdown chance — and from the recorded 2025 workload. Nothing is made
/// up to fill a slot: a team without measures shows fewer players, and a
/// fixture's sample values say so on every line.
class PlayersInView {
  const PlayersInView({
    required this.away,
    required this.home,
    required this.basis,
    this.sample = false,
    this.species,
  });
  final List<PlayerInView> away, home;

  /// The caption's statement of where the figures come from.
  final String basis;
  final bool sample;

  /// The market species the strip speaks, when a player market is selected.
  final String? species;

  bool get isEmpty => away.isEmpty && home.isEmpty;

  static const perTeam = 3;

  /// Resolve from what is loaded. Returns null when neither the population
  /// nor the recorded workload has arrived, so the hero shows identity alone
  /// rather than a placeholder.
  static PlayersInView? resolve({
    required ExplorerBundle bundle,
    MarketPopulation? population,
    WorkspaceFacts? facts,
    MarketDefinition? selected,
  }) {
    if (population == null && facts == null) return null;
    final player =
        selected != null &&
            (selected.species == 'RECEIVING_YARDS' ||
                selected.species == 'ANYTIME_TD')
        ? selected
        : null;
    final species = player?.species;
    final n = population?.bundle.paths.length ?? 0;
    List<PlayerInView> side(bool home) {
      final code = home ? bundle.homeCode : bundle.awayCode;
      final team = facts == null ? null : (home ? facts.home : facts.away);
      final candidates = <String, _Candidate>{};
      for (final p in team?.players ?? const <WorkspacePlayer>[]) {
        candidates[p.id] = _Candidate(
          id: p.id,
          name: p.name,
          position: p.position,
          portrait: p.image?['path'] as String?,
          targets: p.hasObservedWorkload ? p.targets : null,
        );
      }
      if (population != null) {
        for (final entry in population.identities.entries) {
          final identity = entry.value;
          if (identity is! Map || identity['team'] != code) continue;
          candidates.putIfAbsent(
            entry.key,
            () => _Candidate(id: entry.key, name: '${identity['name']}'),
          );
        }
        for (final c in candidates.values) {
          c.yards = population.measures['RECEIVING_YARDS:${c.id}'];
          c.touchdown = population.measures['ANYTIME_TD:${c.id}'];
          for (final r in population.references) {
            if (r['entity'] != c.id) continue;
            if (r['species'] == 'RECEIVING_YARDS' &&
                r['side'] == 'Over' &&
                r['line'] is num) {
              c.line = (r['line'] as num).toDouble();
              c.linePrice = formatPrice(r['quote']);
            }
            if (r['species'] == 'ANYTIME_TD') {
              c.tdPrice = formatPrice(r['quote']);
            }
          }
        }
      }
      final ranked = candidates.values.where((c) => c.speaks).toList()
        ..sort((a, b) {
          // The selected player leads its own team; then recorded
          // involvement; then the simulation's own reading.
          if (player != null) {
            if (a.id == player.entity) return -1;
            if (b.id == player.entity) return 1;
          }
          final t = (b.targets ?? -1).compareTo(a.targets ?? -1);
          if (t != 0) return t;
          final y = b.meanYards.compareTo(a.meanYards);
          if (y != 0) return y;
          return b.touchdownChance.compareTo(a.touchdownChance);
        });
      final chosen = ranked.take(perTeam).toList();
      return [
        for (final (i, c) in chosen.indexed)
          PlayerInView(
            id: c.id,
            name: c.name,
            teamCode: code,
            position: c.position,
            portrait: c.portrait,
            featured: i == 0,
            muted:
                selected != null &&
                {
                  MarketFamily.player,
                  MarketFamily.touchdown,
                }.contains(selected.family) &&
                selected.entity != c.id,
            stat: c.stat(
              featured: i == 0,
              species: species,
              selected: player?.entity == c.id ? player : null,
              n: n,
            ),
          ),
      ];
    }

    final away = side(false), home = side(true);
    return PlayersInView(
      away: away,
      home: home,
      species: species,
      basis: population == null
          ? 'Recorded 2025 workload; no simulated chances until the saved population is read.'
          : 'Simulated chances from ${_grouped(n)} saved outcomes; targets from the recorded 2025 sample. Sportsbook prices are shown only when a verified quote exists.',
    );
  }

  /// A fixture's strip: every value labelled a sample, no forecast implied.
  static PlayersInView fixture(String awayCode, String homeCode) {
    List<PlayerInView> side(String code, List<String> names) => [
      for (final (i, name) in names.indexed)
        PlayerInView(
          id: 'sample-$code-$i',
          name: name,
          teamCode: code,
          position: const ['WR', 'TE', 'RB'][i],
          featured: i == 0,
          stat: i == 0
              ? const PlayerStat(
                  kind: PlayerStatKind.line,
                  label: 'O 62.5',
                  value: '54% sim',
                  chance: .54,
                  basis: 'Sample value',
                  sample: true,
                )
              : PlayerStat(
                  kind: PlayerStatKind.involvement,
                  label: 'Targets',
                  value: '${[0, 88, 61][i]} · 2025',
                  basis: 'Sample value',
                  sample: true,
                ),
        ),
    ];
    return PlayersInView(
      away: side(awayCode, const [
        'Sample Receiver',
        'Sample End',
        'Sample Back',
      ]),
      home: side(homeCode, const [
        'Sample Wideout',
        'Sample Tight End',
        'Sample Runner',
      ]),
      basis: 'Sample values for the fixture — not a forecast.',
      sample: true,
      species: 'RECEIVING_YARDS',
    );
  }

  /// An American price from a reference's quote — a number, or a map with
  /// an `american` figure — or null when there is no verified quote.
  static String? formatPrice(Object? quote) {
    final n = switch (quote) {
      num v => v,
      Map m when m['american'] is num => m['american'] as num,
      _ => null,
    };
    if (n == null) return null;
    final v = n.round();
    return v > 0 ? '+$v' : '−${v.abs()}';
  }

  static String _grouped(int n) {
    final s = n.toString();
    final out = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
      out.write(s[i]);
    }
    return out.toString();
  }
}

class _Candidate {
  _Candidate({
    required this.id,
    required this.name,
    this.position,
    this.portrait,
    this.targets,
  });
  final String id, name;
  final String? position, portrait;
  final int? targets;
  MarketMeasure? yards, touchdown;
  double? line;
  String? linePrice, tdPrice;

  /// A player with nothing to say for them is not shown.
  bool get speaks => targets != null || yards != null || touchdown != null;

  double get meanYards {
    final values = yards?.values.whereType<int>().toList();
    if (values == null || values.isEmpty) return -1;
    return values.fold(0, (a, b) => a + b) / values.length;
  }

  double get touchdownChance => _share(touchdown, (v) => v > 0);

  double _share(MarketMeasure? m, bool Function(int) test) {
    if (m == null) return -1;
    final values = m.values;
    var known = 0, hit = 0;
    for (final v in values) {
      if (v == null) continue;
      known++;
      if (test(v)) hit++;
    }
    // A measure defined on too few paths is not read as a chance.
    if (known < values.length * .9 || known == 0) return -1;
    return hit / known;
  }

  double clearChance(double line) => _share(yards, (v) => v > line);

  PlayerStat stat({
    required bool featured,
    required String? species,
    required MarketDefinition? selected,
    required int n,
  }) {
    final simulated =
        'Simulated from ${PlayersInView._grouped(n)} saved outcomes';
    // The selected market speaks first, then the strip's shared species,
    // then the featured player's own simulated reading, then involvement.
    if (selected != null && selected.species == 'RECEIVING_YARDS') {
      final l = selected.line ?? line;
      final chance = l == null ? -1.0 : clearChance(l);
      if (l != null && chance >= 0) {
        return PlayerStat(
          kind: PlayerStatKind.line,
          label: 'O ${_line(l)}',
          value: '${(chance * 100).round()}% sim',
          chance: chance,
          price: selected.line == null ? linePrice : null,
          basis: simulated,
        );
      }
    }
    if (selected != null && selected.species == 'ANYTIME_TD' ||
        species == 'ANYTIME_TD') {
      final chance = touchdownChance;
      if (chance >= 0) {
        return PlayerStat(
          kind: PlayerStatKind.touchdown,
          label: 'Anytime TD',
          value: '${(chance * 100).round()}% sim',
          chance: chance,
          price: tdPrice,
          basis: simulated,
        );
      }
    }
    if (species == 'RECEIVING_YARDS' || featured) {
      final l = line;
      if (l != null) {
        final chance = clearChance(l);
        if (chance >= 0) {
          return PlayerStat(
            kind: PlayerStatKind.line,
            label: 'O ${_line(l)}',
            value: '${(chance * 100).round()}% sim',
            chance: chance,
            price: linePrice,
            basis: simulated,
          );
        }
      }
      if (featured && touchdownChance >= 0) {
        return PlayerStat(
          kind: PlayerStatKind.touchdown,
          label: 'Anytime TD',
          value: '${(touchdownChance * 100).round()}% sim',
          chance: touchdownChance < 0 ? null : touchdownChance,
          price: tdPrice,
          basis: simulated,
        );
      }
    }
    if (targets != null) {
      return PlayerStat(
        kind: PlayerStatKind.involvement,
        label: 'Targets',
        value: '$targets · 2025',
        basis: 'Recorded 2025 workload',
      );
    }
    if (meanYards >= 0) {
      return PlayerStat(
        kind: PlayerStatKind.line,
        label: 'Rec yds',
        value: '${meanYards.round()} sim',
        basis: simulated,
      );
    }
    return PlayerStat(
      kind: PlayerStatKind.touchdown,
      label: 'Anytime TD',
      value: '${(touchdownChance * 100).round()}% sim',
      chance: touchdownChance < 0 ? null : touchdownChance,
      price: tdPrice,
      basis: simulated,
    );
  }

  static String _line(double l) =>
      l == l.roundToDouble() ? l.round().toString() : l.toStringAsFixed(1);
}
