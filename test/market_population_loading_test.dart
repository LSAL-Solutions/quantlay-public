import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/markets/market_controller.dart';
import 'package:quantlay/features/markets/market_population.dart';

import 'support/explorer_fixture.dart';
import 'support/loading_population.dart';

class _DelayedPopulation extends MarketPopulationRepository {
  final requests = <Completer<MarketPopulation>>[];

  @override
  Future<MarketPopulation> load(ExplorerBundle bundle) {
    final request = Completer<MarketPopulation>();
    requests.add(request);
    return request.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExplorerBundle bundle;
  late MarketPopulation population;
  setUpAll(() async {
    bundle = await leadBundle();
    population = loadingPopulation(bundle);
  });

  test('concurrent callers wait for one population, then reuse it', () async {
    final repository = _DelayedPopulation();
    final market = MarketFilterController(
      repository: repository,
      backgroundCalculations: false,
    )..bind(bundle);
    addTearDown(market.dispose);
    final first = market.load();
    final second = market.load();
    expect(second, same(first));
    expect(repository.requests, hasLength(1));
    var completed = false;
    second.then((_) => completed = true);
    await Future<void>.delayed(Duration.zero);
    expect(completed, false);
    expect(market.loading, true);
    repository.requests.single.complete(population);
    await second;
    expect(completed, true);
    expect(market.population, same(population));
    expect(market.loading, false);
    await market.load();
    expect(repository.requests, hasLength(1));
  });

  test(
    'a superseded completion cannot clear or populate a newer load',
    () async {
      final repository = _DelayedPopulation();
      final market = MarketFilterController(
        repository: repository,
        backgroundCalculations: false,
      )..bind(bundle);
      addTearDown(market.dispose);
      final old = market.load();
      market.bind(null);
      market.bind(bundle);
      final current = market.load();
      repository.requests.first.complete(population);
      await old;
      expect(market.population, isNull);
      expect(market.loading, true);
      expect(market.load(), same(current));
      expect(repository.requests, hasLength(2));
      repository.requests.last.complete(population);
      await current;
      expect(market.population, same(population));
    },
  );

  test(
    'failed load settles all waiters and allows one explicit retry',
    () async {
      final repository = _DelayedPopulation();
      final market = MarketFilterController(
        repository: repository,
        backgroundCalculations: false,
      )..bind(bundle);
      addTearDown(market.dispose);
      final first = market.load(), second = market.load();
      repository.requests.single.completeError(StateError('offline'));
      await Future.wait([first, second]);
      expect(market.loading, false);
      expect(market.error, isNotNull);
      expect(market.population, isNull);
      final retry = market.load();
      expect(repository.requests, hasLength(2));
      repository.requests.last.complete(population);
      await retry;
      expect(market.error, isNull);
      expect(market.population, same(population));
    },
  );
}
