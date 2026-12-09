import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../backend/backend_week.dart';
import '../explorer/explorer_bundle.dart';
import '../forecasts/current_forecasts.dart';
import '../forecasts/product_completion.dart';

void _need(bool value, String why) {
  if (!value) throw FormatException('Published week: $why');
}

Map<String, dynamic> _map(Object? value) {
  _need(value is Map, 'expected record');
  return Map<String, dynamic>.from(value as Map);
}


class CoupledMatchup {
  CoupledMatchup._(this.data, this.game);
  final Map<String, dynamic> data;
  final ScheduleGame game;
  String get gameId => game.gameId;
  int get rank => data['rank'];
  double get score => (data['score'] as num).toDouble();
  List<Map<String, dynamic>> get directions => [
    for (final d in data['directions']) _map(d),
  ];
}

/// Display authority only. Probability worlds retain their existing admission
/// contract, weights, versions and uncertainty intervals.
class PublishedWeek {
  PublishedWeek._(
    this.data,
    this.digest,
    this.ranking,
    this.forecasts,
    this.completions,
  );
  final Map<String, dynamic> data;

  final String digest;
  final List<CoupledMatchup> ranking;
  final Map<String, CurrentForecast> forecasts;
  final ProductRunCompletions? completions;
  int get season => data['season'];
  int get week => data['week'];
  DateTime get issue => DateTime.parse(data['issueAt']);
  CoupledMatchup get featured => ranking.first;

  /// The game the week leads with: the coupling ranking's winner (version 1),
  /// else the week's own featured game (version 2).
  String get featuredGameId =>
      ranking.isNotEmpty ? ranking.first.gameId : data['featured'] as String;

  /// Where each of the week's games is played, by game (its stadium's name).
  Map<String, String> get stadiums => {
    for (final g in data['games'] as List)
      if ((g as Map)['stadium'] case final String stadium) g['gameId'] as String: stadium,
  };

  /// The week's games, in the published order.
  List<String> get gameIds => [
    for (final g in data['games'] as List) (g as Map)['gameId'] as String,
  ];
  List<ExplorerMember> get members => [
    for (final g in data['games'])
      ExplorerMember.scheduled(
        ScheduleGame.fromJson(_map(g)),
        currentMatchup: true,
      ),
  ];
  bool contains(String? id) => ranking.isNotEmpty
      ? ranking.any((m) => m.gameId == id)
      : gameIds.contains(id);
  CoupledMatchup? matchup(String? id) =>
      ranking.where((m) => m.gameId == id).firstOrNull;
  Map<String, dynamic>? completion(String id) =>
      completions?.runs.where((r) => r['gameId'] == id).firstOrNull;

  /// A week as the backend serves it (`BackendWeekRepository`): its identity, its games and the game it leads with,
  /// named by [digest] (what changed when it changes). No sealed assets, coupling ranking or saved worlds.
  factory PublishedWeek.of(Map<String, dynamic> data, String digest) {
    admitWeekV2(data);
    return PublishedWeek._(Map.unmodifiable(data), digest, const [], const {}, null);
  }

  /// A version-2 published week (QuantlayPublishedWeekV2): its identity, its
  /// games (each of this season and week, addressed by its own teams, once)
  /// and a featured game among them.
  static void admitWeekV2(Map<String, dynamic> d) {
    _need(
      d['season'] is int &&
          d['week'] is int &&
          d['week'] > 0 &&
          d['issueAt'] is String &&
          d['games'] is List,
      'week identity',
    );
    final ids = <String>{};
    for (final raw in d['games'] as List) {
      final g = ScheduleGame.fromJson(_map(raw));
      _need(
        g.season == d['season'] &&
            g.week == d['week'] &&
            g.gameId ==
                '${g.season}_${g.week.toString().padLeft(2, '0')}_${g.awayCode}_${g.homeCode}' &&
            ids.add(g.gameId),
        'week game identity',
      );
    }
    _need(ids.isNotEmpty && ids.contains(d['featured']), 'featured game');
  }

}

typedef WeekWatch = Future<Future<void> Function()> Function(
  VoidCallback changed,
  ValueChanged<bool> connected,
);

/// Where the week the site shows comes from: the backend in the running site (`BackendWeekRepository`).
abstract interface class PublishedWeekRepository {
  /// The week now: its games and the one it leads with.
  Future<PublishedWeek> load();

  /// How the controller hears that the week may have changed (a hint: it reads again); none, and it reads again on
  /// its fallback timer.
  WeekWatch? get watch;
}

class PublishedWeekController extends ChangeNotifier
    with WidgetsBindingObserver {
  PublishedWeekController({PublishedWeekRepository? repository})
    : repository = repository ?? BackendWeekRepository();
  final PublishedWeekRepository repository;
  PublishedWeek? value;
  Object? error;
  bool refreshing = false, _disposed = false;
  Timer? _timer;
  Duration _interval = const Duration(seconds: 60);
  bool _started = false, _connected = false, _watchStarting = false;
  bool _refreshPending = false;
  int _watchGeneration = 0;
  Future<void> Function()? _stopWatching;
  String? selectedGameId;
  bool selectionPinned = false;
  PublishedWeek? _pinnedWeek;
  PublishedWeek? weekForGame(String? game) => value?.contains(game) == true
      ? value
      : _pinnedWeek?.contains(game) == true
      ? _pinnedWeek
      : null;

  void start({Duration interval = const Duration(seconds: 60)}) {
    if (_disposed) return;
    if (!_started) WidgetsBinding.instance.addObserver(this);
    _started = true;
    _interval = interval;
    _updateFallback();
    _listen();
    refresh();
  }

  void _updateFallback() {
    _timer?.cancel();
    _timer = null;
    if (!_disposed && !_connected) {
      _timer = Timer.periodic(_interval, (_) {
        _listen();
        refresh();
      });
    }
  }

  Future<void> _listen() async {
    final watch = repository.watch;
    if (watch == null || _watchStarting || _stopWatching != null || _disposed) {
      return;
    }
    _watchStarting = true;
    final generation = ++_watchGeneration;
    bool current() => !_disposed && generation == _watchGeneration;
    try {
      final stop = await watch(
        () { if (current()) refresh(); },
        (connected) {
          if (!current()) return;
          _connected = connected;
          _updateFallback();
        },
      );
      if (current()) {
        _stopWatching = stop;
      } else {
        await stop();
      }
    } catch (_) {
      if (current()) {
        _connected = false;
        _updateFallback();
      }
    } finally {
      _watchStarting = false;
    }
  }

  void select(String id, {bool pinned = true}) {
    selectedGameId = id;
    selectionPinned = pinned;
    notifyListeners();
  }

  Future<void> refresh() async {
    if (_disposed) return;
    if (refreshing) {
      _refreshPending = true;
      return;
    }
    refreshing = true;
    try {
      final next = await repository.load();
      if (_disposed) return;
      if (selectionPinned &&
          value?.contains(selectedGameId) == true &&
          !next.contains(selectedGameId)) {
        _pinnedWeek = value;
      }
      value = next;
      error = null;
      if (!selectionPinned) selectedGameId = next.featuredGameId;
    } catch (e) {
      if (!_disposed) error = e;
    } finally {
      refreshing = false;
      if (!_disposed) notifyListeners();
      if (_refreshPending && !_disposed) {
        _refreshPending = false;
        unawaited(refresh());
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  @override
  void dispose() {
    _disposed = true;
    _watchGeneration++;
    _timer?.cancel();
    final stop = _stopWatching;
    if (stop != null) {
      unawaited(stop().catchError((Object _) {}));
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

/// Updates data in mounted rooms while preserving the presentation and selection.
class PublishedWeekScope extends InheritedNotifier<PublishedWeekController> {
  const PublishedWeekScope({
    super.key,
    required PublishedWeekController? controller,
    required super.child,
  }) : super(notifier: controller);
  static PublishedWeek? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<PublishedWeekScope>()
      ?.notifier
      ?.value;
}
