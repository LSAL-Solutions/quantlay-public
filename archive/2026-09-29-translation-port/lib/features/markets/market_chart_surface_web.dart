import '../../layout/visible_chart.dart';
import '../../platform/renderer_scripts.dart';

import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show PlatformViewHitTestBehavior;
import 'package:web/web.dart' as web;

import 'market_chart_spec.dart';

@JS('quantlayMarkets.mount')
external _Chart _mount(web.HTMLElement element);

extension type _Chart(JSObject _) implements JSObject {
  external void update(JSString spec);
  external void dispose();
}

class MarketChartSurface extends StatelessWidget {
  const MarketChartSurface({super.key, required this.spec});
  final MarketChartSpec spec;
  @override
  Widget build(BuildContext context) =>
      VisibleChart(builder: (_) => _VisibleMarketChart(spec: spec));
}

class _VisibleMarketChart extends StatefulWidget {
  const _VisibleMarketChart({required this.spec});
  final MarketChartSpec spec;
  @override
  State<_VisibleMarketChart> createState() => _MarketChartSurfaceState();
}

class _MarketChartSurfaceState extends State<_VisibleMarketChart> {
  _Chart? chart;
  bool failed = false;

  /// The chart bundle is fetched the first time a chart appears; until it
  /// has run the chart's box stands empty, and a bundle that cannot load
  /// leaves the chart to its Dart drawing.
  bool ready = RendererScripts.loaded(RendererScript.markets);
  @override
  void initState() {
    super.initState();
    if (!ready) {
      RendererScripts.ensure(RendererScript.markets).then(
        (_) {
          if (mounted) setState(() => ready = true);
        },
        onError: (Object _) {
          if (mounted) setState(() => failed = true);
        },
      );
    }
  }

  @override
  void didUpdateWidget(covariant _VisibleMarketChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    chart?.update(widget.spec.json().toJS);
  }

  @override
  void dispose() {
    chart?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => failed
      ? MarketChartFallback(spec: widget.spec)
      : !ready
      ? const SizedBox.expand()
      : HtmlElementView.fromTagName(
          tagName: 'div',
          hitTestBehavior: PlatformViewHitTestBehavior.transparent,
          onElementCreated: (element) {
            if (!mounted) return;
            // A recreated element mounts a new chart: the old one is let go.
            chart?.dispose();
            chart = null;
            try {
              chart = _mount(element as web.HTMLElement);
              chart!.update(widget.spec.json().toJS);
            } catch (_) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) setState(() => failed = true);
              });
            }
          },
        );
}
