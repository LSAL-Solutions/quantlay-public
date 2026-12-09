import 'market_contract.dart';

/// Remove a margin only when the same source supplies an exact, exhaustive
/// opposite event. A missing side is not evidence for an estimated margin.
({double chance, bool marginRemoved}) quotedProbability(
  MarketDefinition definition,
  MarketQuote quote,
  Iterable<(MarketDefinition, MarketQuote)> quoted,
) {
  for (final (other, opposite) in quoted) {
    if (opposite.source != quote.source ||
        opposite.status != MarketQuoteStatus.active ||
        opposite.quotedAt.difference(quote.quotedAt).abs() >
            const Duration(minutes: 2) ||
        !_complements(definition, other)) {
      continue;
    }
    return (
      chance:
          quote.impliedChance / (quote.impliedChance + opposite.impliedChance),
      marginRemoved: true,
    );
  }
  return (chance: quote.impliedChance, marginRemoved: false);
}

bool _complements(MarketDefinition a, MarketDefinition b) {
  if (a.identity == b.identity ||
      a.gameId != b.gameId ||
      a.entity != b.entity ||
      a.species != b.species ||
      a.family != b.family ||
      a.period != b.period ||
      a.rules != b.rules ||
      a.participation != b.participation ||
      a.settlement != MarketSettlement.booleanQuestion ||
      b.settlement != MarketSettlement.booleanQuestion ||
      a.line == null ||
      b.line == null) {
    return false;
  }
  // All retained scores and player measurements are integers. Check every
  // interval around both breakpoints; equality and gaps must be represented.
  final points = <int>{
    for (final line in [a.line!, b.line!])
      for (var v = line.floor() - 1; v <= line.ceil() + 1; v++) v,
  };
  return points.every((v) => a.matches(v) != b.matches(v));
}
