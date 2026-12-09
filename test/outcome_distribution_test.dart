import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/score_distribution.dart';

import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final f in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(f.$1)..addFont(rootBundle.load(f.$2))).load();
    }
  });

  test('ties, exact results, and empty populations do not invent ranges', () {
    final tied = ScoreDistribution(const [OutcomeMass(0, 8192)]);
    expect(tied.coreLow, 0);
    expect(tied.coreHigh, 0);
    expect(tied.coreCount, 8192);
    expect(tied.tailCount, 0);
    final empty = ScoreDistribution(const []);
    expect(empty.percentile(.5), isNull);
    expect(empty.coreCount, 0);
    expect(empty.tailCount, 0);
    expect(
      () => populationPercentile(const [OutcomeMass(0, 0)], .5),
      throwsArgumentError,
    );
  });

  test(
    'shared scale contains the central ranges of the actual saved week',
    () async {
      final repo = testExplorerRepository();
      final b = await repo.load(leadGameId);
      final domains = await repo.coreDomainsForWeek(b);
      final members = (await repo.catalog()).where(
        (m) => m.week == b.week && m.season == b.season,
      );
      final games = await Future.wait(members.map((m) => repo.load(m.gameId)));
      expect(games.length, greaterThan(1));
      for (final metric in ExplorerMetric.values) {
        final lows = <int>[], highs = <int>[];
        for (final game in games) {
          final scores = [
            for (final bin in game.distributions[metric]!)
              for (var i = 0; i < bin.count; i++) bin.value,
          ]..sort();
          lows.add(scores[(scores.length * .05).ceil() - 1]);
          highs.add(scores[(scores.length * .95).ceil() - 1]);
        }
        lows.sort();
        highs.sort();
        expect(domains[metric], (lows.first, highs.last));
      }
      expect(await repo.coreDomainsForWeek(games.last), same(domains));
    },
  );
}
