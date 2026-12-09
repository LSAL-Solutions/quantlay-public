import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/calculations/forecast_calculator.dart';
import 'package:quantlay/platform/frame_readout.dart';
import 'package:quantlay/platform/performance_trace.dart';
import 'package:quantlay/platform/quantlay_config.dart';
import 'package:quantlay/theme/tactile_raster_cache.dart';

void main() {
  test('a build with no defines reads the defaults every script relies on', () {
    expect(QuantlayConfig.cacheMaterials, true);
    expect(QuantlayConfig.perf, false);
    expect(QuantlayConfig.frameReadout, false);
    expect(QuantlayConfig.devReloadPort, 0);
    expect(QuantlayConfig.backgroundCalculations, kIsWeb || !kDebugMode);
  });

  test(
    'the named constants the app reads forward to the one configuration',
    () {
      expect(
        backgroundCalculationsEnabled,
        QuantlayConfig.backgroundCalculations,
      );
      expect(performanceTracingEnabled, QuantlayConfig.perf);
      expect(frameReadoutEnabled, QuantlayConfig.frameReadout);
      expect(TactileRasterCache.enabled, QuantlayConfig.cacheMaterials);
    },
  );
}
