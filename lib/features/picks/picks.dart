import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../../platform/preferences_service.dart';
import '../reading/game_reading.dart';

/// The side a pick takes on its line. On a yes-or-no prop (a touchdown)
/// over is yes. On a spread or a moneyline the side is a team ([Pick.team]);
/// the total's is over or under.
enum PickSide { over, under }

/// What a pick is on: a player's prop, or one of the game's board lines
/// (owner 2026-09-30: saved picks take spreads, totals and moneylines).
enum PickMarket { prop, spread, total, moneyline }

/// When a pick was made during its game: the live state revision its count
/// came from and the game clock then ("Q3 6:14").
typedef PickLiveAt = ({int stateRevision, String clock});

/// One pick a reader made: one side of one line in one game, with the
/// sims' count for that side when it was picked. Picks run across games;
/// each keeps its game, so the tracker can take the reader back to it and
/// settle it from that game's box score. Win-only: a pick is won, lost,
/// pushed or void, never priced.
@immutable
class Pick {
  const Pick({
    required this.gameId,
    required this.away,
    required this.home,
    required this.propId,
    required this.player,
    required this.words,
    required this.line,
    required this.binary,
    required this.side,
    required this.chance,
    required this.at,
    this.source = PickSource.page,
    this.market = PickMarket.prop,
    this.team,
    this.liveAt,
    this.marketId,
  });

  /// The side [side] of [prop] in [reading] at its book line, with the forecast's chance of it now.
  factory Pick.of(GameReading reading, ReadingProp prop, PickSide side) {
    if (prop.line == null || prop.lean == null) {
      throw StateError('This forecast has no admitted book line.');
    }
    return Pick(
    gameId: reading.gameId,
    away: reading.away,
    home: reading.home,
    propId: prop.id,
    player: prop.player.name,
    words: prop.words,
    line: prop.line!,
    binary: prop.binary,
    side: side,
    chance: side == PickSide.over ? prop.lean!.over : prop.lean!.under,
    at: DateTime.now(),
    marketId: prop.marketId,
  );
  }

  /// One side of the game's board line in [reading]: a spread or moneyline
  /// side is [team]; the total's is [side]. [line] is the spread from the
  /// team's side (−2.5 for the favourite) or the total; it defaults to the
  /// reading's board, and a moneyline has none. [chance] is the side's count
  /// in 100 sims where the caller has it; a moneyline's is the reading's win
  /// count. Without a count the pick says so, never a guess.
  factory Pick.board(
    GameReading reading,
    PickMarket market, {
    String? team,
    PickSide side = PickSide.over,
    double? line,
    int? chance,
  }) {
    assert(market != PickMarket.prop, 'Pick.board is for board lines.');
    final board = reading.game.board;
    final posted = switch (market) {
      PickMarket.spread when board?.spread != null && team != null =>
        board!.favourite == team ? board.spread! : -board.spread!,
      PickMarket.total => board?.total,
      _ => null,
    };
    return Pick(
      gameId: reading.gameId,
      away: reading.away,
      home: reading.home,
      propId: market.name.toUpperCase(),
      player: team ?? '',
      words: switch (market) {
        PickMarket.spread => 'spread',
        PickMarket.total => 'total points',
        _ => 'to win',
      },
      line: market == PickMarket.moneyline ? 0 : (line ?? posted ?? 0),
      binary: false,
      side: market == PickMarket.total ? side : PickSide.over,
      chance:
          chance ??
          (market == PickMarket.moneyline && team != null
              ? reading.game.win[team]
              : null),
      at: DateTime.now(),
      market: market,
      team: team,
    );
  }

  final String gameId, away, home;

  /// The prop's market identity (`SPECIES:playerId`), as the reading and
  /// its settlement key it.
  final String propId;
  final String player, words;
  final double line;
  final bool binary;
  final PickSide side;

  /// The side's count in 100 sims when it was picked; null for a board line
  /// the sims gave no count for.
  final int? chance;
  final DateTime at;
  final PickSource source;

  /// A prop, or a board line; a spread's or moneyline's side is [team].
  final PickMarket market;
  final String? team;

  /// Set when the pick was made while its game was in play: [chance] is
  /// then the live count at that moment, not the count before kickoff.
  final PickLiveAt? liveAt;

  /// The backend market its line is quoted in (`api.line_readouts`, `api.line_settlements` by market and line);
  /// none for a pick saved before the backend named markets.
  final String? marketId;
  bool get board => market != PickMarket.prop;

  /// This pick made now, during its game: [chance] is its count in 100
  /// live sims from the state [at] names.
  Pick pickedLive({int? chance, required PickLiveAt at}) => Pick(
    gameId: gameId,
    away: away,
    home: home,
    propId: propId,
    player: player,
    words: words,
    line: line,
    binary: binary,
    side: side,
    chance: chance,
    at: DateTime.now(),
    source: source,
    market: market,
    team: team,
    liveAt: at,
    marketId: marketId,
  );

  /// This pick as saved from [source] (a ticket the Desk read): the same
  /// line, side and count, so it settles and tracks as any other pick.
  Pick withSource(PickSource source) => Pick(
    gameId: gameId,
    away: away,
    home: home,
    propId: propId,
    player: player,
    words: words,
    line: line,
    binary: binary,
    side: side,
    chance: chance,
    at: at,
    source: source,
    market: market,
    team: team,
    liveAt: liveAt,
    marketId: marketId,
  );

  /// One side per line per game: picking the other side replaces it.
  String get id => '$gameId|$propId';

  /// The side in words: "Over 65.5", "Under 4.5", or "Yes" and "No"; on
  /// the board "KC −2.5", "Over 45.5" or "KC to win".
  String get sideWords => switch (market) {
    PickMarket.spread =>
      '$team ${line == 0 ? 'PK' : '${line > 0 ? '+' : '−'}${_fmt(line.abs())}'}',
    PickMarket.moneyline => '$team to win',
    _ when binary => side == PickSide.over ? 'Yes' : 'No',
    _ => '${side == PickSide.over ? 'Over' : 'Under'} ${_fmt(line)}',
  };

  /// "Jaylen Warren · Under 65.5 rush yards"; on the board "KC −2.5 spread",
  /// "Over 45.5 total points" or "KC to win".
  String get label => switch (market) {
    PickMarket.spread || PickMarket.total => '$sideWords $words',
    PickMarket.moneyline => sideWords,
    _ when binary => '$player · $sideWords, $words',
    _ => '$player · $sideWords $words',
  };

  /// The count it was picked at, in words: "Picked at 54 in 100 sims", or
  /// that the sims gave none.
  String get chanceWords => liveAt != null
      ? atWords
      : chance == null
      ? 'No count in the sims'
      : 'Picked at $chance in 100 sims';

  /// The count at the pick, short: "Picked at 66/100", or for a pick made
  /// during the game "Picked live at Q3 6:14 · 47/100".
  String get atWords => switch (liveAt) {
    final l? => 'Picked live at ${l.clock} · ${chance ?? '—'}/100',
    null when chance == null => 'No count at the pick',
    null => 'Picked at $chance/100',
  };

  Map<String, Object?> toJson() => {
    'gameId': gameId,
    'away': away,
    'home': home,
    'propId': propId,
    'player': player,
    'words': words,
    'line': line,
    'binary': binary,
    'side': side.name,
    'chance': chance,
    'at': at.toUtc().toIso8601String(),
    'source': source.name,
    if (board) 'market': market.name,
    if (team != null) 'team': team,
    if (liveAt case final l?)
      'liveAt': {'stateRevision': l.stateRevision, 'clock': l.clock},
    'marketId': ?marketId,
  };

  static Pick? fromJson(Object? json) {
    if (json is! Map) return null;
    try {
      return Pick(
        gameId: json['gameId'] as String,
        away: json['away'] as String,
        home: json['home'] as String,
        propId: json['propId'] as String,
        player: json['player'] as String,
        words: json['words'] as String,
        line: (json['line'] as num).toDouble(),
        binary: json['binary'] == true,
        side: PickSide.values.byName(json['side'] as String),
        chance: (json['chance'] as num?)?.toInt(),
        at: DateTime.parse(json['at'] as String),
        source: PickSource.values.asNameMap()[json['source']] ?? PickSource.page,
        // A pick saved before board lines has no market: it is a prop.
        market: PickMarket.values.asNameMap()[json['market']] ?? PickMarket.prop,
        team: json['team'] as String?,
        // A pick saved before live picks has none: it was made pregame.
        liveAt: switch (json['liveAt']) {
          {'stateRevision': final int r, 'clock': final String c} => (
            stateRevision: r,
            clock: c,
          ),
          _ => null,
        },
        marketId: json['marketId'] as String?,
      );
    } catch (_) {
      // A damaged pick is skipped; the rest still load.
      return null;
    }
  }
}

/// Where a pick came from: a prop's side on a game page, or a ticket read
/// into legs (the ticket reader, when it is connected).
enum PickSource { page, ticket }

/// A pick's state: open until its game settles, then won, lost, pushed, or
/// void when its player did not play (as books settle it).
enum PickState { open, won, lost, push, voided }

PickState pickState(Pick pick, ReadingSettlement? settlement) {
  if (pick.board) return _boardState(pick, settlement);
  if (settlement == null || !settlement.values.containsKey(pick.propId)) {
    return PickState.open;
  }
  final value = settlement.values[pick.propId];
  if (value == null) return PickState.voided;
  if (value == pick.line) return PickState.push;
  return (value > pick.line) == (pick.side == PickSide.over)
      ? PickState.won
      : PickState.lost;
}

/// A board line settles from the final score: a spread by the team's margin
/// plus its line (more than nothing wins, nothing pushes), the total by the
/// points against the line, a moneyline by who won (a tie pushes). Win-only:
/// won or lost, never priced.
PickState _boardState(Pick pick, ReadingSettlement? settlement) {
  if (settlement == null) return PickState.open;
  final home = settlement.home, away = settlement.away;
  if (pick.market == PickMarket.total) {
    final points = (home + away).toDouble();
    if (points == pick.line) return PickState.push;
    return (points > pick.line) == (pick.side == PickSide.over)
        ? PickState.won
        : PickState.lost;
  }
  final team = pick.team;
  if (team != pick.home && team != pick.away) return PickState.voided;
  final margin = (team == pick.home ? home - away : away - home).toDouble();
  final score = pick.market == PickMarket.spread ? margin + pick.line : margin;
  return score > 0
      ? PickState.won
      : score == 0
      ? PickState.push
      : PickState.lost;
}

/// The reader's picks, on this device, in the order they were made. They are
/// the reader's own record: separate from identity, and never read by a
/// forecast.
class ReaderPicks extends ChangeNotifier {
  ReaderPicks({PreferencesService? preferences})
    : _store = preferences ?? const LocalPreferencesService() {
    try {
      final saved = jsonDecode(_store.read(storageKey) ?? '[]');
      if (saved is List) {
        for (final json in saved) {
          if (Pick.fromJson(json) case final pick?) _picks[pick.id] = pick;
        }
      }
    } catch (_) {
      // Damaged storage does not keep the reader from picking again.
    }
  }
  static const storageKey = 'quantlay.picks.v1';
  final PreferencesService _store;
  final _picks = <String, Pick>{};
  String? persistenceError;

  List<Pick> get all => List.unmodifiable(_picks.values);
  bool get isEmpty => _picks.isEmpty;
  Pick? of(String gameId, String propId) => _picks['$gameId|$propId'];

  /// Adds [pick], replacing the other side of its line if it was picked.
  void pick(Pick pick) {
    _picks.remove(pick.id);
    _picks[pick.id] = pick;
    _save();
  }

  void remove(String id) {
    if (_picks.remove(id) != null) _save();
  }

  void _save() {
    final saved = _store.write(
      storageKey,
      jsonEncode([for (final pick in _picks.values) pick.toJson()]),
    );
    persistenceError = saved
        ? null
        : 'Your picks are here for now, but this browser could not save them for next time.';
    notifyListeners();
  }
}

class PicksScope extends InheritedNotifier<ReaderPicks> {
  const PicksScope({
    super.key,
    required ReaderPicks picks,
    required super.child,
  }) : super(notifier: picks);
  static ReaderPicks? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PicksScope>()?.notifier;
}

/// How a page opens the reader's picks (the tracker the shell owns), so a
/// page's own controls, the conversation's add button among them, can reach
/// it without knowing the shell.
class PicksLauncher extends InheritedWidget {
  const PicksLauncher({super.key, required this.open, required super.child});
  final VoidCallback open;
  static VoidCallback? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PicksLauncher>()?.open;
  @override
  bool updateShouldNotify(PicksLauncher old) => open != old.open;
}

String _fmt(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
