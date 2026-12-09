import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/backend/backend_readings.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/reading/game_tabs.dart';
import 'package:quantlay/features/reading/reading_charts.dart';
import 'package:quantlay/theme.dart';

import 'support/backend_datastore.dart';

/// Flow draws what the forecast carries, whichever engine made it: the halftime scripts and the twenty dots of the
/// simulated games when the engine sends them (the hypervolume engine, as the old reading had them), the range
/// otherwise.
void main() {
  const game = '2026_05_BAL_ATL';
  const forecastId = '01a12f2a-916c-7067-a2fb-65c17a2cf43e';

  Future<GameReading> reading({bool counted = true}) async {
    final backend = BackendStandIn.fixture(game);
    if (counted) {
      backend.put('forecast_summaries', [
        for (final s in backend.rows('forecast_summaries'))
          s['horizon'] == 'full_game'
              ? {...s, 'total_dots': [for (var i = 0; i < 20; i++) 30.0 + 2 * i], 'margin_dots': null}
              : s,
      ]);
      Map<String, dynamic> script(String key, int ordinal, String name, int share, int home, int away) => {
        'forecast_id': forecastId, 'game_id': game, 'kind': 'pregame', 'current': true, 'script_key': key,
        'ordinal': ordinal, 'name': name, 'share': share, 'home_win': home, 'away_win': away,
        'home_final': 24.0, 'away_final': 20.0,
      };
      backend.put('insight_scripts', [
        script('away_lead_half', 0, 'BAL lead at half', 31, 14, 85),
        script('close_half', 1, 'Close at half', 35, 50, 48),
        script('home_lead_half', 2, 'ATL lead at half', 34, 81, 18),
      ]);
    }
    return BackendGameReadings(datastore: backend.datastore).load(game);
  }

  Future<String> pumpFlow(WidgetTester tester, GameReading r) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1400);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: QuantlayTheme.light,
      home: Scaffold(body: SingleChildScrollView(child: GameFlow(reading: r, wide: false, onOpenProp: (_) {}))),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    return tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? t.textSpan?.toPlainText() ?? '').join(' ');
  }

  testWidgets('a counted forecast shows its three halftime scripts and the twenty dots of its total', (tester) async {
    final r = await tester.runAsync(() => reading());
    expect(r!.isMarginal, isTrue);
    final text = await pumpFlow(tester, r);
    expect(text, isNot(contains('Not available for this forecast.')));
    expect('Typical final'.allMatches(text), hasLength(3));
    expect(text, contains('BAL win 85'));
    final dots = tester.widget<QuantileDotPlot>(find.byType(QuantileDotPlot));
    expect(dots.dots, hasLength(20));
    expect(find.byType(MarginalRangePlot), findsNothing);
  });

  testWidgets('a forecast without scripts or dots keeps its range and says so', (tester) async {
    final r = await tester.runAsync(() => reading(counted: false));
    final text = await pumpFlow(tester, r!);
    expect(text, contains('Not available for this forecast.'));
    expect(find.byType(MarginalRangePlot), findsOneWidget);
  });
}
