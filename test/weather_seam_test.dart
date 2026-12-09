import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/venue/weather_seam.dart';

void main() {
  double yAt(WeatherSeam seam, double x) {
    final metric = seam.edge(const Size(1440, 120)).computeMetrics().single;
    var a = 0.0, b = metric.length;
    for (var i = 0; i < 40; i++) {
      final middle = (a + b) / 2;
      if (metric.getTangentForOffset(middle)!.position.dx < x) {
        a = middle;
      } else {
        b = middle;
      }
    }
    return metric.getTangentForOffset((a + b) / 2)!.position.dy;
  }

  test('building wind dips later, clearing weather reverses the same edge', () {
    final building = WeatherSeam(
      viewportWidth: 1440,
      stages: const [(.3, .02), (.4, .5), (.3, 1)],
    );
    final clearing = WeatherSeam(
      viewportWidth: 1440,
      stages: const [(.3, 1), (.4, .5), (.3, .02)],
    );
    expect(yAt(building, 0), lessThan(yAt(building, 1440)));
    expect(yAt(building, 1440), closeTo(120, .01));
    expect(building.troughDepth, 16);
    for (var x = 0.0; x <= 1440; x += 10) {
      expect(yAt(building, x), inInclusiveRange(104, 120.001));
      expect(yAt(building, x), closeTo(yAt(clearing, 1440 - x), .002));
    }
    expect(building.boundaries, [0, .3, .7, 1]);
    // The transition midpoint is exactly the real forecast-time boundary.
    expect(yAt(building, 1440 * .3), closeTo(104 + (.02 + .5) / 2 * 16, .01));
    expect(yAt(building, 1440 * .7), closeTo(104 + (.5 + 1) / 2 * 16, .01));
  });

  test('amplitude responds to viewport and domes and phones stay straight', () {
    for (final (width, depth) in [
      (390.0, 0.0),
      (479.0, 0.0),
      (480.0, 6.0),
      (899.0, 6.0),
      (1440.0, 16.0),
      (2400.0, 16.0),
    ]) {
      final seam = WeatherSeam(
        viewportWidth: width,
        stages: const [(.5, 0), (.5, 1)],
      );
      expect(seam.troughDepth, depth);
      expect(yAt(seam, 1440) - yAt(seam, 0), closeTo(depth, .002));
    }
    final dome = WeatherSeam(
      viewportWidth: 1440,
      indoor: true,
      stages: const [(.5, 0), (.5, 1)],
    );
    expect(yAt(dome, 0), 120);
    expect(yAt(dome, 1440), 120);
    final calm = WeatherSeam(viewportWidth: 1440, stages: const [(1, .02)]);
    expect(calm.troughDepth, lessThan(.5));
    expect(yAt(calm, 0), yAt(calm, 1440));
  });
}
