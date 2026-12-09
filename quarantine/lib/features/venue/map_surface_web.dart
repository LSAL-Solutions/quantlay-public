import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show PlatformViewHitTestBehavior;
import 'package:web/web.dart' as web;

import '../../theme.dart';
import 'geo_map.dart';
import 'map_surface_stub.dart' show MapFallback;

@JS('quantlayVenueMap.mount')
external _Map _mount(
  web.HTMLElement element,
  JSString state,
  JSFunction onMarker,
  JSFunction onRoute,
  JSFunction onError,
);

extension type _Map(JSObject _) implements JSObject {
  external void update(JSString state);
  external void resize();
  external void dispose();
}

/// Leaflet, bundled locally, hosted in the Flutter web view. Falls back to the
/// graticule surface if the bundle is missing or fails to start.
class MapSurface extends StatefulWidget {
  const MapSurface({
    super.key,
    required this.state,
    required this.onMarker,
    required this.onRoute,
  });
  final GeoMapState state;
  final ValueChanged<String> onMarker, onRoute;
  @override
  State<MapSurface> createState() => _MapSurfaceState();
}

class _MapSurfaceState extends State<MapSurface> {
  _Map? handle;
  bool fallback = false;

  String encode() => jsonEncode({
    ...widget.state.toJson(),
    'typography': context.qlType.cssVariables(MediaQuery.textScalerOf(context)),
  });

  void fail(JSString message) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      handle?.dispose();
      handle = null;
      setState(() => fallback = true);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void created(Object element) {
    if (!mounted) return;
    // A recreated element mounts a new map: the old one is let go.
    handle?.dispose();
    handle = null;
    try {
      handle = _mount(
        element as web.HTMLElement,
        encode().toJS,
        ((JSString id) => widget.onMarker(id.toDart)).toJS,
        ((JSString id) => widget.onRoute(id.toDart)).toJS,
        fail.toJS,
      );
    } catch (_) {
      fail(''.toJS);
    }
  }

  @override
  void didUpdateWidget(covariant MapSurface old) {
    super.didUpdateWidget(old);
    handle?.update(encode().toJS);
    handle?.resize();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    handle?.update(encode().toJS);
  }

  @override
  void dispose() {
    handle?.dispose();
    handle = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => fallback
      ? MapFallback(
          state: widget.state,
          onMarker: widget.onMarker,
          onRoute: widget.onRoute,
        )
      : HtmlElementView.fromTagName(
          tagName: 'div',
          onElementCreated: created,
          hitTestBehavior: PlatformViewHitTestBehavior.opaque,
        );
}
