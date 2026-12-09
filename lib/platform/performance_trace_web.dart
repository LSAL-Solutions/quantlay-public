import 'dart:js_interop';

import 'package:web/web.dart' as web;

void recordPerformance(
  String stage,
  double duration, {
  required String identity,
  required int bytes,
  required int rows,
  required String cache,
}) {
  final performance = web.window.performance;
  final end = performance.now();
  // Keep audit sessions bounded without touching other applications' entries.
  final name = 'quantlay:$stage';
  if (performance.getEntriesByName(name).length >= 512) {
    performance.clearMeasures(name);
  }
  performance.measure(
    name,
    web.PerformanceMeasureOptions(
      start: (end - duration).toJS,
      end: end.toJS,
      detail: {
        'identity': identity,
        'bytes': bytes,
        'rows': rows,
        'cache': cache,
      }.jsify(),
    ),
  );
}
