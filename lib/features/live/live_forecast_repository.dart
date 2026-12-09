import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../platform/quantlay_datastore.dart';
import '../../backend/backend_live.dart';
import 'live_game.dart';

typedef LiveEditionWatch = Future<Future<void> Function()> Function(
  String gameId,
  VoidCallback changed,
  ValueChanged<bool> connected,
);

/// Each game's current live forecast, as the feed's entry for it (`BackendLiveEditions`): read when a page asks for
/// the game, and again when the game's topic (`game:<id>`) says a live forecast was published. Only requested games
/// are subscribed.
class LiveForecastRepository extends ChangeNotifier {
  LiveForecastRepository({this.datastore, this.watch, BackendLiveEditions? editions})
    : _backend = editions ?? BackendLiveEditions(datastore: datastore);
  final Future<SupabaseClient>? datastore;
  final LiveEditionWatch? watch;
  final BackendLiveEditions _backend;
  final editions = <String, LiveGameState>{};
  final _wanted = <String>{};
  final _reading = <String, Future<void>>{};
  final _refreshAgain = <String>{};
  final _stops = <String, Future<void> Function()>{};
  final _connected = <String>{};
  bool _disposed = false;
  static const maxGames = 32;
  Future<SupabaseClient> get _client => datastore ?? QuantlayDatastore.client();

  void want(String gameId) {
    if (_disposed ||
        !RegExp(r'^\d{4}_\d{2}_[A-Z0-9]{2,3}_[A-Z0-9]{2,3}$')
            .hasMatch(gameId)) {
      return;
    }
    if (_wanted.contains(gameId)) return;
    _wanted.add(gameId);
    if (_wanted.length > maxGames) {
      final first = _wanted.first;
      _wanted.remove(first);
      editions.remove(first);
      _connected.remove(first);
      _refreshAgain.remove(first);
      final stop = _stops.remove(first);
      if (stop != null) unawaited(stop().catchError((Object _) {}));
    }
    scheduleMicrotask(() async {
      if (_disposed || !_wanted.contains(gameId)) return;
      unawaited(refresh(gameId));
      try {
        final stop = await (watch ?? _watch)(
          gameId,
          () => unawaited(refresh(gameId)),
          (joined) {
            if (joined) {
              _connected.add(gameId);
            } else {
              _connected.remove(gameId);
            }
          },
        );
        if (_disposed || !_wanted.contains(gameId)) {
          await stop();
        } else {
          _stops[gameId] = stop;
        }
      } catch (_) {
        /* Existing visible-page feed refresh retries disconnected pointers. */
      }
    });
  }

  Future<void> refresh(String gameId) {
    if (_disposed || !_wanted.contains(gameId)) return Future.value();
    final pending = _reading[gameId];
    if (pending != null) {
      _refreshAgain.add(gameId);
      return pending;
    }
    return _reading[gameId] = _readUntilCurrent(gameId);
  }

  Future<void> _readUntilCurrent(String gameId) async {
    try {
      do {
        _refreshAgain.remove(gameId);
        await _read(gameId);
      } while (!_disposed &&
          _wanted.contains(gameId) &&
          _refreshAgain.remove(gameId));
    } finally {
      _reading.remove(gameId);
    }
  }

  void refreshDisconnected() {
    for (final game in _wanted.where((g) => !_connected.contains(g))) {
      unawaited(refresh(game));
    }
  }

  Future<void> _read(String gameId) async {
    try {
      final next = await _backend.current(gameId);
      if (_disposed || !_wanted.contains(gameId)) return;
      final old = editions[gameId];
      if (next != null &&
          old?.editionRevision != null &&
          next.editionRevision! < old!.editionRevision!) {
        return;
      }
      if (next?.summaryIdentity == old?.summaryIdentity) {
        // Rejoin/catch-up also retries a failed body for this exact pointer.
        if (next != null) notifyListeners();
        return;
      }
      if (next == null) {
        editions.remove(gameId);
      } else {
        editions[gameId] = next;
      }
      notifyListeners();
    } catch (_) {
      // A failed read never substitutes a different forecast.
    }
  }

  Future<Future<void> Function()> _watch(
    String gameId,
    VoidCallback changed,
    ValueChanged<bool> connected,
  ) async {
    final db = await _client;
    var stopped = false;
    final channel = db.channel('game:$gameId')
      ..onBroadcast(
        event: 'forecast',
        callback: (_) {
          if (!stopped) changed();
        },
      )
      ..subscribe((status, [_]) {
        if (stopped) return;
        final joined = status == RealtimeSubscribeStatus.subscribed;
        connected(joined);
        if (joined) changed();
      });
    return () async {
      if (stopped) return;
      stopped = true;
      await db.removeChannel(channel);
    };
  }

  @override
  void dispose() {
    _disposed = true;
    for (final stop in _stops.values) {
      unawaited(stop().catchError((Object _) {}));
    }
    _stops.clear();
    super.dispose();
  }
}
