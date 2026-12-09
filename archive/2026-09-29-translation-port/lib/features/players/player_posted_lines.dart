import '../markets/market_contract.dart';
import '../workspace/workspace_data.dart';

/// A book's recorded threshold/price, never a simulated probability.
class PlayerPostedLine {
  const PlayerPostedLine(this.offer, this.quote, {required this.revision});
  final String revision;
  final MarketOffer offer;
  final MarketQuote quote;
  MarketDefinition get definition => offer.definition;
  String get price =>
      '${quote.american >= 0 ? '+' : '−'}${quote.american.abs()}';
  String get readout => '${offer.source} $price';
  String get receipt =>
      'catalogs/${definition.gameId}?v=$revision · ${offer.id} · ${quote.id} · ${quote.quotedAt.toUtc().toIso8601String()}';
}

List<PlayerPostedLine> playerPostedLines(
  WorkspacePlayer player,
  MarketCatalog? catalog,
) {
  if (catalog == null) return const [];
  final lines = <PlayerPostedLine>[];
  for (final offer
      in catalog.index.offersByEntity[player.id] ?? const <MarketOffer>[]) {
    if (offer.definition.period != MarketPeriod.fullGame) continue;
    final quote = catalog.index
        .quotesFor(offer.id, source: offer.source)
        .firstOrNull;
    if (quote == null || quote.status != MarketQuoteStatus.active) continue;
    lines.add(PlayerPostedLine(offer, quote, revision: catalog.revision));
  }
  final preferred = switch (player.position) {
    'QB' => 'PASS_YARDS',
    'RB' || 'FB' => 'RUSH_YARDS',
    _ => 'RECEIVING_YARDS',
  };
  final species = [
    preferred,
    'RECEIVING_YARDS',
    'RECEPTIONS',
    'RUSH_YARDS',
    'PASS_YARDS',
    'ANYTIME_TD',
  ];
  int rank(String s) {
    final n = species.indexOf(s);
    return n < 0 ? species.length : n;
  }

  lines.sort((a, b) {
    var n = rank(a.definition.species).compareTo(rank(b.definition.species));
    if (n != 0) return n;
    n = (b.offer.mainLine ? 1 : 0).compareTo(a.offer.mainLine ? 1 : 0);
    if (n != 0) return n;
    n = (a.definition.comparator == MarketComparator.over ? 0 : 1).compareTo(
      b.definition.comparator == MarketComparator.over ? 0 : 1,
    );
    if (n != 0) return n;
    n = a.offer.source.compareTo(b.offer.source);
    return n != 0 ? n : a.definition.identity.compareTo(b.definition.identity);
  });
  return lines;
}
