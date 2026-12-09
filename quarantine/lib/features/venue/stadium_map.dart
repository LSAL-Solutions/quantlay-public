import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../theme.dart';
import '../../platform/external_link.dart';
import 'venue.dart';

/// Native Flutter map. Only the confirmed home venue is marked; no invented
/// travel itinerary or basemap API-key watermark. Geography is not model output.
class StadiumMap extends StatefulWidget {
  const StadiumMap({
    super.key,
    required this.venue,
    this.loadTiles = true,
    this.chrome = true,
  });
  final Venue venue;
  final bool loadTiles;

  /// The in-map attribution and the map's interaction. A clipped preview
  /// turns both off, shows the attribution beside the shape so a curved edge
  /// never hides it, and holds still like a fixture.
  final bool chrome;
  @override
  State<StadiumMap> createState() => _StadiumMapState();
}

class _StadiumMapState extends State<StadiumMap> {
  final map = MapController();
  bool failed = false, ready = false;
  @override
  void dispose() {
    map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.venue, point = LatLng(widget.venue.lat, widget.venue.lng);
    return Semantics(
      container: true,
      label: 'Map of ${v.stadium}, ${v.city}',
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: FlutterMap(
              mapController: map,
              options: MapOptions(
                initialCenter: point,
                initialZoom: 13,
                minZoom: 3,
                maxZoom: 18,
                // The porthole reads as a disc before any tile arrives, in
                // the same tone as the weather card beside it.
                backgroundColor: widget.chrome
                    ? context.qlScheme.surfaceContainerLow
                    : context.qlScheme.surfaceContainerHigh,
                onMapReady: () => ready = true,
                // With its chrome the map can be moved; as a clipped preview
                // it is a still fixture: the venue, framed.
                interactionOptions: InteractionOptions(
                  flags: widget.chrome
                      ? InteractiveFlag.drag |
                            InteractiveFlag.pinchZoom |
                            InteractiveFlag.doubleTapZoom
                      : InteractiveFlag.none,
                ),
              ),
              children: [
                if (widget.loadTiles)
                  ColorFiltered(
                    colorFilter: QuantlayRenderPalette.of(context).mapTiles,
                    child: TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'world.quantlay',
                      // A preview of one venue needs no disk cache, and the
                      // built-in one reaches for a platform plugin that
                      // widget tests do not have.
                      tileProvider: NetworkTileProvider(
                        cachingProvider: const DisabledMapCachingProvider(),
                      ),
                      maxNativeZoom: 19,
                      // Keep one neighboring tile ready on each edge so
                      // a wider frame does not expose an unloaded strip.
                      panBuffer: 1,
                      errorTileCallback: (_, _, _) {
                        if (!failed && mounted) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted) setState(() => failed = true);
                          });
                        }
                      },
                    ),
                  ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: point,
                      width: 180,
                      height: 64,
                      child: Semantics(
                        label: v.stadium,
                        // Scaled down rather than overflowing the marker's
                        // fixed box when text is enlarged.
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 180),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.location_on,
                                  size: 30,
                                  color: context.qlColors.scenario,
                                ),
                                Material(
                                  color: context.qlScheme.surfaceContainerHigh,
                                  borderRadius: BorderRadius.circular(
                                    context.qlShapes.sm,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    child: Text(
                                      v.stadium,
                                      style: context.qlText.labelMedium,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (widget.chrome)
            Positioned(
              left: 8,
              bottom: 6,
              right: 8,
              child: Wrap(
                alignment: WrapAlignment.end,
                children: [
                  Material(
                    color: context.qlScheme.surfaceContainerHigh,
                    child: TextButton(
                      onPressed: () => openExternalLink(
                        Uri.parse('https://www.openstreetmap.org/copyright'),
                      ),
                      child: const Text('© OpenStreetMap contributors'),
                    ),
                  ),
                ],
              ),
            ),
          if (failed && widget.chrome)
            Positioned(
              left: 8,
              top: 8,
              right: 70,
              child: Material(
                color: context.qlScheme.surfaceContainerHigh,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    'Map tiles unavailable. Venue position remains marked.',
                    style: context.qlText.bodySmall,
                  ),
                ),
              ),
            ),
          if (failed && !widget.chrome)
            // A clipped porthole has no corners to hold a notice, so a short
            // pill sits below the marker, well inside the curve.
            Align(
              alignment: const Alignment(0, .62),
              child: FractionallySizedBox(
                widthFactor: .62,
                child: Material(
                  color: context.qlScheme.surfaceContainerHigh,
                  shape: const StadiumBorder(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Text(
                      'Map tiles unavailable',
                      textAlign: TextAlign.center,
                      style: context.qlText.labelMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
