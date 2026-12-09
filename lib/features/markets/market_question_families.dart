import 'dart:convert';
import 'dart:math' as math;

import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_controller.dart';
import 'game_market_rows.dart';
import 'market_contract.dart';
import '../../platform/boot_trail.dart';

enum QuestionSection { result, size, shape, scorers }

extension QuestionSectionLabel on QuestionSection {
  String get label => switch (this) {
    QuestionSection.result => 'Game result',
    QuestionSection.size => 'Total points',
    QuestionSection.shape => 'Game shape',
    QuestionSection.scorers => 'Players & scoring',
  };
}

bool playerQuestion(MarketDefinition d) => !teamEntity(d.entity);
String questionKind(MarketDefinition d) => playerQuestion(d)
    ? 'PLAYER:${d.entity}'
    : d.species == 'TEAM_TOTAL'
    ? 'TEAM_TOTAL:${d.entity}'
    : d.species;

/// A navigation family, never a pooled measure. Period, side, comparator and
/// settlement remain on every exact member and in its parameter controls.
String questionFamilyKey(MarketDefinition d) =>
    jsonEncode([d.gameId, d.rules, d.participation, questionKind(d)]);

QuestionSection questionSection(MarketDefinition d) {
  if (playerQuestion(d) ||
      {
        'FIRST_SCORE',
        'LAST_SCORE',
        'TOUCHDOWNS',
        'TOUCHDOWN_YARDS',
        'LONGEST_TOUCHDOWN',
        'FIRST_TD',
        'LAST_TD',
        'ANYTIME_TD',
      }.contains(d.species)) {
    return QuestionSection.scorers;
  }
  if ({'MONEYLINE', 'SPREAD'}.contains(d.species)) {
    return QuestionSection.result;
  }
  if ({'TOTAL', 'TEAM_TOTAL'}.contains(d.species)) return QuestionSection.size;
  return QuestionSection.shape;
}

class ScoreGridCell {
  const ScoreGridCell(this.home, this.away, this.mass, [this.count]);
  final int home, away;
  final double mass;
  final int? count;
  int get code => exactScoreCode(home, away);
}

class ScoreGridData {
  ScoreGridData(
    Iterable<ScoreGridCell> source, {
    this.total,
    required this.unresolved,
  }) : cells = _joint(source);
  static List<ScoreGridCell> _joint(Iterable<ScoreGridCell> source) {
    final byScore = <int, ScoreGridCell>{};
    for (final cell in source) {
      final old = byScore[cell.code];
      byScore[cell.code] = old == null
          ? cell
          : ScoreGridCell(
              cell.home,
              cell.away,
              old.mass + cell.mass,
              old.count == null || cell.count == null
                  ? null
                  : old.count! + cell.count!,
            );
    }
    return List.unmodifiable(
      byScore.values.toList()..sort((a, b) => a.code.compareTo(b.code)),
    );
  }

  final List<ScoreGridCell> cells;
  final int? total;
  final double unresolved;
  ScoreGridCell? get peak => cells.fold<ScoreGridCell?>(
    null,
    (best, cell) => best == null || cell.mass > best.mass ? cell : best,
  );
  bool get modeIdentified {
    final best = peak;
    if (best == null) return false;
    if (unresolved <= 1e-12) return true;
    final runner = cells
        .where((c) => c != best)
        .fold(0.0, (m, c) => math.max(m, c.mass));
    return best.mass > runner + unresolved;
  }

  ScoreGridCell? at(int home, int away) =>
      cells.where((c) => c.home == home && c.away == away).firstOrNull;
}

/// One row exposes one kind of question. Every exact source row stays available
/// here, so collapsing the list cannot drop a price, parameter or settlement.
class GameMarketQuestion extends GameMarketRow {
  GameMarketQuestion(this.anchor, this.members, {this.grid})
    : super(
        definition: anchor.definition,
        count: anchor.count,
        total: anchor.total,
        values: anchor.values,
        gap: anchor.gap,
        quote: anchor.quote,
        fairPriceChance: anchor.fairPriceChance,
        bounds: anchor.bounds,
      );
  final GameMarketRow anchor;
  final List<GameMarketRow> members;
  final ScoreGridData? grid;
  String get key => questionFamilyKey(definition);
  QuestionSection get section => questionSection(definition);
  bool get exactScore => definition.species == 'EXACT_SCORE';
  @override
  String get compactLabel {
    if (exactScore && grid?.modeIdentified != true) return 'Exact score';
    if (definition.species == 'SPREAD') {
      return 'Margin · ${anchor.compactLabel}';
    }
    if (definition.species == 'MONEYLINE') {
      return 'Moneyline · ${anchor.compactLabel}';
    }
    return anchor.compactLabel;
  }

  @override
  String get label => compactLabel;
  @override
  String modelPercent({int? digits, bool symbol = true}) =>
      exactScore && total > 0
      ? '$count / $total'
      : super.modelPercent(digits: digits, symbol: symbol);

  late final Map<String, GameMarketRow> _exact = {
    for (final row in members) row.definition.identity: row,
  };
  late final Map<String, GameMarketRow> _ladders = {
    for (final row in members.reversed) row.definition.ladderIdentity: row,
  };
  List<GameMarketRow> get parameters => _ladders.values.toList();

  /// The chart's row follows its exact active parameter without regrouping
  /// the catalog or copying the previous parameter's price.
  GameMarketQuestion atSelection(MarketDefinition selected) =>
      questionFamilyKey(selected) != key || selected.identity == definition.identity
          ? this
          : GameMarketQuestion(read(selected), members, grid: scoreData(selected));

  // Search the navigation family once, including parameters that are not its
  // current representative. Searching never expands cells into separate rows.
  late final String _searchText = [
    section.label, compactLabel, definition.gameId.replaceAll('_', ' '),
    for (final row in members) ...[
      row.label, row.definition.subject,
      row.definition.species.replaceAll('_', ' '),
      periodLabel(row.definition.period),
      comparatorLabel(row.definition.comparator),
    ],
  ].join(' ').toLowerCase();
  bool matchesSearch(String query) {
    final normalized = query.toLowerCase().trim();
    return normalized.isEmpty ||
        normalized.split(RegExp(r'\s+')).every(_searchText.contains);
  }
  bool get hasPrice => members.any((row) => row.priceChance != null);


  ScoreGridData? scoreData(MarketDefinition d) {
    if (d.species != 'EXACT_SCORE') return null;
    if (d.ladderIdentity == definition.ladderIdentity) return grid;
    final source = _ladders[d.ladderIdentity];
    if (source == null ||
        source.values.isEmpty ||
        source.total != source.values.length) {
      return null;
    }
    final counts = <int, int>{};
    for (final value in source.values) {
      counts[value] = (counts[value] ?? 0) + 1;
    }
    return ScoreGridData(
      counts.entries.map(
        (e) => ScoreGridCell(
          e.key ~/ 1000,
          e.key % 1000,
          e.value / source.total,
          e.value,
        ),
      ),
      total: source.total,
      unresolved: 0,
    );
  }

  GameMarketRow read(MarketDefinition d) {
    final offered = _exact[d.identity];
    if (offered != null) return offered;
    final source = _ladders[d.ladderIdentity];
    final values = source?.values ?? const <int>[];
    int bound(bool inclusive) {
      var lo = 0, hi = values.length;
      final line = d.line ?? 0;
      while (lo < hi) {
        final mid = (lo + hi) >> 1;
        if (inclusive ? values[mid] <= line : values[mid] < line) {
          lo = mid + 1;
        } else {
          hi = mid;
        }
      }
      return lo;
    }

    final count = switch (d.comparator) {
      MarketComparator.over ||
      MarketComparator.wins => values.length - bound(true),
      MarketComparator.atLeast =>
        values.length - bound(d.settlement == MarketSettlement.pushAtLine),
      MarketComparator.under => bound(false),
      MarketComparator.atMost => bound(
        d.settlement != MarketSettlement.pushAtLine,
      ),
      MarketComparator.equals => bound(true) - bound(false),
    };
    return GameMarketRow(
      definition: d,
      count: count,
      total: values.length,
      values: values,
    );
  }

  (double, double)? range(MarketDefinition d) {
    final values = _ladders[d.ladderIdentity]?.values;
    if (values?.isNotEmpty == true) {
      return (values!.first.toDouble(), values.last.toDouble());
    }
    final lines = members
        .where((r) => r.definition.ladderIdentity == d.ladderIdentity)
        .map((r) => r.definition.line)
        .whereType<double>()
        .toList();
    if (lines.isEmpty) return null;
    return (lines.reduce(math.min), lines.reduce(math.max));
  }
}

int _kindOrder(MarketDefinition d) => switch (d.species) {
  'MONEYLINE' => 0,
  'SPREAD' => 1,
  'TOTAL' => 0,
  'TEAM_TOTAL' => 1,
  'EXACT_SCORE' => 0,
  'HALF_FULL' => 1,
  'OVERTIME' => 2,
  _ => 10,
};

List<GameMarketQuestion> groupMarketQuestions(
  List<GameMarketRow> rows, {
  MarketCatalog? catalog,
  MarketDefinition? selected,
}) {
  final buckets = <String, List<GameMarketRow>>{};
  for (final row in rows) {
    (buckets[questionFamilyKey(row.definition)] ??= []).add(row);
  }
  bool main(GameMarketRow r) =>
      catalog?.index.offersByIdentity[r.definition.identity]?.any(
        (o) => o.mainLine,
      ) ??
      false;
  int compare(GameMarketRow a, GameMarketRow b) {
    for (final flags in [
      (
        a.definition.period == MarketPeriod.fullGame,
        b.definition.period == MarketPeriod.fullGame,
      ),
      (main(a), main(b)),
      (a.chance != null, b.chance != null),
      (a.priceChance != null, b.priceChance != null),
      (
        a.definition.comparator == MarketComparator.over ||
            a.definition.comparator == MarketComparator.wins,
        b.definition.comparator == MarketComparator.over ||
            b.definition.comparator == MarketComparator.wins,
      ),
    ]) {
      if (flags.$1 != flags.$2) return flags.$1 ? -1 : 1;
    }
    // Within a posted ladder the price nearest even money is the stable
    // opening line. This does not choose a mean or change a probability law.
    final near = ((a.priceChance ?? .5) - .5).abs().compareTo(
      ((b.priceChance ?? .5) - .5).abs(),
    );
    return near != 0
        ? near
        : a.definition.identity.compareTo(b.definition.identity);
  }

  final grouped = <GameMarketQuestion>[];
  for (final members in buckets.values) {
    members.sort(compare);
    var anchor = members.first;
    ScoreGridData? grid;
    if (anchor.definition.species == 'EXACT_SCORE') {
      if (anchor.values.isNotEmpty && anchor.total == anchor.values.length) {
        final counts = <int, int>{};
        for (final value in anchor.values) {
          counts[value] = (counts[value] ?? 0) + 1;
        }
        grid = ScoreGridData(
          counts.entries.map(
            (e) => ScoreGridCell(
              e.key ~/ 1000,
              e.key % 1000,
              e.value / anchor.total,
              e.value,
            ),
          ),
          total: anchor.total,
          unresolved: 0,
        );
      }
      if (grid?.peak case final peak?) {
        final old = anchor.definition;
        final codes = old.gameId.split('_');
        final d = MarketDefinition(
          gameId: old.gameId,
          family: old.family,
          period: old.period,
          entity: old.entity,
          subject:
              '${codes.last} ${peak.home}, ${codes[codes.length - 2]} ${peak.away}',
          species: old.species,
          comparator: MarketComparator.equals,
          line: peak.code.toDouble(),
          rules: old.rules,
          participation: old.participation,
          settlement: old.settlement,
        );
        anchor =
            members
                .where((r) => r.definition.identity == d.identity)
                .firstOrNull ??
            GameMarketRow(
              definition: d,
              count: peak.count ?? 0,
              total: grid!.total ?? 0,
              values: anchor.values,
            );
        if (!members.any(
          (r) => r.definition.identity == anchor.definition.identity,
        )) {
          members.add(anchor);
        }
      }
    } else {
      anchor =
          members
              .where((r) => r.definition.identity == selected?.identity)
              .firstOrNull ??
          anchor;
    }
    grouped.add(
      GameMarketQuestion(
        anchor,
        List.unmodifiable(members),
        grid: grid,
      ),
    );
  }
  return grouped..sort((a, b) {
    final section = a.section.index.compareTo(b.section.index);
    if (section != 0) return section;
    final kind = _kindOrder(a.definition).compareTo(_kindOrder(b.definition));
    if (kind != 0) return kind;
    final name = a.definition.subject.compareTo(b.definition.subject);
    return name != 0 ? name : a.key.compareTo(b.key);
  });
}

final _memo = Expando<(Object, List<GameMarketQuestion>)>(
  'marketQuestionFamilies',
);

/// Lets go of the rows kept for [c]: a page that has left its game drops
/// what they hold of that game's catalog, and the next reader builds anew.
void forgetMarketQuestions(ExplorerController c) {
  _memo[c] = null;
  forgetGameMarketRows(c);
}
List<GameMarketQuestion> gameMarketQuestions(ExplorerController c) {
  final key = (
    c.cardIdentity?.snapshotKey,
    c.market.population,
    c.market.catalog,
    c.market.catalogAvailable,
    c.gapSlate,
  );
  final cached = _memo[c];
  if (cached?.$1 == key) return List.of(cached!.$2);
  bootTrail('market rows: building');
  final questions = groupMarketQuestions(
    gameMarketRows(c),
    catalog: c.market.catalogAvailable ? c.market.catalog : null,
    selected: c.selectedDefinition,
  );
  _memo[c] = (key, questions);
  // The ladders the population holds after this build, as counts.
  final ladders = ladderStats(c.market.population);
  bootTrail(
    'market rows: ${grouped(questions.length)} questions · '
    '${grouped(ladders.ladders)} ladders · ${grouped(ladders.ints)} ints',
  );
  return List.of(questions);
}
