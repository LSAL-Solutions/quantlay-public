import 'dart:math' as math;
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';

import '../../theme.dart';
import 'geo_map.dart';

/// The map without a tile source: a graticule from the viewport's own degrees
/// with every marker projected onto it. This is what runs off the web, and
/// what the web surface falls back to if the Leaflet bundle cannot start.
class MapFallback extends StatefulWidget {
  const MapFallback({
    super.key,
    required this.state,
    required this.onMarker,
    required this.onRoute,
  });
  final GeoMapState state;
  final ValueChanged<String> onMarker, onRoute;
  @override
  State<MapFallback> createState() => _MapFallbackState();
}

class _MapFallbackState extends State<MapFallback> {
  String? selected;

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme;
    final frame = widget.state.frame();
    return LayoutBuilder(
      builder: (context, c) {
        final size = Size(c.maxWidth, math.max(80, c.maxHeight));
        Offset project(double lat, double lng) => Offset(
          size.width * (.5 + (lng - frame.lng) / frame.spanLng).clamp(.04, .96),
          size.height *
              (.5 - (lat - frame.lat) / frame.spanLat).clamp(.06, .94),
        );
        return Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _Graticule(
                  grid: scheme.outlineVariant,
                  routes: [
                    for (final route in widget.state.routes)
                      (
                        route,
                        [
                          for (final point in route.points)
                            project(point.$1, point.$2),
                        ],
                      ),
                  ],
                  fallback: context.qlColors.propagatorLanding,
                ),
              ),
            ),
            for (final marker in widget.state.markers)
              _Marker(
                marker: marker,
                at: project(marker.lat, marker.lng),
                selected: selected == marker.id,
                onTap: () {
                  setState(() => selected = marker.id);
                  widget.onMarker(marker.id);
                },
              ),
          ],
        );
      },
    );
  }
}

class _Marker extends StatelessWidget {
  const _Marker({
    required this.marker,
    required this.at,
    required this.selected,
    required this.onTap,
  });
  final GeoMapMarker marker;
  final Offset at;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme;
    final accent = context.qlNav.selectedFill;
    final icon = marker.icon;
    final dot = switch (icon) {
      GeoMapDot(:final color, :final border) => Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected ? accent : (color ?? scheme.onSurface),
          border: Border.all(color: border ?? scheme.surface, width: 2),
        ),
      ),
      GeoMapGlyph(:final text, :final size, :final background) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        decoration: BoxDecoration(
          color: background ?? scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: selected ? accent : scheme.outlineVariant),
        ),
        // Scaled rather than restyled, so the size prop works without a
        // local font size.
        child: Text(
          text,
          style: context.qlText.labelSmall!.copyWith(color: scheme.onSurface),
          textScaler: TextScaler.linear(
            size / (context.qlText.labelSmall!.fontSize ?? 10),
          ),
        ),
      ),
      GeoMapImage(:final url, :final size) => ClipOval(
        child: Image.network(
          url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stack) => Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: scheme.surfaceContainerHigh,
            ),
          ),
        ),
      ),
    };
    final label = Text(
      marker.label,
      style: context.qlText.labelSmall!.copyWith(color: scheme.onSurface),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    return Positioned(
      left: at.dx - 40,
      top: at.dy - 8,
      width: 80,
      child: Semantics(
        button: true,
        selected: selected,
        label: marker.description == null
            ? marker.label
            : '${marker.label}, ${marker.description}',
        child: ExcludeSemantics(
          child: InkWell(
            onTap: onTap,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [dot, const SizedBox(height: 2), label],
            ),
          ),
        ),
      ),
    );
  }
}

/// The frame: a quiet graticule with the routes drawn over it.
class _Graticule extends CustomPainter {
  const _Graticule({
    required this.grid,
    required this.routes,
    required this.fallback,
  });
  final Color grid, fallback;
  final List<(GeoMapRoute, List<Offset>)> routes;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = grid.withValues(alpha: .5)
      ..strokeWidth = 1;
    for (var i = 1; i < 4; i++) {
      final x = size.width * i / 4, y = size.height * i / 4;
      canvas
        ..drawLine(Offset(x, 0), Offset(x, size.height), line)
        ..drawLine(Offset(0, y), Offset(size.width, y), line);
    }
    for (final (route, points) in routes) {
      final paint = Paint()
        ..color = (route.color ?? fallback).withValues(
          alpha: route.opacity.clamp(0, 1),
        )
        ..strokeWidth = route.weight.clamp(1, 12)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      final dash = route.dashArray;
      if (dash == null || dash.length < 2) {
        canvas.drawPoints(PointMode.polygon, points, paint);
        continue;
      }
      // Walk the polyline, alternating on and off lengths.
      var on = true, remaining = dash[0];
      for (var i = 0; i < points.length - 1; i++) {
        var from = points[i];
        final to = points[i + 1];
        var left = (to - from).distance;
        while (left > 0) {
          final step = math.min(left, remaining);
          final next = from + (to - from) / (to - from).distance * step;
          if (on) canvas.drawLine(from, next, paint);
          from = next;
          left -= step;
          remaining -= step;
          if (remaining <= 0) {
            on = !on;
            remaining = dash[on ? 0 : 1];
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(_Graticule old) =>
      old.grid != grid || old.routes != routes || old.fallback != fallback;
}

/// Off the web there is no Leaflet, so the surface is the fallback.
typedef MapSurface = MapFallback;
