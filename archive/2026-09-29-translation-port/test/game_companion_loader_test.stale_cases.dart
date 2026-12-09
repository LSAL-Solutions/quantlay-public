// game_companion_loader_test.dart: lines 68-126 (also covered the live companion repository: manifest + context reads and the same-game cache; interleaved with the archived PlayerAnalysisController, so the case moved whole)
  test('page loads only manifest + context; sheet lazily fetches one player with no population', () async {
    final reads = <String>[], assets = NoPopulationAssets();
    final repo = GameCompanionRepository(
      read: (path) async {
        reads.add(path);
        return files[path]!;
      },
    );
    final facts = (await WorkspaceFacts.load(
      HomepageRepository(assets: assets, companions: repo),
      identity,
    ))!;
    expect(reads.length, 3);
    expect(facts.bundle, same(identity));
    expect(facts.away.code, 'LA');
    expect(facts.home.code, 'DEN');
    expect(facts.away.rushing.n, greaterThan(0));
    expect(
      facts.away.rushing.lanes.fold<int>(0, (n, r) => n + r.count),
      facts.away.rushing.n,
    );
    final id = (fixture['players'] as Map).keys
        .cast<String>()
        .firstWhere((k) => k.startsWith('LA:'))
        .split(':')[1];
    final player = facts.away.players.singleWhere((p) => p.id == id);
    final state = PlayerAnalysisController(
      facts: facts,
      player: player,
      assets: assets,
      populationFuture: null,
    );
    // Constructor starts both historical and dossier loads. Await the same
    // in-flight history read; a later consumer must not fetch/decode twice.
    final h = await PlayerHistory.load(state.playerHistory, facts, player);
    await Future<void>.delayed(Duration.zero);
    expect(h, isNotNull);
    expect(h!.raw['opponent']['team'], 'DEN');
    expect(h.raw['scopes']['ALL']['targets'], player.targets);
    expect(h.source['companionLineage'], isA<Map>());
    expect(h.source['opponentLineage'], isA<Map>());
    expect(h.source['destination']['gameId'], identity.member.gameId);
    expect(state.history, isNotNull);
    expect(state.population, isNull);
    expect(state.loading, false);
    expect(reads.length, 4);
    expect(assets.reads, isEmpty);
    expect(repo.retainedBytes, lessThanOrEqualTo(repo.cacheBytes));
    await WorkspaceFacts.load(
      HomepageRepository(assets: assets, companions: repo),
      identity,
    );
    expect(
      reads.length,
      4,
      reason: 'Reopening the same game is entirely cached',
    );
    state.dispose();
  });
