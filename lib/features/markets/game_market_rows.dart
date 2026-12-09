import 'dart:collection';
import 'dart:typed_data';

import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_controller.dart';
import '../homepage/calibrated_gap.dart';
import 'market_contract.dart';
import '../calculations/forecast_calculator.dart'
    show compactMemoryBudget;
import 'market_population.dart';
import 'market_question_label.dart';
import 'market_result.dart';
import 'market_probability.dart';

class GameMarketRow {
  const GameMarketRow({
    required this.definition,
    required this.count,
    required this.total,
    required this.values,
    this.gap,
    this.quote,
    this.fairPriceChance,
    this.bounds,
  });

  /// A line whose chance the forecast read out (a backend reading's
  /// `ReadingMarketLine`) rather than one counted here: no rows of its own,
  /// its chance held as its own bounds.
  GameMarketRow.read(this.definition, double chance)
    : count = 0,
      total = 0,
      values = const [],
      gap = null,
      quote = null,
      fairPriceChance = null,
      bounds = (chance, chance);
  final MarketDefinition definition;
  final int count, total;
  final List<int> values;
  final CalibratedGap? gap;
  final MarketQuote? quote;

  /// A quote never supplies a model count. Weighted summaries carry bounds,
  /// while the full uniform source retains its original integer denominator.
  final (double, double)? bounds;
  double? get chance {
    if (total > 0) return count / total;
    final range = bounds;
    return range != null && (range.$2 - range.$1).abs() <= 1e-12
        ? range.$1 : null;
  }
  String get modelStatus => bounds == null ? 'Unavailable' : 'Unresolved';
  String modelPercent({int? digits, bool symbol = true}) {
    final point = chance;
    digits ??= point == null ? 2 : 1;
    if (point != null) {
      return '${(point * 100).toStringAsFixed(digits)}${symbol ? '%' : ''}';
    }
    return modelStatus;
  }

  String massBoundsLabel({int digits = 2, bool symbol = true}) {
    final range = bounds;
    if (range == null) return 'Unavailable';
    final low = (range.$1 * 100).toStringAsFixed(digits);
    final high = (range.$2 * 100).toStringAsFixed(digits);
    return '${low == high ? low : '$low–$high'}${symbol ? '%' : ''}';
  }

  String get savedRead => total > 0
      ? '${grouped(count)} of ${grouped(total)} saved games'
      : bounds != null
      ? '${massBoundsLabel()} of original-world mass; unresolved mass remains in the bounds'
      : 'No saved model read for this question';
  final double? fairPriceChance;
  double? get priceChance =>
      fairPriceChance ?? quote?.impliedChance ?? gap?.priceChance;
  bool get marginRemoved =>
      fairPriceChance != null || (quote == null && gap?.marginRemoved == true);
  double? get difference => priceChance == null || chance == null
      ? null
      : (chance! - priceChance!) * 100;
  bool get sample => quote == null && gap?.isMock == true;
  String get label => marketQuestionLabel(definition);
  String get compactLabel => compactMarketQuestionLabel(definition);
}

typedef _RowsKey = (
  Object?,
  Object?,
  Object?,
  bool,
  Object?,
  Object?,
  ExplorerQuestion,
  int,
);
final _rowsMemo = Expando<(_RowsKey, List<GameMarketRow>)>('gameMarketRows');

/// Lets go of the rows kept for [c] ([forgetMarketQuestions]).
void forgetGameMarketRows(ExplorerController c) => _rowsMemo[c] = null;

/// All supported questions, including tails and unpriced archived thresholds
/// until the game's prices are read; from then on only priced lines the model
/// counts, and the reader's selected question ([_gameMarketRows]).
/// Eligibility determines the weekly lead only; it never removes a rail row.
/// The rows are kept on the controller while the forecast, the catalog, the
/// gap slate, the applied question and the game's lines stand; callers get
/// their own copy to order as they like.
List<GameMarketRow> gameMarketRows(ExplorerController c) {
  final m = c.market;
  final key = (
    c.cardIdentity?.snapshotKey,
    m.population,
    m.catalog,
    m.catalogAvailable,
    c.gapSlate,
    m.applied,
    c.question,
    GameLines.revision.value,
  );
  final memo = _rowsMemo[c];
  if (memo != null && memo.$1 == key) return List.of(memo.$2);
  final rows = _gameMarketRows(c);
  _rowsMemo[c] = (key, rows);
  return List.of(rows);
}

List<GameMarketRow> _gameMarketRows(ExplorerController c) {
  final b = c.bundle, p = c.market.population;
  if (b == null || p == null) return _catalogRows(c);
  final rows = <String, GameMarketRow>{};
  for (final gap in c.gameGaps) {
    rows[gap.definition.identity] = GameMarketRow(
      definition: gap.definition,
      count: gap.count,
      total: gap.denominator,
      values: gap.values,
      gap: gap,
    );
  }
  {
    final defs = <MarketDefinition>[
      ...rows.values.map((r) => r.definition),
      for (final ref in p.references)
        if (ref['line'] != null)
          if (p.measures['${ref['species']}:${ref['entity']}']
              case final MarketMeasure measure)
            archivedQuestion(b.member.gameId, {
              ...ref,
              'subject': measure.label,
            }),
      if (c.selectedDefinition case final MarketDefinition d) d,
      MarketDefinition(
        gameId: b.member.gameId,
        family: MarketFamily.total,
        period: MarketPeriod.fullGame,
        entity: 'G',
        subject: 'Game',
        species: 'OVERTIME',
        comparator: MarketComparator.atLeast,
        line: 1,
      ),
      for (final entity in ['A', 'H'])
        MarketDefinition(
          gameId: b.member.gameId,
          family: MarketFamily.teamTotal,
          period: MarketPeriod.fullGame,
          entity: entity,
          subject: entity == 'A' ? b.awayCode : b.homeCode,
          species: 'TEAM_TOTAL',
          comparator: MarketComparator.over,
          line: 24.5,
        ),
      for (final period in [MarketPeriod.firstHalf, MarketPeriod.secondHalf])
        MarketDefinition(
          gameId: b.member.gameId,
          family: MarketFamily.total,
          period: period,
          entity: 'G',
          subject: 'Game',
          species: 'TOTAL',
          comparator: MarketComparator.over,
          line: 23.5,
        ),
    ];
    final quotes = <String, MarketQuote>{};
    final catalog = c.market.catalog;
    // Owner 2026-09-28: "where pricing is unavailable do not show". Once the
    // game's prices are read, a line no book prices stays off the list (the
    // reader's own selected question and the gap rows still show), and so
    // does a priced line this population cannot count. Before the prices
    // arrive the rows stand as they are: a phone reads its prices only once
    // rows are in view ([MarketFilterController.wantPrices]).
    final priced = catalog != null && c.market.catalogAvailable;
    final selected = c.selectedDefinition?.identity;
    if (catalog != null && c.market.catalogAvailable) {
      final index = catalog.index;
      for (final offer in catalog.offers) {
        defs.add(offer.definition);
        final q = index.quotesFor(offer.id).firstOrNull;
        if (q == null || q.status != MarketQuoteStatus.active) continue;
        final old = quotes[offer.definition.identity];
        if (old == null || q.impliedChance < old.impliedChance) {
          quotes[offer.definition.identity] = q;
        }
      }
    }
    // Every line on a ladder reads the same per-path values; each row counts
    // by binary search over its ladder's sorted column, kept for the
    // population's life ([_ladder]).
    final unique = {for (final d in defs) d.identity: d}.values.toList();
    List<int>? columnOf(MarketDefinition d) => _ladder(p, d);
    final quotedByLadder = <String, List<(MarketDefinition, MarketQuote)>>{};
    for (final d in unique) {
      final q = quotes[d.identity];
      if (q != null) (quotedByLadder[_complementKey(d)] ??= []).add((d, q));
    }
    for (final d in unique) {
      if (priced &&
          quotes[d.identity] == null &&
          d.identity != selected &&
          !rows.containsKey(d.identity)) {
        continue;
      }
      final values = p.unavailable(d) == null ? columnOf(d) : null;
      if (values == null) continue;
      final n = values.length, line = d.line;
      final count = switch (d.comparator) {
        MarketComparator.over => n - _above(values, line!),
        MarketComparator.under => _atLeast(values, line!),
        MarketComparator.atLeast => n - _atLeast(values, line!),
        MarketComparator.atMost => _above(values, line!),
        MarketComparator.equals =>
          _above(values, line!) - _atLeast(values, line),
        MarketComparator.wins => n - _above(values, 0),
      };
      // A push anywhere in the population keeps the row off the quote.
      final pushes = switch (d.settlement) {
        MarketSettlement.pushAtLine when line != null =>
          _above(values, line) > _atLeast(values, line),
        MarketSettlement.tiePush => _above(values, 0) > _atLeast(values, 0),
        _ => false,
      };
      final q = pushes ? null : quotes[d.identity];
      final probability = q == null
          ? null
          : quotedProbability(
              d,
              q,
              quotedByLadder[_complementKey(d)] ?? const [],
            );
      rows[d.identity] = GameMarketRow(
        definition: d,
        count: count,
        total: n,
        values: values,
        gap: rows[d.identity]?.gap,
        quote: q,
        fairPriceChance: probability?.marginRemoved == true
            ? probability!.chance
            : null,
      );
    }
  }
  return rows.values.toList()..sort((a, b) {
    if (a.difference == null && b.difference != null) return 1;
    if (b.difference == null && a.difference != null) return -1;
    final gap = (b.difference?.abs() ?? 0).compareTo(a.difference?.abs() ?? 0);
    if (gap != 0) return gap;
    final type = a.definition.family.index.compareTo(b.definition.family.index);
    return type != 0
        ? type
        : a.definition.identity.compareTo(b.definition.identity);
  });
}

/// Quotes and saved reads have independent admission. A missing joint
/// player/period population must not suppress a real quoted contract.
List<GameMarketRow> _catalogRows(ExplorerController c) {
  final identity = c.cardIdentity;
  if (identity == null) return const [];
  final defs = <String, MarketDefinition>{};
  void add(MarketDefinition d) => defs[d.identity] = d;
  for (final gap in c.gameGaps) {
    add(gap.definition);
  }
  final quotes = <String, MarketQuote>{};
  final catalog = c.market.catalog;
  if (catalog != null &&
      c.market.catalogAvailable &&
      catalog.gameId == identity.member.gameId) {
    for (final offer in catalog.offers) {
      final q = catalog.index.quotesFor(offer.id).firstOrNull;
      if (q == null || q.status != MarketQuoteStatus.active) continue;
      add(offer.definition);
      final old = quotes[offer.definition.identity];
      if (old == null || q.impliedChance < old.impliedChance) {
        quotes[offer.definition.identity] = q;
      }
    }
  }
  final gaps = {for (final gap in c.gameGaps) gap.definition.identity: gap};
  return [
    for (final d in defs.values)
      GameMarketRow(
        definition: d,
        count: gaps[d.identity]?.count ?? 0,
        total: gaps[d.identity]?.denominator ?? 0,
        values: gaps[d.identity]?.values ?? const [],
        gap: gaps[d.identity],
        quote: quotes[d.identity],
      ),
  ];
}

/// Each ladder's values, sorted, kept for the population's life, so a
/// catalog of thousands of alternate lines, a changed question or a moved
/// threshold costs binary searches, never another pass over the paths.
final _ladders = Expando<_LadderStore>('marketLadders');

/// Lets go of the ladders built from [p]: the rows keep their views, and
/// each builds its ladder anew on the next read.
void forgetLadders(MarketPopulation p) => _ladders[p]?.releaseAll();

/// How many ladders [p] holds and the ints across them, for the boot trail:
/// counts the app already knows, never a measurement. An int is 2 bytes
/// where a ladder's values fit, else 4.
({int ladders, int ints}) ladderStats(MarketPopulation? p) {
  final held = p == null ? null : _ladders[p];
  return (
    ladders: held?.built.length ?? 0,
    ints: held?.built.values.fold<int>(0, (sum, v) => sum + v.length) ?? 0,
  );
}

/// The ladders built from one population, by (species, entity, period). A
/// row holds a view, not the ladder: on a phone the store keeps the last
/// [phoneCap] built and a view whose ladder was let go builds it again on
/// its next read, so the rows of two hundred questions never hold two
/// hundred sorted columns at once. A desktop keeps them all.
class _LadderStore {
  static const phoneCap = 32;

  /// Whether each ladder asked for has values; null values make no ladder.
  final known = <String, bool>{};
  final built = <String, List<int>>{};
  final order = <String>[];
  final views = <String, _LadderView>{};

  List<int> resolve(String key, List<int> Function() build) {
    final kept = built[key];
    if (kept != null) {
      if (order.last != key) {
        order.remove(key);
        order.add(key);
      }
      return kept;
    }
    final list = build();
    keep(key, list);
    return list;
  }

  void keep(String key, List<int> list) {
    built[key] = list;
    order.remove(key);
    order.add(key);
    if (!compactMemoryBudget) return;
    while (order.length > phoneCap) {
      final old = order.removeAt(0);
      built.remove(old);
      views[old]?._list = null;
    }
  }

  void releaseAll() {
    built.clear();
    order.clear();
    for (final view in views.values) {
      view._list = null;
    }
  }
}

/// A row's read of a ladder: the ladder itself while the store keeps it,
/// built again when it was let go.
class _LadderView extends ListBase<int> {
  _LadderView(this.store, this.key, this.p, this.d);
  final _LadderStore store;
  final String key;
  final MarketPopulation p;
  final MarketDefinition d;
  List<int>? _list;
  List<int> get _resolved =>
      _list ??= store.resolve(key, () => _buildLadder(p, d)!);
  @override
  int get length => _resolved.length;
  @override
  set length(int _) => throw UnsupportedError('A ladder is read-only.');
  @override
  int operator [](int index) => _resolved[index];
  @override
  void operator []=(int index, int value) =>
      throw UnsupportedError('A ladder is read-only.');
}

/// A ladder (species, entity, period) read once from the calculation
/// kernel's column, the one the conditional counts read, and sorted by
/// counting its values, which are small integers. Null when a path holds no
/// value, as the per-path evaluation gives.
List<int>? _ladder(MarketPopulation p, MarketDefinition d) {
  final store = _ladders[p] ??= _LadderStore();
  final key = '${d.species}:${d.entity}:${d.period.name}';
  final known = store.known[key];
  if (known == false) return null;
  if (known == null) {
    final list = _buildLadder(p, d);
    store.known[key] = list != null;
    if (list == null) return null;
    store.keep(key, list);
  }
  return store.views[key] ??= _LadderView(store, key, p, d);
}

List<int>? _buildLadder(MarketPopulation p, MarketDefinition d) {
  final column = p.calculations.column(MarketResult.wireDefinition(d));
  if (column.isEmpty) return const [];
  var low = column.first ?? 0, high = low;
  for (final v in column) {
    if (v == null) return null;
    if (v < low) low = v;
    if (v > high) high = v;
  }
  // Two bytes an int where the values fit, as scores and yards do.
  final List<int> sorted = low >= -0x8000 && high <= 0x7fff
      ? Int16List(column.length)
      : Int32List(column.length);
  if (high - low > 1 << 20) {
    // A code too sparse to count by value sorts directly.
    for (var i = 0; i < column.length; i++) {
      sorted[i] = column[i]!;
    }
    sorted.sort();
    return _unmodifiable(sorted);
  }
  final counts = Int32List(high - low + 1);
  for (final v in column) {
    counts[v! - low]++;
  }
  for (var k = 0, at = 0; k < counts.length; k++) {
    final next = at + counts[k];
    sorted.fillRange(at, next, low + k);
    at = next;
  }
  return _unmodifiable(sorted);
}

List<int> _unmodifiable(List<int> sorted) => sorted is Int16List
    ? sorted.asUnmodifiableView()
    : (sorted as Int32List).asUnmodifiableView();

/// The fields a complementary quote must share (market_probability.dart's
/// own rule checks the rest), so a row scans its own ladder, not every quote.
String _complementKey(MarketDefinition d) =>
    '${d.gameId}|${d.entity}|${d.species}|${d.family.name}|${d.period.name}|${d.rules}|${d.participation}';

/// First index of a sorted column whose value is at least [x].
int _atLeast(List<int> sorted, double x) {
  var low = 0, high = sorted.length;
  while (low < high) {
    final mid = (low + high) >> 1;
    if (sorted[mid] < x) {
      low = mid + 1;
    } else {
      high = mid;
    }
  }
  return low;
}

/// First index of a sorted column whose value is above [x].
int _above(List<int> sorted, double x) {
  var low = 0, high = sorted.length;
  while (low < high) {
    final mid = (low + high) >> 1;
    if (sorted[mid] <= x) {
      low = mid + 1;
    } else {
      high = mid;
    }
  }
  return low;
}
