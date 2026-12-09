import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/homepage/home_analysis.dart';
import 'package:quantlay/features/homepage/players_in_view.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/markets/market_population.dart';
import 'package:quantlay/features/workspace/workspace_data.dart';

import 'support/explorer_fixture.dart';

MarketDefinition selection(
  String species,
  String entity, {
  double? line,
  required String gameId,
}) => MarketDefinition(
  gameId: gameId,
  family: species == 'ANYTIME_TD'
      ? MarketFamily.touchdown
      : MarketFamily.player,
  period: MarketPeriod.fullGame,
  entity: entity,
  subject: entity,
  species: species,
  comparator: species == 'ANYTIME_TD'
      ? MarketComparator.atLeast
      : MarketComparator.over,
  line: line,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExplorerBundle bundle;
  late MarketPopulation population;
  setUpAll(() async {
    bundle = await leadBundle();
    population = await MarketPopulationRepository().load(bundle);
  });

  /// The share of paths on which [test] holds for a player's measure.
  double share(String species, String id, bool Function(int) test) {
    final values = population.measures['$species:$id']!.values;
    var known = 0, hit = 0;
    for (final v in values) {
      if (v == null) continue;
      known++;
      if (test(v)) hit++;
    }
    return hit / known;
  }

  double mean(String id) {
    final values = population.measures['RECEIVING_YARDS:$id']!.values
        .whereType<int>()
        .toList();
    return values.fold(0, (a, b) => a + b) / values.length;
  }

  double? referencedLine(String id) {
    for (final r in population.references) {
      if (r['entity'] == id &&
          r['species'] == 'RECEIVING_YARDS' &&
          r['side'] == 'Over' &&
          r['line'] is num) {
        return (r['line'] as num).toDouble();
      }
    }
    return null;
  }

  String pct(double v) => '${(v * 100).round()}% sim';

  test('nothing loaded, nothing shown', () {
    expect(PlayersInView.resolve(bundle: bundle), isNull);
  });

  test('without a selection the simulation ranks and speaks for itself', () {
    final view = PlayersInView.resolve(bundle: bundle, population: population)!;
    expect(view.sample, isFalse);
    expect(view.species, isNull);
    expect(view.basis, contains('saved outcomes'));
    for (final (home, side) in [(true, view.home), (false, view.away)]) {
      final code = home ? bundle.homeCode : bundle.awayCode;
      expect(side, isNotEmpty);
      expect(side.length, lessThanOrEqualTo(PlayersInView.perTeam));
      expect(side.first.featured, isTrue);
      expect(side.skip(1).every((p) => !p.featured), isTrue);
      for (final p in side) {
        expect(p.teamCode, code);
        expect(population.identities[p.id]['team'], code);
        expect(p.stat.price, isNull, reason: 'no verified quote in the sample');
        expect(p.stat.sample, isFalse);
      }
      // Ranked by the simulation's own reading of receiving yards.
      for (var i = 1; i < side.length; i++) {
        expect(mean(side[i - 1].id), greaterThanOrEqualTo(mean(side[i].id)));
      }
      // Every figure is the measure it claims to be.
      for (final p in side) {
        switch (p.stat.kind) {
          case PlayerStatKind.line:
            if (p.stat.label == 'Rec yds') {
              expect(p.stat.value, '${mean(p.id).round()} sim');
            } else {
              final line = referencedLine(p.id)!;
              expect(p.stat.label, startsWith('O '));
              expect(
                p.stat.value,
                pct(share('RECEIVING_YARDS', p.id, (v) => v > line)),
              );
            }
          case PlayerStatKind.touchdown:
            expect(p.stat.value, pct(share('ANYTIME_TD', p.id, (v) => v > 0)));
          case PlayerStatKind.involvement:
            fail('no recorded workload without facts');
        }
      }
    }
  });

  test('a selected receiving line features its player and its species', () {
    final away = PlayersInView.resolve(
      bundle: bundle,
      population: population,
    )!.away;
    final target = away.last; // not the natural lead
    final view = PlayersInView.resolve(
      bundle: bundle,
      population: population,
      selected: selection(
        'RECEIVING_YARDS',
        target.id,
        line: 20.5,
        gameId: bundle.member.gameId,
      ),
    )!;
    expect(view.species, 'RECEIVING_YARDS');
    expect(view.away.first.id, target.id);
    expect(view.away.first.featured, isTrue);
    expect(view.away.first.stat.label, 'O 20.5');
    expect(
      view.away.first.stat.value,
      pct(share('RECEIVING_YARDS', target.id, (v) => v > 20.5)),
    );
    expect(
      view.away.first.stat.price,
      isNull,
      reason: 'a typed line has no book',
    );
    // The other team speaks the same species where it has a line to speak.
    final homeLined = view.home.where((p) => referencedLine(p.id) != null);
    for (final p in homeLined) {
      expect(p.stat.kind, PlayerStatKind.line);
      expect(
        p.stat.label,
        'O ${referencedLine(p.id)! % 1 == 0 ? referencedLine(p.id)!.round() : referencedLine(p.id)}',
      );
    }
  });

  test('a selected touchdown market turns the strip to touchdown chances', () {
    final home = PlayersInView.resolve(
      bundle: bundle,
      population: population,
    )!.home;
    final target = home.last;
    final view = PlayersInView.resolve(
      bundle: bundle,
      population: population,
      selected: selection(
        'ANYTIME_TD',
        target.id,
        gameId: bundle.member.gameId,
      ),
    )!;
    expect(view.home.first.id, target.id);
    for (final p in [...view.home, ...view.away]) {
      expect(p.stat.kind, PlayerStatKind.touchdown, reason: p.name);
      expect(p.stat.value, pct(share('ANYTIME_TD', p.id, (v) => v > 0)));
    }
  });

  test('the recorded workload ranks by targets and brings portraits', () async {
    final facts = await WorkspaceFacts.load(HomepageRepository(), bundle);
    expect(facts, isNotNull, reason: 'the lead game has a saved context');
    final view = PlayersInView.resolve(
      bundle: bundle,
      population: population,
      facts: facts,
    )!;
    expect(view.basis, contains('recorded 2025 sample'));
    final all = [...view.away, ...view.home];
    expect(all.any((p) => p.portrait != null), isTrue);
    for (final p in all.where((p) => p.portrait != null)) {
      expect(p.portrait, matches(r'^assets/homepage/players/[0-9-]+\.png$'));
    }
    // Supporting players speak their involvement; the featured one the
    // simulation's own reading.
    for (final side in [view.away, view.home]) {
      for (final p in side.skip(1)) {
        expect(p.stat.kind, PlayerStatKind.involvement, reason: p.name);
        expect(p.stat.value, endsWith('· 2025'));
      }
      expect(side.first.stat.kind, isNot(PlayerStatKind.involvement));
    }
  });

  test('prices are formatted apart, never folded into a chance', () {
    expect(PlayersInView.formatPrice(-115), '−115');
    expect(PlayersInView.formatPrice(150), '+150');
    expect(PlayersInView.formatPrice({'american': -110}), '−110');
    expect(PlayersInView.formatPrice(null), isNull);
    expect(PlayersInView.formatPrice('n/a'), isNull);
  });

  test('the fixture says sample on every line', () {
    final view = PlayersInView.fixture('DEN', 'KC');
    expect(view.sample, isTrue);
    expect(view.basis, contains('Sample'));
    for (final p in [...view.away, ...view.home]) {
      expect(p.stat.sample, isTrue);
      expect(p.spoken, contains('sample value'));
    }
    expect(view.away.length, PlayersInView.perTeam);
    expect(view.home.first.featured, isTrue);
    expect(view.home[1].featured, isFalse);
  });
}
