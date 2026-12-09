import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

import '../../theme.dart';
import 'kickoff_weather.dart';
import 'weather_surface_stub.dart' show WeatherFallback;
import '../../platform/boot_trail.dart';

@JS('quantlayWeather.mount')
external _Weather _mount(
  web.HTMLElement element,
  JSString state,
  JSFunction onError,
);

extension type _Weather(JSObject _) implements JSObject {
  external void update(JSString state);
  external void dispose();
}

class WeatherSurface extends StatefulWidget {
  const WeatherSurface({super.key, required this.reading, this.active = true});
  final KickoffWeather reading;
  final bool active;
  @override
  State<WeatherSurface> createState() => _WeatherSurfaceState();
}

class _WeatherSurfaceState extends State<WeatherSurface> {
  _Weather? handle;
  bool failed = false;

  /// A colour as CSS reads it.
  static String css(Color c) =>
      'rgba(${(c.r * 255).round()}, ${(c.g * 255).round()}, '
      '${(c.b * 255).round()}, ${c.a.toStringAsFixed(2)})';

  /// The film over the scene: the page's own surface at a little over a
  /// quarter, so the sky reads as material and the numbers stay the
  /// brightest thing on it. It is painted inside the scene's document, over
  /// the widget alone.
  static const matteAlpha = .28;

  String encode() {
    final r = widget.reading, c = context.qlScheme.onSurface;
    return jsonEncode({
      'typography': context.qlType.cssVariables(MediaQuery.textScalerOf(context)),
      'gameId': r.gameId,
      'forecastDigest': r.forecastDigest,
      'issuedAt': r.issuedAt.toIso8601String(),
      'validAt': r.validAt.toIso8601String(),
      'payload': {...r.payload, 'updatedAt': r.issuedAt.toIso8601String()},
      'ink': '#${c.toARGB32().toRadixString(16).substring(2)}',
      'radius': context.qlShapes.md,
      'matte': css(context.qlScheme.surface.withValues(alpha: matteAlpha)),
      'active': widget.active && TickerMode.valuesOf(context).enabled,
      'reducedMotion': MediaQuery.disableAnimationsOf(context),
    });
  }

  void fail(JSString _) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        handle?.dispose();
        handle = null;
        setState(() => failed = true);
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void didUpdateWidget(covariant WeatherSurface old) {
    super.didUpdateWidget(old);
    handle?.update(encode().toJS);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled) {
      handle?.dispose();
      handle = null;
    } else {
      handle?.update(encode().toJS);
    }
  }

  @override
  void dispose() {
    handle?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      failed ||
          MediaQuery.disableAnimationsOf(context) ||
          !TickerMode.valuesOf(context).enabled
      ? WeatherFallback(reading: widget.reading)
      : HtmlElementView.fromTagName(
          tagName: 'div',
          onElementCreated: (element) {
            if (!mounted) return;
            try {
              bootTrail('weather scene mount');
              handle = _mount(
                element as web.HTMLElement,
                encode().toJS,
                fail.toJS,
              );
              bootTrail('weather scene mounted');
            } catch (_) {
              fail('unavailable'.toJS);
            }
          },
        );
}
