import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import '../explorer/explorer_bundle.dart' show grouped;
import '../../platform/boot_diagnostics.dart';
import '../../platform/boot_trail.dart';
import '../../platform/main_thread_decode.dart';
import '../../platform/performance_trace.dart';

/// What one game's recorded player history read gave. A read never throws:
/// a failure is one of these answers.
sealed class PlayerHistoryRead {
  const PlayerHistoryRead();
}

/// The game's recorded entry, verbatim from the combined history
/// (scripts/split_player_history.mjs), checked against its index.
final class PlayerHistoryGame extends PlayerHistoryRead {
  const PlayerHistoryGame(this.game);
  final Map<String, dynamic> game;
}

/// No entry is recorded for this saved forecast and recorded source: the
/// history is not linked to the game. Nothing failed and nothing is empty.
final class PlayerHistoryUnlinked extends PlayerHistoryRead {
  const PlayerHistoryUnlinked();
}

/// The entry could not be read or did not pass its checks.
final class PlayerHistoryUnavailable extends PlayerHistoryRead {
  const PlayerHistoryUnavailable(this.reason);
  final String reason;
}

/// Reads one game's recorded player history: the small index, then that
/// game's own file (under 100 KB), never the combined history, which is past
/// a phone's main-thread limit ([MainThreadDecode]). It keeps nothing between
/// reads; [PlayerHistoryRepository] keeps what was read.
class PlayerHistoryService {
  const PlayerHistoryService(this.assets);
  final AssetBundle assets;
  static const folder = 'assets/homepage/player_history';
  static final _digest = RegExp(r'^[a-f0-9]{64}$');

  /// The entry for [gameId] at the saved forecast [forecastDigest] and the
  /// recorded source [sourceSha256]. A read whose owner has let it go
  /// ([released]) stops before its decode.
  Future<PlayerHistoryRead> read(
    String gameId, {
    required String forecastDigest,
    required String sourceSha256,
    bool Function()? released,
  }) async {
    try {
      final index = decodeJson(
        await assets.loadString('$folder/index.json'),
        what: 'player history index',
      );
      if (index is! Map ||
          index['object'] != 'QuantlayPlayerHistoryGamesIndexV1' ||
          index['history'] != 'QuantlayPlayerHistoryV1' ||
          index['games'] is! List) {
        return const PlayerHistoryUnavailable('Unknown player history index.');
      }
      if (jsonEncode((index['quantiles'] as Map?)?['levels']) !=
          '[0.1,0.25,0.5,0.75,0.9]') {
        return const PlayerHistoryUnavailable(
          'Unknown historical quantile convention.',
        );
      }
      // The combined history's own selection: this game, at this saved
      // forecast and this recorded source, exactly once.
      final rows = [
        for (final row in index['games'] as List)
          if (row is Map &&
              row['gameId'] == gameId &&
              row['forecastDigest'] == forecastDigest &&
              row['sourceSha256'] == sourceSha256)
            row,
      ];
      if (rows.length != 1) return const PlayerHistoryUnlinked();
      final hash = rows.single['sha256'], length = rows.single['bytes'];
      if (rows.single['path'] != '$gameId.json' ||
          hash is! String ||
          !_digest.hasMatch(hash) ||
          length is! int ||
          length <= 0) {
        return const PlayerHistoryUnavailable(
          'Unsealed player history address.',
        );
      }
      final data = await traceAsync(
        'player.history.read',
        () => assets.load('$folder/$gameId.json'),
        identity: gameId,
      );
      if (released?.call() ?? false) {
        return const PlayerHistoryUnavailable('Player history released.');
      }
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      if (bytes.length != length ||
          sha256.convert(bytes).toString() != hash) {
        return const PlayerHistoryUnavailable(
          'Player history source check failed.',
        );
      }
      // The size goes down before the decode, where a phone is most likely
      // to die, so a kill there still leaves it behind.
      bootTrail(
        'player history $gameId: ${grouped(bytes.length)} bytes, decoding',
      );
      final game = traceSync(
        'player.history.decode',
        () => decodeJson(utf8.decode(bytes), what: 'player history $gameId'),
        bytes: bytes.lengthInBytes,
      );
      if (game is! Map<String, dynamic> ||
          game['gameId'] != gameId ||
          game['forecastDigest'] != forecastDigest ||
          game['sourceSha256'] != sourceSha256 ||
          game['players'] is! List) {
        return const PlayerHistoryUnavailable(
          'Player history identity changed.',
        );
      }
      bootTrail(
        'player history $gameId: '
        '${grouped((game['players'] as List).length)} players',
      );
      return PlayerHistoryGame(game);
    } catch (error) {
      return PlayerHistoryUnavailable(
        error is FormatException ? error.message : '$error',
      );
    }
  }
}

/// The page's one source of recorded player history. Each game is read once
/// through [service] and kept while it is among the games read last: two on
/// a phone, four elsewhere, never the week. Every player sheet of a game
/// reads the same kept entry.
class PlayerHistoryRepository {
  PlayerHistoryRepository(this.service);
  final PlayerHistoryService service;

  /// The games kept after their read.
  static int get kept => MainThreadDecode.limited ? 2 : 4;

  /// Least recently read first, so the oldest goes first.
  final _games = <String, PlayerHistoryGame>{};
  final _pending = <String, Future<PlayerHistoryRead>>{};
  late final _holder = 'player history ${identityHashCode(this)}';
  bool _disposed = false;

  Future<PlayerHistoryRead> game(
    String gameId, {
    required String forecastDigest,
    required String sourceSha256,
  }) {
    if (_disposed) {
      return Future.value(
        const PlayerHistoryUnavailable('Player history released.'),
      );
    }
    final key = '$gameId|$forecastDigest|$sourceSha256';
    final held = _games.remove(key);
    if (held != null) {
      _games[key] = held;
      return Future.value(held);
    }
    return _pending.putIfAbsent(key, () async {
      try {
        final read = await service.read(
          gameId,
          forecastDigest: forecastDigest,
          sourceSha256: sourceSha256,
          released: () => _disposed,
        );
        if (_disposed) {
          return const PlayerHistoryUnavailable('Player history released.');
        }
        if (read is PlayerHistoryGame) {
          _games[key] = read;
          while (_games.length > kept) {
            _games.remove(_games.keys.first);
          }
          // What stays kept, as counts for the page's gauge.
          BootHeld.report(_holder, 'player history ${_games.length} games');
        }
        return read;
      } finally {
        _pending.remove(key);
      }
    });
  }

  /// Lets every kept game go. A read still in flight stops before its
  /// decode, keeps nothing and answers as released.
  void dispose() {
    _disposed = true;
    _games.clear();
    _pending.clear();
    BootHeld.report(_holder, null);
  }
}
