import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/game_companions/game_companion_repository.dart';
import 'package:quantlay/features/homepage/home_analysis.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/players/player_directory_data.dart';
import 'package:quantlay/features/players/player_controller.dart';
import 'package:quantlay/features/workspace/workspace_data.dart';

import 'partial_card_delivery_test.dart' show PartialDeliveryFixture;
import 'game_companion_loader_test.dart' show NoPopulationAssets;
import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('all 33 quoted players join the sheet; the page roster stays capped independently', () async {
    final c = ExplorerController(repository: testExplorerRepository());
    addTearDown(c.dispose);
    final delivery = PartialDeliveryFixture();
    c.registerDeliveries({
      '2026_03_LA_DEN': delivery.entry('ready', 2),
    }, delivery.read);
    await c.load('2026_03_LA_DEN');
    final raw = jsonDecode(
      File('test/fixtures/game_companions/la_den_all_player_lines.json')
          .readAsStringSync(),
    ) as Map<String, dynamic>;
    c.market.acceptCatalog(MarketCatalog.fromJson(raw));
    final fixture = jsonDecode(
      File('test/fixtures/game_companions/la_den.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final files = <String, Uint8List>{};
    Map<String, dynamic> seal(Object value) {
      final bytes = Uint8List.fromList(utf8.encode(jsonEncode(value)));
      final digest = sha256.convert(bytes).toString(),
          path = 'current_week/companions/data/${sha256.convert(bytes)}.json';
      files[path] = bytes;
      return {'path': path, 'sha256': digest, 'bytes': bytes.length};
    }

    final manifest = fixture['manifest'] as Map<String, dynamic>;
    final context = fixture['context'] as Map<String, dynamic>;
    // Bind the fixture's historical context to this test's identical source read.
    final destination = manifest['games']['2026_03_LA_DEN'];
    destination['forecastDigest'] = c.partialSummary!.digest;
    context['forecastDigest'] = c.partialSummary!.digest;
    destination['context'] = seal(context);
    destination['players'] = {};
    files['current_week/companions/binding.json'] = Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'object': 'QuantlayGameCompanionBindingV1',
          'weekDigest': 'a' * 64,
          'manifest': seal(manifest),
        }),
      ),
    );
    final assets = NoPopulationAssets();
    final repo = GameCompanionRepository(read: (p) async => files[p]!);
    final facts = (await WorkspaceFacts.load(
      HomepageRepository(assets: assets, companions: repo),
      c.partialSummary!,
    ))!;
    final page = playerDirectory(facts, c);
    final sheet = playerLines(facts, c);
    expect(page.length, 15);
    expect(sheet.length, 33);
    expect(sheet.map((r) => r.player.id).toSet().length, 33);
    expect(sheet.every((r) => r.hasLine && r.hasPrice), true);
    expect(sheet.every((r) => r.reading.chance == null), true);
    expect(sheet.every((r) => r.reading.lineLabel.isEmpty), true);
    expect(sheet.every((r) => r.reading.readout == '—'), true);
    expect(sheet.every((r) => r.reading.sentence == '—'), true);
    expect(
      sheet.map((r) => r.player.name),
      containsAll(['Bo Nix', 'Matthew Stafford', 'Wil Lutz', 'Harrison Mevis']),
    );
    final groups = playerSheet(facts, c, entries: sheet);
    expect(groups.map((g) => g.team.code), ['LA', 'DEN']);
    expect(
      groups.expand((g) => g.positions).expand((p) => p.entries).length,
      33,
    );
    final search = playerSheet(facts, c, query: 'Bo Nix');
    expect(search.single.team.code, 'DEN');
    expect(search.single.positions.single.position, 'QB');
    final qb = search.single.positions.single.entries.single.player;
    final detail = PlayerAnalysisController(
      facts: facts,
      player: qb,
      assets: assets,
      populationFuture: null,
      marketFeed: c.market,
    );
    addTearDown(detail.dispose);
    expect(detail.dossierLines, isNotEmpty);
    expect(detail.dossierLines.every((r) => r.quantlay == null), true);
    expect(c.market.population, isNull);
    expect(assets.reads, isEmpty);
    c.market.catalogUnavailable();
    expect(playerLines(facts, c), isEmpty);
    expect(playerDirectory(facts, c).length, 15);
  });
  test('catalog rejects a player from another matchup', () {
    final raw = jsonDecode(
      File('test/fixtures/game_companions/la_den_all_player_lines.json')
          .readAsStringSync(),
    ) as Map<String, dynamic>;
    raw['playerIdentities']['00-0039732']['team'] = 'KC';
    expect(() => MarketCatalog.fromJson(raw), throwsFormatException);
  });
}
