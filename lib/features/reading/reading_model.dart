import '../week_analysis/week_analysis.dart';
import 'package:flutter/foundation.dart';

import '../explorer/explorer_controller.dart';
import '../loading/load_model.dart';
import 'game_reading.dart';
import 'game_reading_repository.dart';

/// The game page's tabs: the players, after the teams, hold each player's
/// page (owner 2026-09-29).
enum GameTab {
  overview('Overview'),
  props('Props'),

  /// How the game might go and each side against the other, one tab (owner
  /// 2026-10-15: Flow and Teams "feel like they can be one tab").
  matchup('Matchup'),
  players('Players'),

  /// The Desk's write-up of the game (owner 2026-09-30: "move this week page
  /// to a tab call it the read … after player").
  read('Report');

  const GameTab(this.label);
  final String label;

  /// The tab's label on a game in play: the Overview becomes the Live tab
  /// until the final, when the settled Overview returns (owner 2026-09-30).
  String labelFor({required bool live}) =>
      this == overview && live ? 'Live' : label;
}

/// The game page's view model: the reading of the game the explorer holds,
/// and the reader's choices on the page (the view, the prop in focus). The
/// choices are the reader's data, so they live here, above the widgets that
/// show them; a widget keeps only its own looks (pressed, expanded).
class GameReadingModel extends ChangeNotifier {
  GameReadingModel({
    required this.explorer,
    required this.repository,
    this.reads,
  }) {
    explorer.addListener(_explorerChanged);
    _explorerChanged();
  }
  final ExplorerController explorer;
  final GameReadingRepository repository;

  /// The week's analyses, where each game's read is written.
  final WeekAnalysisRepository? reads;

  LoadModel<GameReading>? _reading;
  String? _key;
  bool _disposed = false;
  int? _propsCount;
  int? get propsCount => _propsCount ?? _reading?.value?.propsCount;
  Future<GameReading>? _propsLoad;

  Future<GameReading> ensureProps() {
    final existing = _propsLoad;
    if (existing != null) return existing;
    final holder = _reading;
    final current = holder?.value;
    if (holder == null || current == null) {
      return Future.error(StateError('The forecast summary is not ready.'));
    }
    if (current.propsLoaded) return Future.value(current);
    final key = _key;
    final future = repository.loadProps(current).then((full) {
      if (!_disposed && _key == key && identical(_reading, holder)) {
        holder.publish('props:${current.propsRef!.key}', full);
        _propsCount = full.propsCount;
        notifyListeners();
      }
      return full;
    });
    _propsLoad = future;
    future.then<void>((_) {}, onError: (Object _) {
      if (identical(_propsLoad, future)) _propsLoad = null;
    });
    return future;
  }

  /// The read of the explorer's game, for the forecast it shows.
  LoadModel<GameReading>? get reading => _reading;

  GameTab tab = GameTab.overview;

  /// The prop the reader opened (its market identity), on this game.
  String? propId;

  /// The report version the reader chose on the Report tab (`q1`, `half`,
  /// `q3`, `final`, or `pregame`); none is the newest the Desk has written.
  String? reportAsOf;

  String get gameId => explorer.requestedGameId;

  void _explorerChanged() {
    final id = explorer.requestedGameId;
    if (id.isEmpty || !explorer.forecastSourceReady) {
      // A pending or rejected source cannot keep the previous prediction
      // beneath the next game's header, or accept its late Props response.
      if (_reading != null || _propsCount != null) {
        _reading?.dispose();
        _reading = null;
        _propsCount = null;
        _propsLoad = null;
        notifyListeners();
      }
      return;
    }
    final member = explorer.requestedForecastDigest;
    final digest = member == null || member.isEmpty ? null : member;
    final key = '$id|${digest ?? ''}';
    if (key == _key && _reading != null) return;
    final sameGame = _key?.split('|').first == id;
    _key = key;
    _propsCount = null;
    _propsLoad = null;
    repository.propCount(id, forecastDigest: digest).then((count) {
      if (_disposed || !explorer.forecastSourceReady || explorer.requestedGameId != id ||
          _key != key || count == _propsCount) {
        return;
      }
      _propsCount = count;
      notifyListeners();
    }, onError: (Object _) {});
    _reading?.dispose();
    _reading = LoadModel<GameReading>(
      ({required bool retry}) =>
          repository.load(id, forecastDigest: digest, retry: retry),
    );
    // Another game opens on its overview (or the tab it was opened on),
    // with no prop in view.
    if (!sameGame) {
      propId = null;
      reportAsOf = null;
      tab = _openOn ?? GameTab.overview;
      _openOn = null;
    }
    notifyListeners();
  }

  /// The tab the next game opens on, when it is opened from outside the
  /// page (the guided demo's steps).
  GameTab? _openOn;

  /// [gameId] on [tab]: at once when it is the page's game, else as it
  /// arrives.
  void openOn(String gameId, GameTab tab) {
    if (gameId == explorer.requestedGameId && _key != null) {
      show(tab);
    } else {
      _openOn = tab;
    }
  }

  /// The published week moved on: read again.
  void refresh() {
    repository.invalidate();
    _key = null;
    _explorerChanged();
  }

  void show(GameTab next) {
    if (tab == next) return;
    tab = next;
    notifyListeners();
  }

  /// The reader chose a version of the game's report.
  void chooseReport(String? asOf) {
    if (reportAsOf == asOf) return;
    reportAsOf = asOf;
    notifyListeners();
  }

  void openProp(String? id) {
    if (propId == id) return;
    propId = id;
    notifyListeners();
  }

  /// A What if… asked from outside the page (the landing's "Run your
  /// script", its footer): the page opens the sheet on that game's featured
  /// prop once its reading is here, and drops the ask if the reading cannot
  /// come. A null game means the game the page is on.
  bool get whatIfAsked => _whatIfAsked;
  bool _whatIfAsked = false;
  String? _whatIfGame;

  void askWhatIf({String? gameId}) {
    _whatIfAsked = true;
    _whatIfGame = gameId;
    notifyListeners();
  }

  /// True once, for the reading the ask was for.
  bool takeWhatIf(GameReading reading) {
    if (!_whatIfAsked) return false;
    if (_whatIfGame != null && reading.gameId != _whatIfGame) return false;
    _whatIfAsked = false;
    _whatIfGame = null;
    return true;
  }

  /// The reading the ask waited for cannot come.
  void dropWhatIf() {
    _whatIfAsked = false;
    _whatIfGame = null;
  }

  /// A prop asked for from outside the page (the week's finder): the page
  /// opens its group and the prop once that game's reading is here.
  String? get askedProp => _askedProp;
  String? _askedProp, _askedPropGame;

  void askProp({required String gameId, required String propId}) {
    _askedProp = propId;
    _askedPropGame = gameId;
    notifyListeners();
  }

  /// The asked prop, once, for the reading it was asked on.
  String? takeProp(GameReading reading) {
    if (_askedProp == null || reading.gameId != _askedPropGame) return null;
    final id = _askedProp;
    _askedProp = null;
    _askedPropGame = null;
    return id;
  }

  @override
  void dispose() {
    _disposed = true;
    explorer.removeListener(_explorerChanged);
    _reading?.dispose();
    super.dispose();
  }
}
