import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/markets/market_contract.dart';

// The fixture pair is one slice of a pulled catalog (every species, all its
// books) in the full form and in the compact form the feed's own encoder
// wrote (compactCatalog in scripts/feed_server.mjs).
Map<String, dynamic> fixture(String name) =>
    jsonDecode(File('test/fixtures/$name').readAsStringSync())
        as Map<String, dynamic>;

void main() {
  test('the compact catalog reads to the full one, offer by offer and quote by quote', () {
    final full = MarketCatalog.fromJson(fixture('market_catalog_full.json'));
    final compact = MarketCatalog.fromFeedJson(
      fixture('market_catalog_compact.json'),
    );
    expect(compact.gameId, full.gameId);
    expect(compact.revision, full.revision);
    expect(compact.asOf, full.asOf);
    expect(compact.offers, hasLength(full.offers.length));
    expect(compact.quotes, hasLength(full.quotes.length));
    for (var i = 0; i < full.offers.length; i++) {
      final a = full.offers[i], b = compact.offers[i];
      expect(
        [b.id, b.source, b.mainLine, b.definition.toJson()],
        [a.id, a.source, a.mainLine, a.definition.toJson()],
      );
      expect(b.definition.identity, a.definition.identity);
    }
    for (var i = 0; i < full.quotes.length; i++) {
      final a = full.quotes[i], b = compact.quotes[i];
      expect(
        [b.id, b.offerId, b.source, b.american, b.quotedAt, b.status],
        [a.id, a.offerId, a.source, a.american, a.quotedAt, a.status],
      );
    }
    expect(
      compact.playerIdentities.map((k, v) => MapEntry(k, [v.name, v.team, v.position])),
      full.playerIdentities.map((k, v) => MapEntry(k, [v.name, v.team, v.position])),
    );
    expect(compact.mainLines, full.mainLines);
    // Books offering one definition share one object in the compact form.
    expect(
      (Set<MarketDefinition>.identity()
            ..addAll(compact.offers.map((o) => o.definition)))
          .length,
      full.offers.map((o) => jsonEncode(o.definition.toJson())).toSet().length,
    );
  });

  test('a feed from before the compact form still reads, and a stranger form refuses', () {
    final full = fixture('market_catalog_full.json');
    expect(MarketCatalog.fromFeedJson(full).offers, isNotEmpty);
    expect(
      () => MarketCatalog.fromCompactJson(full),
      throwsA(isA<FormatException>()),
    );
  });
}
