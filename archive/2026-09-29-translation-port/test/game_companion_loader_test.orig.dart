import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/game_companions/game_companion_repository.dart';
import 'package:quantlay/features/homepage/home_analysis.dart';
import 'package:quantlay/features/workspace/workspace_data.dart';
import 'package:quantlay/features/players/player_evidence.dart';
import 'package:quantlay/features/players/player_controller.dart';
import 'package:quantlay/features/published_week/partial_card_summary.dart';

import 'partial_card_summary_test.dart' as partial;

class NoPopulationAssets extends CachingAssetBundle {
  final reads = <String>[];
  @override
  Future<ByteData> load(String key) {
    reads.add(key);
    throw StateError('Unexpected broad asset/population read: $key');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, dynamic> fixture;
  late Map<String, Uint8List> files;
  late Map<String, dynamic> manifest;
  late PartialCardSummary identity;
  Uint8List encode(Object value) =>
      Uint8List.fromList(utf8.encode('${jsonEncode(value)}\n'));
  Map<String, dynamic> seal(Object value) {
    final raw = encode(value), hash = sha256.convert(encode(value)).toString();
    final path = 'current_week/companions/data/$hash.json';
    files[path] = raw;
    return {'path': path, 'sha256': hash, 'bytes': raw.length};
  }

  void bind() {
    files['current_week/companions/binding.json'] = encode({
      'object': 'QuantlayGameCompanionBindingV1',
      'weekDigest': 'a' * 64,
      'manifest': seal(manifest),
    });
  }

  setUp(() {
    fixture = jsonDecode(
      File('test/fixtures/game_companions/la_den.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    files = {};
    manifest = fixture['manifest'] as Map<String, dynamic>;
    final entry = manifest['games']['2026_03_LA_DEN'];
    entry['context'] = seal(fixture['context']);
    entry['players'] = {
      for (final e in (fixture['players'] as Map).entries) e.key: seal(e.value),
    };
    bind();
    identity = PartialCardSummary.decode(
      partial.bytes(partial.fixture()),
      'd' * 64,
      '2026_03_LA_DEN',
    );
  });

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

  test(
    'rejects wrong snapshot and changed bytes before decoding/admission',
    () async {
      manifest['games']['2026_03_LA_DEN']['forecastDigest'] = 'e' * 64;
      bind();
      final repo = GameCompanionRepository(read: (path) async => files[path]!);
      await expectLater(repo.game(identity), throwsFormatException);
      manifest['games']['2026_03_LA_DEN']['forecastDigest'] = 'd' * 64;
      bind();
      final ref = manifest['games']['2026_03_LA_DEN']['context'];
      files[ref['path']] = encode({'injected': true});
      final next = GameCompanionRepository(read: (path) async => files[path]!);
      final game = (await next.game(identity))!;
      await expectLater(game.context(), throwsFormatException);
    },
  );

  test(
    'one detail lane, deduplicated in flight, bounded cache, error retries',
    () async {
      var active = 0, peak = 0, attempts = 0;
      final gate = Completer<void>();
      final refs = (manifest['games']['2026_03_LA_DEN']['players'] as Map)
          .cast<String, Map>();
      final paths = refs.values.map((r) => r['path']).toSet();
      final repo = GameCompanionRepository(
        cacheBytes: 18 * 1024,
        cacheEntries: 2,
        read: (path) async {
          if (paths.contains(path)) {
            active++;
            if (active > peak) peak = active;
            attempts++;
            await gate.future;
            active--;
          }
          return files[path]!;
        },
      );
      final game = (await repo.game(identity))!;
      final first = refs.keys.first.split(':'),
          second = refs.keys.last.split(':');
      final a = game.player(first[0], first[1]),
          same = game.player(first[0], first[1]);
      final b = game.player(second[0], second[1]);
      await Future<void>.delayed(Duration.zero);
      expect(attempts, 1);
      gate.complete();
      final values = await Future.wait([a, same, b]);
      expect(identical(values[0], values[1]), true);
      expect(peak, 1);
      expect(attempts, 2);
      expect(repo.retainedBytes, lessThanOrEqualTo(18 * 1024));
      var fail = true;
      final retry = GameCompanionRepository(
        read: (path) async {
          if (fail && paths.contains(path)) {
            fail = false;
            throw const FormatException('temporary');
          }
          return files[path]!;
        },
      );
      final retried = (await retry.game(identity))!;
      await expectLater(
        retried.player(first[0], first[1]),
        throwsFormatException,
      );
      expect(await retried.player(first[0], first[1]), isNotNull);
    },
  );

  test(
    'rejects cross-team context without fabricating old-game fallback',
    () async {
      fixture['context']['lineage']['away']['defenseTeam'] = 'SF';
      manifest['games']['2026_03_LA_DEN']['context'] = seal(fixture['context']);
      bind();
      final repo = GameCompanionRepository(read: (path) async => files[path]!);
      final assets = NoPopulationAssets();
      await expectLater(
        WorkspaceFacts.load(
          HomepageRepository(assets: assets, companions: repo),
          identity,
        ),
        throwsFormatException,
      );
      expect(assets.reads, isEmpty);
    },
  );
}
