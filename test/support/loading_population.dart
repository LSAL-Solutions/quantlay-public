import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/markets/market_population.dart';

/// Deterministic in-memory rows for loading tests. These are test inputs,
/// not a reconstruction or evaluation of the saved forecast population.
MarketPopulation loadingPopulation(ExplorerBundle bundle) => MarketPopulation(
  bundle: bundle,
  paths: [
    for (var i = 0; i < bundle.populationCount; i++)
      ExplorerPath(
        i,
        bundle.paths.first.margin,
        bundle.paths.first.total,
        false,
      ),
  ],
  measures: const {},
  sourceSha256: 'loading-test-fixture',
);
