import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/data.dart';
import 'package:quantlay/features/venue/geo_map.dart';
import 'package:quantlay/features/venue/map_surface_stub.dart';
import 'package:quantlay/features/venue/venue.dart';
import 'package:quantlay/features/venue/weather_widget.dart';
import 'package:quantlay/theme.dart';

Future<void> pumpPane(WidgetTester tester, Widget child, {Size? size}) async {
  tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(
    tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
  );
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size ?? const Size(420, 420);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: QuantlayTheme.dark,
      home: Scaffold(
        body: Padding(padding: const EdgeInsets.all(16), child: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final font in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(font.$1)..addFont(rootBundle.load(font.$2))).load();
    }
  });

  testWidgets('the fallback places markers by longitude and draws the trip', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final home = Venues.of('Kansas City')!, away = Venues.of('Denver')!;
    GeoMapMarker? tapped;
    await pumpPane(
      tester,
      SizedBox(
        height: 240,
        child: QuantlayGeoMap(
          id: 'venue',
          title: 'Stadium',
          description: home.stadium,
          onMarkerClick: (marker) => tapped = marker,
          markers: [
            GeoMapMarker(
              id: 'home',
              lat: home.lat,
              lng: home.lng,
              label: 'KC',
              description: home.stadium,
            ),
            GeoMapMarker(
              id: 'away',
              lat: away.lat,
              lng: away.lng,
              label: 'DEN',
              description: away.city,
            ),
          ],
          routes: [
            GeoMapRoute(
              id: 'trip',
              points: [(away.lat, away.lng), (home.lat, home.lng)],
              dashArray: const [6, 5],
            ),
          ],
        ),
      ),
    );
    // Off the web there is no Leaflet, so the graticule surface draws it.
    expect(find.byType(MapFallback), findsOneWidget);
    // Denver is west of Kansas City, so it is drawn to the left.
    expect(
      tester.getCenter(find.text('DEN')).dx,
      lessThan(tester.getCenter(find.text('KC')).dx),
    );
    await tester.tap(find.text('KC'));
    await tester.pumpAndSettle();
    expect(tapped?.id, 'home');
    expect(find.text(home.stadium), findsWidgets);
    expect(find.bySemanticsLabel('KC, ${home.stadium}'), findsOneWidget);
    handle.dispose();
  });

  test('the state handed to Leaflet carries the template contract', () {
    final home = Venues.of('Kansas City')!, away = Venues.of('Denver')!;
    final state = GeoMapState(
      id: 'venue',
      markers: [
        GeoMapMarker(
          id: 'home',
          lat: home.lat,
          lng: home.lng,
          label: 'KC',
          description: home.stadium,
          icon: const GeoMapDot(color: Color(0xff8a8967)),
        ),
        const GeoMapMarker(
          id: 'glyph',
          lat: 40,
          lng: -90,
          label: 'G',
          icon: GeoMapGlyph('7', size: 14),
        ),
        const GeoMapMarker(
          id: 'image',
          lat: 41,
          lng: -91,
          label: 'I',
          icon: GeoMapImage('https://example.com/a.png'),
        ),
      ],
      routes: [
        GeoMapRoute(
          id: 'trip',
          points: [(away.lat, away.lng), (home.lat, home.lng)],
          dashArray: const [6, 5],
          weight: 3,
        ),
      ],
      viewport: const GeoMapViewport.fitBounds(),
      showZoomControl: true,
      dark: true,
      palette: const {
        'surface': Color(0xff303233),
        'onSurface': Color(0xffeee8de),
        'outline': Color(0xff54534f),
        'route': Color(0xff8db8be),
      },
    );
    final json = state.toJson();
    expect(json['dark'], isTrue);
    expect(json['showZoomControl'], isTrue);
    expect((json['markers'] as List).length, 3);
    expect((json['markers'] as List).map((m) => m['icon']['kind']), [
      'dot',
      'glyph',
      'image',
    ]);
    expect(json['markers'][0]['description'], home.stadium);
    expect(json['routes'][0]['dashArray'], [6, 5]);
    expect(json['routes'][0]['weight'], 3);
    expect(json['routes'][0]['points'][0], [away.lat, away.lng]);
    // Colours cross as CSS, which is what Leaflet takes.
    expect(json['palette']['onSurface'], startsWith('rgba('));
    expect(json['markers'][0]['icon']['color'], startsWith('rgba('));
    // Fit-bounds sends padding, not a centre.
    expect(json['viewport'].containsKey('center'), isFalse);
    expect(json['viewport']['padding'], isA<double>());

    final centred = GeoMapState(
      id: 'c',
      markers: const [],
      routes: const [],
      viewport: const GeoMapViewport.center(39, -94, 6),
      showZoomControl: false,
      dark: false,
      palette: const {},
    );
    expect(centred.toJson()['viewport']['center'], [39.0, -94.0]);
    expect(centred.toJson()['showZoomControl'], isFalse);
  });

  test('the frame fits the markers it is given', () {
    final state = GeoMapState(
      id: 'f',
      markers: const [
        GeoMapMarker(id: 'a', lat: 39, lng: -94, label: 'A'),
        GeoMapMarker(id: 'b', lat: 40, lng: -105, label: 'B'),
      ],
      routes: const [],
      viewport: const GeoMapViewport.fitBounds(),
      showZoomControl: true,
      dark: true,
      palette: const {},
    );
    final frame = state.frame();
    expect(frame.lat, closeTo(39.5, .01));
    expect(frame.lng, closeTo(-99.5, .01));
    expect(frame.spanLng, greaterThan(11));
  });
}
