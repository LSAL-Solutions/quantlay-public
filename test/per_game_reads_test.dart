import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/homepage/calibrated_gap_repository.dart';
import 'package:quantlay/features/markets/market_population.dart';
import 'package:quantlay/features/players/player_history_repository.dart';
import 'package:quantlay/platform/main_thread_decode.dart';

import 'support/explorer_fixture.dart';

/// The test assets, recording every asset a reader asks for.
class _RecordingAssets extends ExplorerTestAssets {
  final reads = <String>[];
  @override
  Future<ByteData> load(String key) {
    reads.add(key);
    return super.load(key);
  }
}

class _NoAssets extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) =>
      throw StateError('Unexpected asset read: $key');
}

/// Answers every game at once and names each game it was asked for.
class _CountingHistory extends PlayerHistoryService {
  _CountingHistory() : super(_NoAssets());
  final reads = <String>[];
  @override
  Future<PlayerHistoryRead> read(
    String gameId, {
    required String forecastDigest,
    required String sourceSha256,
    bool Function()? released,
  }) async {
    reads.add(gameId);
    return PlayerHistoryGame({'gameId': gameId});
  }
}

/// Answers that the payload has no comparison, and counts the reads.
class _AbsentGaps extends CalibratedGapService {
  _AbsentGaps(super.explorer);
  var reads = 0;
  @override
  Future<GapSlateRead> read(
    MarketPopulation held, {
    bool Function()? released,
  }) async {
    reads++;
    return const GapSlateAbsent();
  }
}

Map<String, dynamic> _historyIndex() =>
    jsonDecode(
          File('assets/homepage/player_history/index.json').readAsStringSync(),
        )
        as Map<String, dynamic>;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every game\'s recorded history fits one main-thread read on a phone', () {
    final games = (_historyIndex()['games'] as List)
        .cast<Map<String, dynamic>>();
    expect(games, isNotEmpty);
    for (final g in games) {
      final file = File('assets/homepage/player_history/${g['path']}');
      expect(file.lengthSync(), g['bytes']);
      expect(file.lengthSync(), lessThanOrEqualTo(MainThreadDecode.phoneLimit));
    }
  });

  test(
    'a sheet reads the index and its own game, never the combined history',
    () async {
      final assets = _RecordingAssets();
      final row = (_historyIndex()['games'] as List)
          .cast<Map<String, dynamic>>()
          .singleWhere((g) => g['gameId'] == leadGameId);
      final forecast = row['forecastDigest'] as String;
      final source = row['sourceSha256'] as String;
      final service = PlayerHistoryService(assets);
      final read = await service.read(
        leadGameId,
        forecastDigest: forecast,
        sourceSha256: source,
      );
      expect((read as PlayerHistoryGame).game['gameId'], leadGameId);
      expect(assets.reads, [
        'assets/homepage/player_history/index.json',
        'assets/homepage/player_history/$leadGameId.json',
      ]);
      // Another forecast of the game is not linked; that is not a failure.
      expect(
        await service.read(
          leadGameId,
          forecastDigest: '0' * 64,
          sourceSha256: source,
        ),
        isA<PlayerHistoryUnlinked>(),
      );
      // Changed bytes fail their digest, answered rather than thrown.
      assets.json('assets/homepage/player_history/$leadGameId.json', {
        'gameId': leadGameId,
      });
      expect(
        await service.read(
          leadGameId,
          forecastDigest: forecast,
          sourceSha256: source,
        ),
        isA<PlayerHistoryUnavailable>(),
      );
    },
  );

  test(
    'player history reads each game once, keeps the games read last, never the week, and lets go on dispose',
    () async {
      final service = _CountingHistory();
      final games = PlayerHistoryRepository(service);
      Future<PlayerHistoryRead> read(String id) =>
          games.game(id, forecastDigest: 'f', sourceSha256: 's');
      // Two sheets asking at once share one read.
      await Future.wait([read('A'), read('A')]);
      expect(service.reads, ['A']);
      for (final id in ['B', 'C', 'D', 'E']) {
        await read(id);
      }
      expect(PlayerHistoryRepository.kept, 4, reason: 'Off a phone');
      await read('E');
      expect(service.reads, ['A', 'B', 'C', 'D', 'E']);
      // The game read longest ago was let go, so it is read again.
      await read('A');
      expect(service.reads, ['A', 'B', 'C', 'D', 'E', 'A']);
      games.dispose();
      expect(await read('C'), isA<PlayerHistoryUnavailable>());
      expect(service.reads.length, 6);
    },
  );

  test(
    'a payload with no comparison is learned once per publication, not once per game',
    () async {
      final explorer = testExplorerRepository();
      final b = await explorer.load(leadGameId);
      final held = await MarketPopulationRepository(
        assets: explorer.assets,
      ).load(b);
      // The committed payload carries no comparison: none, and no sample.
      expect(
        await CalibratedGapService(explorer).read(held),
        isA<GapSlateAbsent>(),
      );
      final service = _AbsentGaps(explorer);
      final gaps = CalibratedGapRepository(service);
      addTearDown(gaps.dispose);
      expect(await gaps.game(held), isA<GapSlateAbsent>());
      expect(await gaps.game(held), isA<GapSlateAbsent>());
      expect(service.reads, 1);
      explorer.invalidatePublication();
      expect(await gaps.game(held), isA<GapSlateAbsent>());
      expect(service.reads, 2);
    },
  );
}
