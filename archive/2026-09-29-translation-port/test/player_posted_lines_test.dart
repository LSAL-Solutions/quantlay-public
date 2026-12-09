import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/markets/market_controller.dart';
import 'package:quantlay/features/players/player_portrait_reading.dart';
import 'package:quantlay/features/players/player_market_dossier.dart';
import 'package:quantlay/features/players/player_posted_lines.dart';
import 'package:quantlay/features/workspace/workspace_data.dart';
import 'package:quantlay/features/published_week/partial_card_summary.dart';

import 'partial_card_summary_test.dart' as partial;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MarketCatalog catalog;
  final corum = WorkspacePlayer({
    'id': '00-0039738',
    'name': 'Blake Corum',
    'targets': 0,
    'priorTeams': <String>[],
    'position': 'RB',
  }, 'LA');
  setUp(() {
    catalog = MarketCatalog.fromJson(
      jsonDecode(
        File('test/fixtures/game_companions/la_den_odds.json')
            .readAsStringSync(),
      ) as Map<String, dynamic>,
    );
  });
  test(
    'saved book lines admit a player without changing the site text into odds',
    () {
      final read = PlayerPortraitReading.resolve(corum, null, catalog: catalog);
      expect(read.hasLine, true);
      expect(read.definition!.species, 'RUSH_YARDS');
      expect(read.posted!.offer.mainLine, true);
      expect(read.posted!.quote.status, MarketQuoteStatus.active);
      expect(read.chance, isNull);
      expect(read.perHundred, isNull);
      expect(read.result, isNull);
      expect(read.readout, '—');
      expect(read.lineLabel, isEmpty);
      expect(read.metadata, 'LA · RB');
      expect(read.sentence, '—');
      final row = PlayerDossierLine.fromPosted(read.posted!);
      expect(row.quantlay, isNull);
      expect(row.market, read.posted!.quote.impliedChance);
      expect(row.receipt, contains(catalog.revision));
      expect(row.receipt, contains(read.posted!.quote.id));
    },
  );
  test(
    'quotes bind to a partial game independently of the uniform sampler',
    () {
      final identity = PartialCardSummary.decode(
        partial.bytes(partial.fixture()),
        'd' * 64,
        '2026_03_LA_DEN',
      );
      final market = MarketFilterController()..bind(null, catalogFor: identity);
      addTearDown(market.dispose);
      market.acceptCatalog(catalog);
      expect(market.catalog, same(catalog));
      expect(market.bundle, isNull);
      expect(market.population, isNull);
      expect(market.canApply, false);
      market.bind(null);
      market.acceptCatalog(catalog);
      expect(market.catalog, isNull);
    },
  );
  test('unmatched and suspended player lines cannot acquire a price', () {
    final missing = WorkspacePlayer.fromSimulation('00-0000000', {
      'name': 'Not In This Game',
      'team': 'LA',
    });
    expect(playerPostedLines(missing, catalog), isEmpty);
    final raw = jsonDecode(
      File('test/fixtures/game_companions/la_den_odds.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    for (final q in raw['quotes'] as List) {
      q['status'] = 'suspended';
    }
    final read = PlayerPortraitReading.resolve(
      corum,
      null,
      catalog: MarketCatalog.fromJson(raw),
    );
    expect(read.posted, isNull);
    expect(read.hasLine, false);
    expect(read.chance, isNull);
  });
}
