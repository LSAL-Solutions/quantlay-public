import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/data.dart';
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

  test('every fixture venue resolves, with plausible coordinates', () {
    for (final game in games) {
      final venue = Venues.of(game.home);
      expect(venue, isNotNull, reason: game.home);
      expect(venue!.lat, inInclusiveRange(24, 49), reason: game.home);
      expect(venue.lng, inInclusiveRange(-125, -66), reason: game.home);
      expect(venue.stadium, isNotEmpty);
      expect(venue.city, contains(','));
    }
    expect(Venues.of('Nowhere'), isNull);
    expect(Venues.of('Minnesota')!.roof, VenueRoof.fixed);
    expect(Venues.of('Green Bay')!.exposure, 'Open air');
  });

  testWidgets(
    'with no reading the weather pane keeps its regions and says so',
    (tester) async {
      await pumpPane(
        tester,
        QuantlayWeather(
          venue: Venues.of('Kansas City'),
          kickoff: 'Sun 4:25 ET',
        ),
      );
      expect(find.text('Weather'), findsOneWidget);
      expect(find.text('Arrowhead Stadium'), findsOneWidget);
      expect(find.textContaining('Open air'), findsOneWidget);
      expect(
        find.text('No forecast connected for this kickoff.'),
        findsOneWidget,
      );
      expect(find.textContaining('no source'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a fixed roof says the forecast would be context only', (
    tester,
  ) async {
    await pumpPane(tester, QuantlayWeather(venue: Venues.of('Minnesota')));
    expect(
      find.textContaining('Under a fixed roof it would be context'),
      findsOneWidget,
    );
  });

  testWidgets('a reading fills the header, current and forecast regions', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpPane(
      tester,
      QuantlayWeather(
        venue: Venues.of('Green Bay'),
        reading: WeatherReading(
          id: 'gb',
          location: 'Green Bay, WI',
          units: WeatherUnits.fahrenheit,
          current: const CurrentWeather(
            temperature: 28,
            tempMin: 21,
            tempMax: 34,
            conditionCode: WeatherCondition.heavySnow,
            windSpeed: 17,
            precipitationLevel: .6,
          ),
          forecast: const [
            ForecastDay(
              label: 'Sun',
              tempMin: 21,
              tempMax: 34,
              conditionCode: WeatherCondition.heavySnow,
            ),
            ForecastDay(
              label: 'Mon',
              tempMin: 25,
              tempMax: 37,
              conditionCode: WeatherCondition.cloudy,
            ),
          ],
          time: .4,
          updatedAt: DateTime.utc(2026, 9, 18, 12),
        ),
      ),
      size: const Size(520, 520),
    );
    expect(find.text('28°F'), findsOneWidget);
    expect(find.textContaining('Heavy snow'), findsWidgets);
    expect(find.textContaining('34°F / 21°F'), findsOneWidget);
    expect(find.textContaining('Wind 17'), findsOneWidget);
    expect(find.textContaining('Precipitation 60%'), findsOneWidget);
    expect(find.text('Sun'), findsOneWidget);
    expect(find.text('Mon'), findsOneWidget);
    // A forecast day is announced as one item, with its units.
    expect(
      find.bySemanticsLabel('Sun, high 34°F, low 21°F, Heavy snow'),
      findsOneWidget,
    );
    expect(find.textContaining('Fahrenheit'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('every condition code has its own icon and label', (
    tester,
  ) async {
    final icons = WeatherCondition.values.map((c) => c.icon).toSet();
    final labels = WeatherCondition.values.map((c) => c.label).toSet();
    expect(WeatherCondition.values.length, 13);
    expect(icons.length, 13);
    expect(labels.length, 13);
  });
}
