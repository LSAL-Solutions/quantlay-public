import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme.dart';
import 'map_surface.dart';

/// A marker's icon: a coloured dot, a short glyph, or an image.
sealed class GeoMapIcon {
  const GeoMapIcon();
}

class GeoMapDot extends GeoMapIcon {
  const GeoMapDot({this.color, this.border});
  final Color? color, border;
}

class GeoMapGlyph extends GeoMapIcon {
  const GeoMapGlyph(this.text, {this.size = 12, this.background});
  final String text;
  final double size;
  final Color? background;
}

class GeoMapImage extends GeoMapIcon {
  const GeoMapImage(this.url, {this.size = 24});
  final String url;
  final double size;
}

@immutable
class GeoMapMarker {
  const GeoMapMarker({
    required this.id,
    required this.lat,
    required this.lng,
    required this.label,
    this.description,
    this.tooltip = true,
    this.icon = const GeoMapDot(),
  });
  final String id;
  final double lat, lng;
  final String label;
  final String? description;
  final bool tooltip;
  final GeoMapIcon icon;
}

@immutable
class GeoMapRoute {
  const GeoMapRoute({
    required this.id,
    required this.points,
    this.label,
    this.description,
    this.color,
    this.weight = 2,
    this.opacity = 1,
    this.dashArray,
  }) : assert(points.length >= 2, 'a route needs at least two points');
  final String id;

  /// Latitude and longitude pairs, at least two.
  final List<(double, double)> points;
  final String? label, description;
  final Color? color;

  /// 1 to 12.
  final double weight, opacity;

  /// Dash on and off lengths, or null for a solid line.
  final List<double>? dashArray;
}

/// How the map frames its content: fit the markers, or hold a centre and a
/// span.
@immutable
class GeoMapViewport {
  const GeoMapViewport.fitBounds({this.padding = 1.6})
    : center = null,
      spanDegrees = null;
  const GeoMapViewport.center(double lat, double lng, this.spanDegrees)
    : center = (lat, lng),
      padding = 1;
  final (double, double)? center;
  final double? spanDegrees;

  /// Multiplies the fitted span so markers are not on the edge.
  final double padding;
}

/// The geo-map template: markers, routes, a viewport, and an optional zoom
/// control, announced as a named region.
///
/// There is no basemap here. No tile source is connected, so the frame draws
/// a graticule from the viewport's own degrees and places every marker by an
/// equirectangular projection. That is honest about what it shows: positions
/// and the line between them, not terrain. A tile layer can sit behind this
/// without changing the marker or route contracts.
/// Everything a surface needs to draw one map: the template's markers,
/// routes and viewport, plus the theme colours to draw them in.
@immutable
class GeoMapState {
  const GeoMapState({
    required this.id,
    required this.markers,
    required this.routes,
    required this.viewport,
    required this.showZoomControl,
    required this.dark,
    required this.palette,
    this.tileUrl,
  });
  final String id;
  final List<GeoMapMarker> markers;
  final List<GeoMapRoute> routes;
  final GeoMapViewport viewport;
  final bool showZoomControl, dark;

  /// Surface, on-surface, outline and route colours, as CSS strings for the
  /// web surface and as Flutter colours for the fallback.
  final Map<String, Color> palette;

  /// The basemap tiles. The default is CARTO's themed basemap, which shows a
  /// watermark until an API key is added; pass a keyed or alternative URL
  /// here for production.
  final String? tileUrl;

  /// The degrees this map covers: the viewport's own, or the markers' bounds.
  ({double lat, double lng, double spanLat, double spanLng}) frame() {
    final points = [
      for (final marker in markers) (marker.lat, marker.lng),
      for (final route in routes) ...route.points,
    ];
    if (viewport.center case final (double, double) centre) {
      final span = viewport.spanDegrees ?? 8;
      return (lat: centre.$1, lng: centre.$2, spanLat: span, spanLng: span);
    }
    if (points.isEmpty) {
      return (lat: 39.5, lng: -98.35, spanLat: 30, spanLng: 60);
    }
    final lats = points.map((p) => p.$1), lngs = points.map((p) => p.$2);
    final minLat = lats.reduce(math.min), maxLat = lats.reduce(math.max);
    final minLng = lngs.reduce(math.min), maxLng = lngs.reduce(math.max);
    return (
      lat: (minLat + maxLat) / 2,
      lng: (minLng + maxLng) / 2,
      spanLat: math.max(2, maxLat - minLat) * viewport.padding,
      spanLng: math.max(4, maxLng - minLng) * viewport.padding,
    );
  }

  static String _css(Color color) =>
      'rgba(${(color.r * 255).round()},${(color.g * 255).round()},'
      '${(color.b * 255).round()},${color.a.toStringAsFixed(3)})';

  /// The state the JavaScript surface consumes.
  Map<String, dynamic> toJson() => {
    'id': id,
    'dark': dark,
    if (tileUrl != null) 'tileUrl': tileUrl,
    'showZoomControl': showZoomControl,
    'palette': {
      for (final entry in palette.entries) entry.key: _css(entry.value),
    },
    'viewport': viewport.center == null
        ? {'padding': (viewport.padding - 1).clamp(.05, 1)}
        : {
            'center': [viewport.center!.$1, viewport.center!.$2],
            'zoom': 9,
          },
    'markers': [
      for (final marker in markers)
        {
          'id': marker.id,
          'lat': marker.lat,
          'lng': marker.lng,
          'label': marker.label,
          if (marker.description != null) 'description': marker.description,
          'tooltip': marker.tooltip,
          'icon': switch (marker.icon) {
            GeoMapDot(:final color, :final border) => {
              'kind': 'dot',
              if (color != null) 'color': _css(color),
              if (border != null) 'border': _css(border),
            },
            GeoMapGlyph(:final text, :final size, :final background) => {
              'kind': 'glyph',
              'text': text,
              'size': size,
              if (background != null) 'background': _css(background),
            },
            GeoMapImage(:final url, :final size) => {
              'kind': 'image',
              'url': url,
              'size': size,
            },
          },
        },
    ],
    'routes': [
      for (final route in routes)
        {
          'id': route.id,
          'points': [
            for (final point in route.points) [point.$1, point.$2],
          ],
          if (route.label != null) 'label': route.label,
          if (route.description != null) 'description': route.description,
          if (route.color != null) 'color': _css(route.color!),
          'weight': route.weight,
          'opacity': route.opacity,
          if (route.dashArray != null) 'dashArray': route.dashArray,
        },
    ],
  };
}

/// The geo-map template: markers, routes, a viewport and an optional zoom
/// control, announced as a named region.
///
/// On the web this is Leaflet with a CARTO basemap, bundled locally from
/// `renderer/venue_map.js`, which is the library the template itself uses.
/// Everywhere else, and if that bundle cannot start, it falls back to a
/// graticule with the same markers and routes projected onto it.
class QuantlayGeoMap extends StatefulWidget {
  const QuantlayGeoMap({
    super.key,
    required this.id,
    required this.markers,
    this.routes = const [],
    this.viewport = const GeoMapViewport.fitBounds(),
    this.showZoomControl = true,
    required this.title,
    this.description,
    this.onMarkerClick,
    this.onRouteClick,
    this.tileUrl,
  });
  final String id;
  final List<GeoMapMarker> markers;
  final List<GeoMapRoute> routes;
  final GeoMapViewport viewport;
  final bool showZoomControl;
  final String title;
  final String? description;
  final ValueChanged<GeoMapMarker>? onMarkerClick;
  final ValueChanged<GeoMapRoute>? onRouteClick;

  /// An alternative or keyed basemap URL. See [GeoMapState.tileUrl].
  final String? tileUrl;

  @override
  State<QuantlayGeoMap> createState() => _QuantlayGeoMapState();
}

class _QuantlayGeoMapState extends State<QuantlayGeoMap> {
  String? selected;

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme;
    final text = context.qlText;
    final state = GeoMapState(
      id: widget.id,
      markers: widget.markers,
      routes: widget.routes,
      viewport: widget.viewport,
      showZoomControl: widget.showZoomControl,
      dark: scheme.brightness == Brightness.dark,
      tileUrl: widget.tileUrl,
      palette: {
        'surface': scheme.surfaceContainerHigh,
        'onSurface': scheme.onSurface,
        'outline': scheme.outlineVariant,
        'route': context.qlColors.propagatorLanding,
      },
    );
    return Semantics(
      container: true,
      label: widget.title,
      hint: widget.description,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.title.toUpperCase(), style: text.labelSmall),
          const SizedBox(height: 4),
          Expanded(
            child: MapSurface(
              state: state,
              onMarker: (id) {
                setState(() => selected = id);
                final marker = widget.markers
                    .where((m) => m.id == id)
                    .firstOrNull;
                if (marker != null) widget.onMarkerClick?.call(marker);
              },
              onRoute: (id) {
                final route = widget.routes
                    .where((r) => r.id == id)
                    .firstOrNull;
                if (route != null) widget.onRouteClick?.call(route);
              },
            ),
          ),
          const SizedBox(height: 6),
          Text(
            selected == null
                ? widget.description ?? ''
                : widget.markers
                          .firstWhere((m) => m.id == selected)
                          .description ??
                      widget.markers.firstWhere((m) => m.id == selected).label,
            style: text.labelSmall,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
