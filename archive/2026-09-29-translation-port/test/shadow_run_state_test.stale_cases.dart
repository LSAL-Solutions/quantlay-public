// shadow_run_state_test.dart: lines 159-187 (also checks the live GamePathDelivery reaching unavailable; the case is about the archived pathReading)
  test('a run fills only a card with no published fan', () async {
    GamePathDelivery delivery(Map<String, Object?> paths) {
      final d = GamePathDelivery(
        '2026_03_LA_DEN',
        (_) async => Uint8List(0),
        restore: (_) => null,
        persist: (_, _) => true,
      );
      addTearDown(d.dispose);
      return d;
    }

    final run = ShadowRunState.parse(
      state(paths: {'2026_03_LA_DEN': [512, 1536]}),
      now: now,
    );
    final none = delivery({});
    expect(none.state, PathState.loading);
    await none.accept({
      'gameId': '2026_03_LA_DEN',
      'summary': null,
      'paths': {'status': 'none', 'count': 0, 'target': null},
    });
    expect(none.state, PathState.unavailable);
    final reading = pathReading(none, run);
    expect(reading.state, PathState.building);
    expect((reading.count, reading.target), (512, 1536));
    expect(pathReading(none, null).state, PathState.unavailable);
  });
