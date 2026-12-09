import 'conditional_market_readings.dart';
import 'game_market_rows.dart';
import 'market_population.dart';
import 'market_result.dart';

/// Lets go of everything derived from the populations the page holds: the
/// ladders, the conditional readings and the evaluated results. Each is
/// built again on the next ask, so a page leaving view on a phone, where
/// the browser reclaims a large page in the background, keeps only the
/// population itself.
void releaseDerivedMarketMemory() {
  for (final p in MarketPopulationRepository.retained) {
    forgetLadders(p);
    ConditionalMarketReadings.forget(p);
    MarketResult.forget(p);
  }
}
