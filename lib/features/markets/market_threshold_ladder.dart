import 'market_contract.dart';
import 'market_result.dart';

class MarketThresholdStep {
  const MarketThresholdStep({
    required this.threshold,
    required this.definition,
    required this.count,
    required this.selected,
    this.prices = const [],
  });
  final int threshold, count;
  final MarketDefinition definition;
  final bool selected;
  final List<MarketThresholdPrice> prices;

  String get boundary => switch (definition.comparator) {
    MarketComparator.over || MarketComparator.atLeast => '$threshold+',
    _ => '≤$threshold',
  };
}

/// A source is attached only to its exact offered contract. Missing, paused or
/// old quotes stay distinguishable from a current sportsbook price.
class MarketThresholdPrice {
  const MarketThresholdPrice(this.offer, this.quote);
  final MarketOffer offer;
  final MarketQuote? quote;
}

/// Consecutive integer outcome boundaries, evaluated against the same complete
/// query. Strict and inclusive comparisons retain their original contracts.
class MarketThresholdLadder {
  MarketThresholdLadder(
    MarketResult result,
    MarketClause clause, {
    MarketCatalog? catalog,
    int quotedReach = 0,
  }) {
    final d = clause.definition;
    if (!supports(d)) return;
    final values = [
      for (final i in result.eligible)
        if (result.population.value(d, i) case final int value) value,
    ];
    if (values.isEmpty) return;
    final low = values.reduce((a, b) => a < b ? a : b);
    final high = values.reduce((a, b) => a > b ? a : b);
    final selected = boundaryOf(d);
    final sources = catalog?.gameId == d.gameId ? catalog : null;
    if (selected < low || selected > high) return;
    // Two thresholds either side, and on request out to the nearest line
    // the book offers on each side, so a quote near the question is drawn
    // where it actually sits rather than left off the curve.
    var from = selected - 2, to = selected + 2;
    if (quotedReach > 0 && sources != null) {
      final offered = {
        for (final offer
            in sources.index.offersByLadder[d.ladderIdentity] ??
                const <MarketOffer>[])
          if (offer.definition.line?.isFinite == true)
            boundaryOf(offer.definition),
      };
      final below = offered.where((v) => v < from && v >= selected - quotedReach);
      final above = offered.where((v) => v > to && v <= selected + quotedReach);
      if (below.isNotEmpty && !offered.any((v) => v >= from && v < selected)) {
        from = below.reduce((a, b) => a > b ? a : b);
      }
      if (above.isNotEmpty && !offered.any((v) => v <= to && v > selected)) {
        to = above.reduce((a, b) => a < b ? a : b);
      }
    }
    steps = List.unmodifiable([
      for (var value = from; value <= to; value++)
        if (value >= low && value <= high)
          _step(result, clause, value, selected, sources),
    ]);
  }
  List<MarketThresholdStep> steps = const [];

  static int boundaryOf(MarketDefinition d) => switch (d.comparator) {
    MarketComparator.over => d.line!.floor() + 1,
    MarketComparator.under => d.line!.ceil() - 1,
    MarketComparator.atLeast => d.line!.ceil(),
    _ => d.line!.floor(),
  };

  static bool supports(MarketDefinition d) =>
      d.line != null &&
      d.line!.isFinite &&
      !{'ANYTIME_TD', 'OVERTIME'}.contains(d.species) &&
      {
        MarketComparator.over,
        MarketComparator.under,
        MarketComparator.atLeast,
        MarketComparator.atMost,
      }.contains(d.comparator);

  static MarketThresholdStep _step(
    MarketResult result,
    MarketClause clause,
    int value,
    int selected,
    MarketCatalog? catalog,
  ) {
    final d = clause.definition;
    final index = catalog?.index;
    // Over 7 is 8+ on integer support. Under 9 is ≤8. Do not round a
    // strict boundary to the wrong side of its ties, or invent a half-line.
    final line = switch (d.comparator) {
      MarketComparator.over => value - 1,
      MarketComparator.under => value + 1,
      _ => value,
    };
    // Prefer an actual offered alternate at this outcome boundary. Keep its
    // exact line and settlement; a half-point quote is never pasted onto a
    // custom whole-point contract with different push behaviour.
    final offered =
        [
          for (final offer
              in index?.offersByLadder[d.ladderIdentity] ??
                  const <MarketOffer>[])
            if (boundaryOf(offer.definition) == value) offer.definition,
        ]..sort((a, b) {
          final expected = d.line! + value - selected;
          final distance = (a.line! - expected).abs().compareTo(
            (b.line! - expected).abs(),
          );
          return distance != 0 ? distance : a.identity.compareTo(b.identity);
        });
    final next = value == selected
        ? d
        : offered.firstOrNull ?? d.at(line.toDouble());
    final bySource = <String, MarketThresholdPrice>{};
    for (final offer
        in index?.offersByIdentity[next.identity] ?? const <MarketOffer>[]) {
      final quote = index!
          .quotesFor(offer.id, source: offer.source)
          .firstOrNull;
      final prior = bySource[offer.source];
      if (prior == null ||
          (quote != null &&
              (prior.quote == null ||
                  quote.quotedAt.isAfter(prior.quote!.quotedAt)))) {
        bySource[offer.source] = MarketThresholdPrice(offer, quote);
      }
    }
    final prices = bySource.values.toList()
      ..sort((a, b) => a.offer.source.compareTo(b.offer.source));
    return MarketThresholdStep(
      threshold: value,
      definition: next,
      selected: value == selected,
      prices: List.unmodifiable(prices),
      count: value == selected
          ? result.count
          : result.alternative(clause.id, next).count,
    );
  }
}
