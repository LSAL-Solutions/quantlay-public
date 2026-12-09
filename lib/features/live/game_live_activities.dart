import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../platform/apple_surfaces.dart';
import 'espn_game_sheet.dart';

/// A game followed on the Lock Screen and in the Dynamic Island (owner 2026-10-16, the iOS features: "the Live
/// Activity for live games"). The reader starts it from the game's live box score. While the app runs, ESPN is read
/// every [every] for each game followed and its activity moves with it, Quantlay's live count for who wins beside the
/// score ([count]); at the final the activity ends, the final left on the Lock Screen a while. With the app closed
/// nothing reads the game until the backend pushes, so a score left alone goes stale and the Lock Screen says so.
class GameLiveActivities extends ChangeNotifier {
  GameLiveActivities({
    this.every = const Duration(seconds: 30),
    Future<EspnGameSheet?> Function(String gameId)? read,
  }) : _read = read ?? EspnGameSource.sheetFor;

  /// The app's: one Lock Screen, one set of games on it.
  static final shared = GameLiveActivities();

  final Duration every;
  final Future<EspnGameSheet?> Function(String gameId) _read;

  /// Quantlay's live count for a game's home side, in 100, where the app has one.
  int? Function(String gameId) count = _none;
  static int? _none(String _) => null;

  final _followed = <String>{};
  Timer? _timer;

  bool following(String gameId) => _followed.contains(gameId);

  /// The games still on the Lock Screen from before the app last closed, kept current again; [count] is the app's
  /// live count, wired once.
  Future<void> restore({int? Function(String gameId)? count}) async {
    if (count != null) this.count = count;
    _followed
      ..clear()
      ..addAll(await AppleSurfaces.followed());
    _schedule();
    notifyListeners();
  }

  /// Puts [gameId] on the Lock Screen as [sheet] tells it; false where iOS would not (Live Activities off).
  Future<bool> follow(String gameId, EspnGameSheet sheet) async {
    final on = await AppleSurfaces.call('follow', _payload(gameId, sheet));
    if (on) {
      _followed.add(gameId);
      _schedule();
      notifyListeners();
    }
    return on;
  }

  /// Takes [gameId] off the Lock Screen at once.
  Future<void> unfollow(String gameId) async {
    await AppleSurfaces.call('unfollow', {'gameId': gameId});
    _followed.remove(gameId);
    _schedule();
    notifyListeners();
  }

  /// Reads each game followed once: its activity moves to the new score, or ends at the final. A game the reader
  /// swiped off the Lock Screen is let go.
  @visibleForTesting
  Future<void> tick() async {
    for (final id in [..._followed]) {
      final sheet = await _read(id);
      if (sheet == null) continue;
      final kept = await AppleSurfaces.call(
        sheet.over ? 'end' : 'update',
        _payload(id, sheet),
      );
      if (sheet.over || !kept) _followed.remove(id);
    }
    _schedule();
    notifyListeners();
  }

  void _schedule() {
    if (_followed.isEmpty) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(every, (_) => tick());
    }
  }

  Map<String, Object?> _payload(String gameId, EspnGameSheet s) => {
    'attributes': {
      'gameId': gameId,
      'away': AppleSurfaces.team(s.away.code),
      'home': AppleSurfaces.team(s.home.code),
      'palette': AppleSurfaces.palette(),
    },
    'state': {
      'awayScore': s.away.score ?? 0,
      'homeScore': s.home.score ?? 0,
      'detail': s.detail ?? (s.over ? 'Final' : ''),
      'state': s.state,
      'possession': s.possession?.code,
      'homeWin': count(gameId),
      'lastPlay': s.lastPlay,
    },
  };

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
