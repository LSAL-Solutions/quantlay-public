import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/reports_datastore.dart';

void main() {
  const game = '2026_06_DAL_PHI';
  const cutoff = '2026-10-11T16:00:00Z';
  Map<String, dynamic> article(String headline, {String id = game, String checkpoint = 'pregame'}) => {
    'object': 'QuantlayResearchReportV1', 'gameId': id, 'checkpoint': checkpoint,
    'inputSha256': 'source', 'sourceRevision': 0, 'cutoff': cutoff, 'status': 'ready',
    'headline': headline, 'dek': 'Test', 'sections': [], 'sources': [], 'limitations': [],
  };

  test('reads the editions, then only the chosen article, and refreshes a changed digest', () async {
    final datastore = ReportsDatastoreStandIn();
    datastore.publish(article('First edition'));
    final repo = datastore.repository();
    final catalog = await repo.catalog(game);
    final ref = Map<String, dynamic>.from(catalog!['pregame'] as Map);
    expect(ref['cutoff'], cutoff);
    expect((await repo.report(game, 'pregame', ref)).headline, 'First edition');
    await repo.report(game, 'pregame', ref);  // held: not read again
    expect(datastore.requests.length, 2);
    datastore.publish(article('Corrected edition'), requestedAt: '2026-10-11T17:00:00Z');
    final next = await repo.catalog(game);
    expect((await repo.report(game, 'pregame', Map<String, dynamic>.from(next!['pregame'] as Map))).headline,
      'Corrected edition');
    expect(datastore.requests.every((u) => u.path.startsWith('/rest/v1/report_')), isTrue);
    expect(datastore.requests.first.queryParameters['game_id'], 'eq.$game');
  });

  test('refuses corrupt content and another game under a valid digest', () async {
    final datastore = ReportsDatastoreStandIn();
    final repo = datastore.repository();
    final wrong = jsonEncode(article('Wrong game', id: '2026_06_NYG_PHI'));
    final digest = sha256.convert(utf8.encode(wrong)).toString();
    datastore.store(digest, game, 'pregame', wrong);
    final ref = {'sha256': digest, 'cutoff': cutoff, 'inputSha256': 'source', 'sourceRevision': 0};
    await expectLater(repo.report(game, 'pregame', ref), throwsFormatException);
    final expected = jsonEncode(article('Expected game'));
    final claimed = sha256.convert(utf8.encode(expected)).toString();
    datastore.store(claimed, game, 'pregame', wrong);  // the row's text isn't what its digest names
    await expectLater(repo.report(game, 'pregame', {...ref, 'sha256': claimed}), throwsFormatException);
    await expectLater(repo.report(game, 'pregame', {...ref, 'sha256': 'not-a-digest'}), throwsFormatException);
  });

  test('no editions yet permits the fallback; a bad game is refused; an outage is an error', () async {
    final datastore = ReportsDatastoreStandIn();
    final repo = datastore.repository();
    expect(await repo.catalog(game), isNull);
    await expectLater(repo.catalog('DAL_PHI'), throwsFormatException);
    datastore.status = 502;  // nginx, with PostgREST down (503s are retried first)
    await expectLater(repo.catalog(game), throwsA(anything));
  });

  test('a game is watched on its own topic until the view stops listening', () async {
    final datastore = ReportsDatastoreStandIn();
    final repo = datastore.repository();
    var heard = 0;
    final stop = await repo.watch(game, () => heard++);
    expect(heard, 1);  // joined
    datastore.announce(game);
    datastore.announce('2026_06_NYG_PHI');
    expect(heard, 2);
    await stop();
    datastore.announce(game);
    expect(heard, 2);
    expect(datastore.listening(game), 0);
  });
}
