import 'dart:convert';
import 'quantlay_config.dart';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'frame_readout_stub.dart'
    if (dart.library.js_interop) 'frame_readout_web.dart'
    as platform;

/// Frame timings read on the device itself. Compiled in with
/// `--dart-define=QUANTLAY_FRAME_READOUT=true` and shown only with `?perf=1`
/// in the address; without both, nothing is registered or drawn.
const frameReadoutEnabled = QuantlayConfig.frameReadout;

class FrameReadoutHost extends StatelessWidget {
  const FrameReadoutHost({super.key, required this.child});
  final Widget child;
  static bool get requested =>
      frameReadoutEnabled && Uri.base.queryParameters['perf'] == '1';
  @override
  Widget build(BuildContext context) => !requested
      ? child
      : Stack(
          children: [
            child,
            const Positioned(
              left: 8,
              right: 8,
              bottom: 8,
              child: FrameReadout(),
            ),
          ],
        );
}

class FrameReadout extends StatefulWidget {
  const FrameReadout({super.key});
  @override
  State<FrameReadout> createState() => _FrameReadoutState();
}

class _FrameReadoutState extends State<FrameReadout> {
  final builds = <double>[], raster = <double>[], span = <double>[];
  bool recording = false;
  DateTime? started;
  Duration recorded = Duration.zero;
  String? copied;

  void timings(List<FrameTiming> frames) {
    if (!recording) return;
    for (final f in frames) {
      builds.add(f.buildDuration.inMicroseconds / 1000);
      raster.add(f.rasterDuration.inMicroseconds / 1000);
      span.add(f.totalSpan.inMicroseconds / 1000);
    }
    if (mounted) setState(() {});
  }

  void start() {
    builds.clear();
    raster.clear();
    span.clear();
    recorded = Duration.zero;
    started = DateTime.now();
    copied = null;
    SchedulerBinding.instance.addTimingsCallback(timings);
    setState(() => recording = true);
  }

  void stop() {
    SchedulerBinding.instance.removeTimingsCallback(timings);
    recorded = DateTime.now().difference(started ?? DateTime.now());
    setState(() => recording = false);
  }

  @override
  void dispose() {
    if (recording) SchedulerBinding.instance.removeTimingsCallback(timings);
    super.dispose();
  }

  static Map<String, double> stats(List<double> values) {
    if (values.isEmpty) return const {'p50': 0, 'p95': 0, 'max': 0};
    final sorted = [...values]..sort();
    double at(double q) => sorted[((sorted.length - 1) * q).round()];
    return {'p50': at(.5), 'p95': at(.95), 'max': sorted.last};
  }

  Map<String, Object> summary() {
    final seconds = recording
        ? DateTime.now().difference(started!).inMilliseconds / 1000
        : recorded.inMilliseconds / 1000;
    int over(double ms) => span.where((v) => v > ms).length;
    return {
      'url':
          Uri.base.path + (Uri.base.hasFragment ? '#${Uri.base.fragment}' : ''),
      'frames': span.length,
      'seconds': seconds,
      'fps': seconds == 0 ? 0 : span.length / seconds,
      'build': stats(builds),
      'raster': stats(raster),
      'span': stats(span),
      'over16': over(16.7),
      'over33': over(33),
      'over100': over(100),
      'firstFrameMs': platform.timeToFirstFrameMs(),
      'devicePixelRatio': MediaQuery.devicePixelRatioOf(context),
      'viewport': [
        MediaQuery.sizeOf(context).width,
        MediaQuery.sizeOf(context).height,
      ],
    };
  }

  Future<void> copy() async {
    final text = const JsonEncoder.withIndent('  ').convert(summary());
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) setState(() => copied = '${span.length} frames copied');
  }

  @override
  Widget build(BuildContext context) {
    final b = stats(builds), r = stats(raster), s = stats(span);
    String ms(double v) => v.toStringAsFixed(1);
    final line = span.isEmpty
        ? 'No frames yet'
        : '${span.length} f · build p95 ${ms(b['p95']!)} · raster p95 ${ms(r['p95']!)} · '
              'span p95 ${ms(s['p95']!)} max ${ms(s['max']!)} · '
              '>33 ${span.where((v) => v > 33).length} · >100 ${span.where((v) => v > 100).length}';
    // The theme's caption role on its inverse surface: an instrument, but
    // still the site's type and colour.
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.inverseSurface.withValues(alpha: .86),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              copied ?? line,
              style: context.qlType.caption.copyWith(
                color: scheme.onInverseSurface,
              ),
              maxLines: 2,
            ),
            Row(
              children: [
                TextButton(
                  onPressed: recording ? stop : start,
                  child: Text(recording ? 'Stop' : 'Start'),
                ),
                TextButton(
                  onPressed: span.isEmpty ? null : copy,
                  child: const Text('Copy'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
