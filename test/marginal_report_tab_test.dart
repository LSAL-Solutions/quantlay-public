import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/reading/game_read_view.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/week_analysis/week_analysis.dart';
import 'package:quantlay/theme.dart';

import 'support/marginal_forecast_fixture.dart';
import 'support/reports_datastore.dart';

/// The Report tab on a marginal forecast (owner 2026-10-21: "reports are
/// generated but not showing in the app"): the Desk's published research
/// is written from the current forecast, so it shows; with none, the tab
/// says the Desk has not written it rather than borrow another run's.
void main() {
  final reading = GameReading.decode(marginalFixture());

  Future<void> show(WidgetTester tester, ReportsDatastoreStandIn datastore) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Builder(
              builder: (context) => GameReadTab(
                reading: reading,
                repository: WeekAnalysisRepository(assets: DefaultAssetBundle.of(context)),
                research: datastore.repository(),
                onOpenProp: (_) {},
                onOpenPlayer: (_) {},
                onNumbers: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a marginal forecast shows the Desk\'s published report', (tester) async {
    expect(reading.isMarginal, isTrue);
    final datastore = ReportsDatastoreStandIn();
    datastore.publish({
      'object': 'QuantlayResearchReportV1',
      'gameId': marginalGameId,
      'checkpoint': 'pregame',
      'inputSha256': 'source',
      'sourceRevision': 0,
      'cutoff': '2026-10-04T09:00:00Z',
      'status': 'ready',
      'headline': 'Baltimore holds the edge at home',
      'dek': 'Test',
      'sections': [],
      'sources': [],
      'limitations': [],
    });
    await show(tester, datastore);
    expect(find.text('Baltimore holds the edge at home'), findsOneWidget);
    expect(find.text('The Desk has not written this forecast yet.'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('without one, it says the Desk has not written this forecast', (tester) async {
    await show(tester, ReportsDatastoreStandIn());
    expect(find.text('The Desk has not written this forecast yet.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
