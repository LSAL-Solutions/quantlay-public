import 'quantlay_config.dart';

import 'performance_trace_stub.dart'
    if (dart.library.js_interop) 'performance_trace_web.dart'
    as platform;

/// Opt-in audit spans. Only stage names, published identities, sizes and cache
/// states are emitted; normal builds compile this branch away.
const performanceTracingEnabled = QuantlayConfig.perf;

T traceSync<T>(
  String stage,
  T Function() run, {
  String identity = '',
  int bytes = 0,
  int rows = 0,
  String cache = '',
}) {
  if (!performanceTracingEnabled) return run();
  final watch = Stopwatch()..start();
  try {
    return run();
  } finally {
    platform.recordPerformance(
      stage,
      watch.elapsedMicroseconds / 1000,
      identity: identity,
      bytes: bytes,
      rows: rows,
      cache: cache,
    );
  }
}

Future<T> traceAsync<T>(
  String stage,
  Future<T> Function() run, {
  String identity = '',
  int bytes = 0,
  int rows = 0,
  String cache = '',
}) async {
  if (!performanceTracingEnabled) return run();
  final watch = Stopwatch()..start();
  try {
    return await run();
  } finally {
    platform.recordPerformance(
      stage,
      watch.elapsedMicroseconds / 1000,
      identity: identity,
      bytes: bytes,
      rows: rows,
      cache: cache,
    );
  }
}

void traceMeasured(String stage, double milliseconds, {String identity = ''}) {
  if (!performanceTracingEnabled) return;
  platform.recordPerformance(
    stage,
    milliseconds,
    identity: identity,
    bytes: 0,
    rows: 0,
    cache: '',
  );
}
