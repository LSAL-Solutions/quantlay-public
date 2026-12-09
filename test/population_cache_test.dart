import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_repository.dart';
import 'package:quantlay/features/markets/market_population.dart';

import 'support/explorer_fixture.dart';

class CountingAssets extends ExplorerTestAssets {
  final reads = <String, int>{};
  @override
  Future<ByteData> load(String key) {
    reads.update(key, (n) => n + 1, ifAbsent: () => 1);
    return super.load(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('panels share dense populations, deduplicate work and evict only old cache references', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final assets = CountingAssets();
    final explorer = ExplorerRepository(assets: assets);
    final panels = [
      MarketPopulationRepository(assets: assets),
      MarketPopulationRepository(assets: assets),
    ];
    final members = await explorer.catalog();
    final games = await Future.wait(
      members.take(3).map((m) => explorer.load(m.gameId)),
    );
    final same = await Future.wait(panels.map((p) => p.load(games[0])));
    expect(identical(same[0], same[1]), true);
    final key = 'assets/markets/${games[0].member.gameId}.json';
    expect(assets.reads[key], 1);
    await panels[0].load(games[1]);
    expect(identical(await panels[1].load(games[0]), same[0]), true);
    await panels[1].load(
      games[2],
    ); // the second game, not the current one, leaves the LRU
    expect(identical(await panels[1].load(games[0]), same[0]), true);
    await panels[0].load(games[1]);
    expect(assets.reads['assets/markets/${games[1].member.gameId}.json'], 2);
    // Cache eviction never mutates data already owned by a retained page.
    expect(same[0].paths.length, games[0].populationCount);
    final otherSource = MarketPopulationRepository(assets: CountingAssets());
    expect(identical(await otherSource.load(games[0]), same[0]), false);
  });
}
