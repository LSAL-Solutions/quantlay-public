import 'player_posted_lines.dart';
import '../markets/market_contract.dart';
import '../markets/market_population.dart';
import '../markets/market_question_label.dart' show archivedQuestion;
import '../markets/market_result.dart';
import '../state/state_words.dart';
import '../workspace/workspace_data.dart';

/// The portrait and its sentence use one exact retained-population reading.
class PlayerPortraitReading {
  const PlayerPortraitReading(
    this.player,
    this.definition,
    this.result, {
    this.waiting = false,
    this.posted,
  });
  final bool waiting;
  final PlayerPostedLine? posted;
  bool get hasLine => definition != null;

  /// The Players block board's row words for a player without a line.
  String get _rowWords =>
      waiting ? PlayerLineWords.rowWaiting : PlayerLineWords.rowNone;
  String get readout => chance != null
      ? '$perHundred / 100'
      : hasLine
      ? '—'
      : _rowWords;
  final WorkspacePlayer player;
  final MarketDefinition? definition;
  final MarketResult? result;
  double? get chance => result?.chance;
  int? get perHundred => chance == null ? null : (chance! * 100).round();

  factory PlayerPortraitReading.resolve(
    WorkspacePlayer player,
    MarketPopulation? population, {
    MarketDefinition? selected,
    bool waiting = false,
    MarketCatalog? catalog,
  }) {
    final postedLines = playerPostedLines(player, catalog);
    var definition = selected?.entity == player.id ? selected : null;
    if (population == null) {
      final posted = definition == null
          ? postedLines.firstOrNull
          : postedLines
                .where((p) => p.definition.identity == definition!.identity)
                .firstOrNull;
      return PlayerPortraitReading(
        player,
        posted?.definition,
        null,
        waiting: waiting,
        posted: posted,
      );
    }
    if (definition == null) {
      final references = population.references
          .where(
            (r) =>
                r['entity'] == player.id &&
                r['line'] is num &&
                {
                  MarketFamily.player,
                  MarketFamily.touchdown,
                }.contains(familyOfSpecies(r['species'] as String, player.id)),
          )
          .toList();
      final over = references.where((r) => r['side'] == 'Over').toList();
      final candidates = over.isEmpty ? references : over;
      final preferred = selected?.family == MarketFamily.player
          ? selected!.species
          : 'RECEIVING_YARDS';
      final reference =
          candidates.where((r) => r['species'] == preferred).firstOrNull ??
          candidates
              .where((r) => r['species'] == 'RECEIVING_YARDS')
              .firstOrNull ??
          candidates.firstOrNull;
      if (reference != null) {
        definition = archivedQuestion(population.bundle.member.gameId, {
          ...reference,
          'subject': player.name,
        });
      }
    }
    definition ??= postedLines.firstOrNull?.definition;
    final posted = postedLines
        .where((p) => p.definition.identity == definition?.identity)
        .firstOrNull;
    if (definition == null || population.unavailable(definition) != null) {
      return PlayerPortraitReading(
        player,
        posted?.definition,
        null,
        waiting: waiting,
        posted: posted,
      );
    }
    final result = MarketResult.evaluate(
      population,
      MarketQuery(
        snapshotKey: population.bundle.snapshotKey,
        revision: 0,
        clauses: [MarketClause(id: 'portrait', definition: definition)],
      ),
    );
    return PlayerPortraitReading(player, definition, result, posted: posted);
  }

  String get metadata => [
    player.teamCode,
    if (player.position != null) player.position!,
    if (lineLabel.isNotEmpty) lineLabel,
  ].join(' · ');

  String get lineLabel {
    // Posted contracts determine membership, not the portrait/list text.
    // Keep the existing numerical reading format when that data exists.
    if (posted != null && result == null) return '';
    final d = definition;
    if (d == null) return _rowWords.toUpperCase();
    final comparator = switch (d.comparator) {
      MarketComparator.over => 'OVER',
      MarketComparator.under => 'UNDER',
      MarketComparator.atLeast => 'AT LEAST',
      MarketComparator.atMost => 'AT MOST',
      _ => 'EXACTLY',
    };
    final unit = switch (d.species) {
      'RECEIVING_YARDS' => 'REC YD',
      'RECEPTIONS' => 'REC',
      'RUSH_YARDS' => 'RUSH YD',
      'PASS_YARDS' => 'PASS YD',
      'ANYTIME_TD' => 'SCORER',
      _ => measureLabel(d.species).toUpperCase(),
    };
    return '$comparator ${marketNumber(d.line ?? 0)} $unit';
  }

  String get sentence {
    final d = definition, value = perHundred;
    if (d == null || value == null) {
      if (posted != null) return '—';
      final status = '${sentenceCase(_rowWords)}.';
      return !waiting && player.hasObservedWorkload
          ? '${player.targets} targets in the recorded 2025 sample. $status'
          : status;
    }
    final boundary =
        '${marketNumber(d.line ?? 0)} ${measureLabel(d.species).toLowerCase()}';
    final event = switch (d.comparator) {
      MarketComparator.over => 'Clears $boundary',
      MarketComparator.under => 'Finishes below $boundary',
      MarketComparator.atLeast => 'Reaches $boundary',
      MarketComparator.atMost => 'Finishes at or below $boundary',
      _ => 'Finishes with $boundary',
    };
    return '$event in about $value of every 100 ${result!.unknown > 0 ? 'eligible ' : ''}simulated games.';
  }
}
