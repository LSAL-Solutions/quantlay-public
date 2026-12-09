import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/reading/game_read_view.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/reading/research_report_view.dart';
import 'package:quantlay/features/week_analysis/week_analysis.dart';

import 'support/marginal_forecast_fixture.dart';
import 'support/reports_datastore.dart';

void main() {
  const game = '2026_06_DAL_PHI';
  Map<String, dynamic> article(String headline, String checkpoint) => {
    'object': 'QuantlayResearchReportV1', 'gameId': game, 'checkpoint': checkpoint,
    'inputSha256': 'source', 'sourceRevision': checkpoint == 'pregame' ? 0 : 7,
    'cutoff': '2026-10-11T16:00:00Z', 'status': 'ready', 'headline': headline, 'dek': 'Test',
    'sections': [], 'sources': [], 'limitations': [],
  };

  Future<void> show(WidgetTester tester, ReportsDatastoreStandIn datastore) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: PublishedResearchReport(
      gameId: game, repository: datastore.repository(), fallback: (_) => const Text('Existing reading'),
    )))));
    await tester.pumpAndSettle();
  }

  testWidgets('an unavailable datastore shows an error and retry beside the existing reading', (tester) async {
    final datastore = ReportsDatastoreStandIn(status: 502);  // nginx, with PostgREST down
    await show(tester, datastore);
    expect(find.text('The report could not be refreshed.'), findsOneWidget);
    expect(find.text('Retry report'), findsOneWidget);
    expect(find.text('Existing reading'), findsOneWidget);
    datastore.status = 200;
    await tester.tap(find.text('Retry report'));
    await tester.pumpAndSettle();
    expect(find.text('The report could not be refreshed.'), findsNothing);
    expect(find.text('The research report has not been published yet.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('no edition yet is described without presenting the fallback as new research', (tester) async {
    final datastore = ReportsDatastoreStandIn();
    await show(tester, datastore);
    expect(find.text('The research report has not been published yet.'), findsOneWidget);
    expect(find.text('Existing reading'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(datastore.listening(game), 0);  // gone: it stopped listening
  });

  testWidgets('an announced edition appears at once, without waiting for a refresh', (tester) async {
    final datastore = ReportsDatastoreStandIn();
    await show(tester, datastore);
    expect(find.text('The research report has not been published yet.'), findsOneWidget);
    expect(datastore.listening(game), 1);

    datastore.publish(article('The edge is up front', 'pregame'));
    datastore.announce(game);
    await tester.pumpAndSettle();
    expect(find.text('The edge is up front'), findsOneWidget);
    expect(find.text('Existing reading'), findsNothing);

    // A checkpoint's edition lands mid-game: the latest checkpoint shows, the earlier one stays a chip away.
    datastore.publish(article('The script flipped at halftime', 'half'));
    datastore.announce(game);
    await tester.pumpAndSettle();
    expect(find.text('The script flipped at halftime'), findsOneWidget);
    await tester.tap(find.text('Pregame'));
    await tester.pumpAndSettle();
    expect(find.text('The edge is up front'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // Every game the running site reads is the backend's forecast, whose source BackendReading names
  // tensorlens_marginal. Its Report tab said "The Desk has not written this forecast yet." and never asked for the
  // editions the writer published (2026-10-19: 26 in prod, 24 in lab, none shown).
  group('the Report tab of a backend forecast', () {
    final reading = GameReading.decode(marginalFixture());

    Future<_Untouched> tab(WidgetTester tester, ReportsDatastoreStandIn datastore) async {
      final archive = _Untouched();
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: GameReadTab(
        reading: reading, repository: WeekAnalysisRepository(assets: archive), research: datastore.repository(),
        onOpenProp: (_) {}, onOpenPlayer: (_) {}, onNumbers: () {},
      )))));
      await tester.pumpAndSettle();
      return archive;
    }

    testWidgets('shows the edition published for its game', (tester) async {
      expect(reading.isMarginal, isTrue);
      final datastore = ReportsDatastoreStandIn();
      datastore.publish({...article('The edge is up front', 'pregame'), 'gameId': marginalGameId});
      await tab(tester, datastore);
      expect(find.text('The edge is up front'), findsOneWidget);
      expect(find.text('The Desk has not written this forecast yet.'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('before its first edition says so, with no archived write-up in its place', (tester) async {
      final datastore = ReportsDatastoreStandIn();
      final archive = await tab(tester, datastore);
      expect(datastore.requests.map((asked) => asked.path), contains('/rest/v1/report_editions'));
      expect(find.text('The research report has not been published yet.'), findsOneWidget);
      expect(archive.reads, 0);

      datastore.publish({...article('The script flipped at halftime', 'half'), 'gameId': marginalGameId});
      datastore.announce(marginalGameId);
      await tester.pumpAndSettle();
      expect(find.text('The script flipped at halftime'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}

/// The archived weeks' write-ups (`WeekAnalysisRepository`'s assets): counts each read and serves none.
class _Untouched extends CachingAssetBundle {
  int reads = 0;

  @override
  Future<ByteData> load(String key) {
    reads++;
    return Future.error(FlutterError('the archive was read: $key'));
  }
}
