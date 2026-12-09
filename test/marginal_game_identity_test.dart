import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_repository.dart';
import 'package:quantlay/features/explorer/marginal_game_identity.dart';

import 'support/marginal_forecast_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'V2 header maps the published matchup without reading a body or population',
    () async {
      final assets = MarginalFixtureAssets();
      final explorer = ExplorerController(
        repository: ExplorerRepository(assets: assets),
      );
      addTearDown(explorer.dispose);
      final member = marginalPublishedMember();
      explorer.registerPublishedMembers([member]);
      await explorer.load(marginalGameId, expectedDigest: marginalPredictionId);

      final identity = explorer.cardIdentity!;
      expect(identity, isA<MarginalGameIdentity>());
      expect(identity.member, same(member));
      expect(identity.title, 'Tennessee at Baltimore');
      expect((identity.awayCode, identity.homeCode), ('TEN', 'BAL'));
      expect((identity.season, identity.week), (2026, 4));
      expect(identity.member.kickoff, DateTime.utc(2026, 10, 4, 17));
      expect(identity.issueAt, member.issueAt);
      expect(
        identity.snapshotKey,
        'marginal:$marginalGameId:$marginalPredictionId',
      );
      expect(explorer.requestedForecastDigest, marginalPredictionId);
      expect(explorer.requestedForecastHorizon, 'fullGame');
      expect(identity.member.saved, isFalse);
      expect(identity.member.currentMatchup, isTrue);
      expect(identity.member.digest, isEmpty);
      expect(identity.member.worldRef, isEmpty);
      expect(identity.member.populationRef, isEmpty);
      expect(explorer.bundle, isNull);
      expect(explorer.market.population, isNull);
      await explorer.ensureGapSlate();
      expect(assets.requests, ['assets/reading/index.json']);
    },
  );

  test('missing or unverified matchup stays absent; late publication supplies identity', () async {
    final assets = MarginalFixtureAssets();
    final explorer = ExplorerController(
      repository: ExplorerRepository(assets: assets),
    );
    addTearDown(explorer.dispose);
    await explorer.load(marginalGameId);
    expect(explorer.isMarginal, isTrue);
    expect(explorer.cardIdentity, isNull);
    expect(explorer.requestedForecastDigest, marginalPredictionId);

    explorer.registerPublishedMembers([
      ExplorerMember.scheduled(
        ScheduleGame.fromJson({
          'gameId': marginalGameId,
          'season': 2026,
          'week': 4,
          'away': {'code': 'TEN', 'name': 'Tennessee'},
          'home': {'code': 'BAL', 'name': 'Baltimore'},
          'kickoff': '2026-10-04T17:00:00Z',
        }),
      ),
    ]);
    expect(explorer.cardIdentity, isNull);
    var changes = 0;
    explorer.addListener(() => changes++);
    explorer.registerPublishedMembers([marginalPublishedMember()]);
    expect(changes, 1);
    expect(explorer.cardIdentity!.member.gameId, marginalGameId);
    expect(assets.requests, ['assets/reading/index.json']);
  });

  test(
    'source reload withdraws the old header and keys a new admitted revision',
    () async {
      final assets = MarginalFixtureAssets();
      final repository = ExplorerRepository(assets: assets);
      final explorer = ExplorerController(repository: repository);
      addTearDown(explorer.dispose);
      explorer.registerPublishedMembers([marginalPublishedMember()]);
      await explorer.load(marginalGameId);
      final previousKey = explorer.cardIdentity!.snapshotKey;

      final index = jsonDecode(
        utf8.decode(assets.values['assets/reading/index.json']!),
      ) as Map;
      (index['games'] as List).single['forecastDigest'] = 'b' * 64;
      assets.json('assets/reading/index.json', index);
      repository.invalidatePublication();
      final gate = Completer<void>();
      assets.beforeRead = (_) => gate.future;
      final reload = explorer.load(marginalGameId);
      expect(explorer.cardIdentity, isNull);
      expect(explorer.forecastSourceReady, isFalse);
      gate.complete();
      await reload;
      expect(explorer.cardIdentity!.snapshotKey, isNot(previousKey));
      expect(explorer.requestedForecastDigest, 'b' * 64);
      expect(explorer.cardIdentity!.member.digest, isEmpty);

      assets.json('assets/reading/index.json', {
        'object': 'invalid',
        'games': [],
      });
      repository.invalidatePublication();
      await explorer.load(marginalGameId);
      expect(explorer.forecastSourceReady, isFalse);
      expect(explorer.cardIdentity, isNull);
      expect(explorer.bundle, isNull);
      expect(
        assets.requests.every((path) => path == 'assets/reading/index.json'),
        isTrue,
      );
    },
  );

  test(
    'another V2 game cannot borrow the previously displayed matchup',
    () async {
      const nextGame = '2026_05_TB_DAL';
      final assets = MarginalFixtureAssets();
      final index = jsonDecode(
        utf8.decode(assets.values['assets/reading/index.json']!),
      ) as Map;
      (index['games'] as List).add({
        ...Map<String, dynamic>.from((index['games'] as List).single as Map),
        'gameId': nextGame,
        'path': '$nextGame.json',
        'forecastDigest': 'c' * 64,
      });
      assets.json('assets/reading/index.json', index);
      final explorer = ExplorerController(
        repository: ExplorerRepository(assets: assets),
      );
      addTearDown(explorer.dispose);
      explorer.registerPublishedMembers([marginalPublishedMember()]);
      await explorer.load(marginalGameId);
      expect(explorer.cardIdentity!.homeCode, 'BAL');
      await explorer.load(nextGame);
      expect(explorer.cardIdentity, isNull);
      expect(explorer.requestedForecastDigest, 'c' * 64);
      expect(explorer.isMarginal, isTrue);
      expect(assets.requests, ['assets/reading/index.json']);
    },
  );
}
