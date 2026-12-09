/// A line the Desk proposed to track (`LineTracker` part), accepted into the
/// reader's Saved picks on this device: a player prop's side (settled from
/// the box score) or one of the game's board lines, a spread, a total or a
/// moneyline (settled from the final score; owner 2026-09-30).
library;

import 'package:flutter/material.dart';

import '../account/season_pass_sheet.dart';
import '../live/game_result.dart';
import '../live/live_counts.dart';
import '../live/live_feed.dart';
import '../live/live_now.dart';
import '../picks/picks.dart';
import '../reading/game_reading.dart';
import '../reading/game_reading_repository.dart';
import 'elements/line_tracker.dart';

const _board = {'spread', 'total', 'moneyline'};

double? _num(Object? v) => v is num ? v.toDouble() : null;

/// A spread's number as the books write it: "−2.5", "+3", "PK".
String _spread(double line) {
  if (line == 0) return 'PK';
  final n = line.abs();
  final words = n == n.roundToDouble()
      ? n.toStringAsFixed(0)
      : n.toStringAsFixed(1);
  return '${line > 0 ? '+' : '−'}$words';
}

/// The part's props as the card's line.
TrackedLine trackedLineOf(Map<String, Object?> p, {bool accepted = false}) {
  final market = '${p['market'] ?? ''}';
  final words = p['words'] as String?;
  final player = p['player'] as String?;
  final side = '${p['side'] ?? ''}';
  final line = _num(p['line']);
  final posted = _num(p['posted']);
  final board = _boardMarket(p);
  // A board line in the books' words: the total's side and number, a
  // spread's team with its number, a winner's team.
  final (what, sideWords, shown) = switch (board) {
    PickMarket.total => (
      'Total points',
      side.toLowerCase() == 'under' ? 'Under' : 'Over',
      line,
    ),
    PickMarket.spread => (
      words ?? 'Spread',
      line == null
          ? side.toUpperCase()
          : '${side.toUpperCase()} ${_spread(line)}',
      null,
    ),
    PickMarket.moneyline => (words ?? '${side.toUpperCase()} to win', '', null),
    _ => (
      [?player, words ?? market].join(' '),
      switch (side.toLowerCase()) {
        'over' => 'Over',
        'under' => 'Under',
        _ => side,
      },
      line,
    ),
  };
  final moved = line != null && posted != null && line != posted;
  return TrackedLine(
    id: '${p['id'] ?? market}',
    gameId: '${p['game_id'] ?? ''}',
    gameLabel: '${p['game_label'] ?? ''}',
    market: what,
    side: sideWords,
    line: shown,
    status: switch ('${p['status'] ?? 'proposed'}') {
      'saved' => TrackedLineStatus.saved,
      'moved' => TrackedLineStatus.moved,
      'kickoff' => TrackedLineStatus.kickoff,
      'won' => TrackedLineStatus.won,
      'lost' => TrackedLineStatus.lost,
      'push' => TrackedLineStatus.push,
      'void' || 'voided' => TrackedLineStatus.voided,
      _ => accepted ? TrackedLineStatus.saved : TrackedLineStatus.proposed,
    },
    savedLine: moved ? line : null,
    currentLine: moved ? posted : null,
  );
}

/// Why Accept is off for this line, or null when it can be saved.
String? trackBlocked(Map<String, Object?> p) {
  final market = '${p['market'] ?? ''}'.toLowerCase();
  final side = '${p['side'] ?? ''}'.toLowerCase();
  if (_board.contains(market)) {
    if (market == 'total' && side != 'over' && side != 'under') {
      return 'This side can’t be saved.';
    }
    if (market != 'total' && side.isEmpty) return 'This side can’t be saved.';
    if (market == 'spread' && _num(p['line']) == null) {
      return 'This spread has no line to save.';
    }
    return null;
  }
  if (!market.contains(':')) return 'This line isn’t a player prop.';
  if (side != 'over' && side != 'under') return 'This side can’t be saved.';
  return null;
}

/// The board market a tracked line is on, or null for a prop.
PickMarket? _boardMarket(Map<String, Object?> p) =>
    switch ('${p['market'] ?? ''}'.toLowerCase()) {
      'spread' => PickMarket.spread,
      'total' => PickMarket.total,
      'moneyline' => PickMarket.moneyline,
      _ => null,
    };

/// Whether the line is already among the reader's picks.
bool isTracked(BuildContext context, Map<String, Object?> p) {
  final board = _boardMarket(p);
  final pick = PicksScope.maybeOf(context)?.of(
    '${p['game_id'] ?? ''}',
    board?.name.toUpperCase() ?? '${p['market'] ?? ''}',
  );
  if (pick == null) return false;
  final side = '${p['side'] ?? ''}';
  final line = _num(p['line']);
  if (board != null) {
    return (board == PickMarket.total
            ? pick.side.name == side.toLowerCase()
            : pick.team == side.toUpperCase()) &&
        (board == PickMarket.moneyline || line == null || pick.line == line);
  }
  return pick.side.name == side.toLowerCase() &&
      (line == null || pick.line == line);
}

/// Saves the line as a pick. Null when saved (or when the Season Pass sheet
/// took over), else the reason in the reader's words.
Future<String?> acceptTrackedLine(
  BuildContext context,
  Map<String, Object?> p,
  GameReadingRepository readings, {
  PickSource source = PickSource.page,
  bool passChecked = false,
}) async {
  final blocked = trackBlocked(p);
  if (blocked != null) return blocked;
  final picks = PicksScope.maybeOf(context);
  if (picks == null) return 'Saved picks aren’t open on this page.';
  // Saved picks come with the Season Pass, as a prop's own sides do.
  if (!passChecked &&
      !await seasonPassAllows(
        context,
        reason: 'Saved picks come with the Season Pass.',
      )) {
    return null;
  }
  Pick sourced(Pick pick) =>
      source == PickSource.page ? pick : pick.withSource(source);
  final gameId = '${p['game_id'] ?? ''}', market = '${p['market']}';
  // A line saved while its game is in play keeps its live count now and
  // the clock, never the Desk's count from before kickoff.
  final live = context.mounted
      ? liveNowOf(context, gameId, listen: false)
      : null;
  final board = _boardMarket(p);
  if (board != null) {
    try {
      final reading = await readings.load(gameId);
      final side = '${p['side']}';
      final pick = Pick.board(
        reading,
        board,
        team: board == PickMarket.total ? null : side.toUpperCase(),
        side: side.toLowerCase() == 'under' ? PickSide.under : PickSide.over,
        line: _num(p['line']),
        chance: _num(p['per100'])?.round(),
      );
      picks.pick(live == null ? sourced(pick) : await live.stamp(sourced(pick)));
      return null;
    } catch (_) {
      return 'The game’s reading couldn’t be read. Try again.';
    }
  }
  try {
    final reading = await readings.load(gameId);
    final prop = reading.prop(market);
    if (prop == null) return 'That line is no longer on the game’s reading.';
    final side = '${p['side']}'.toLowerCase() == 'over'
        ? PickSide.over
        : PickSide.under;
    var pick = Pick.of(reading, prop, side);
    final line = _num(p['line']);
    if (line != null && line != prop.line) {
      // An alternate line: the reader's number, with the Desk's count for
      // that side when it gave one.
      final per100 = _num(p['per100']);
      pick = Pick(
        gameId: pick.gameId,
        away: pick.away,
        home: pick.home,
        propId: pick.propId,
        player: pick.player,
        words: pick.words,
        line: line,
        binary: pick.binary,
        side: side,
        chance: per100?.round() ?? pick.chance,
        at: pick.at,
        marketId: p['market_id'] as String? ?? pick.marketId,
      );
    }
    picks.pick(live == null ? sourced(pick) : await live.stamp(sourced(pick)));
    return null;
  } catch (_) {
    return 'The game’s reading couldn’t be read. Try again.';
  }
}

/// The line a card follows, as a pick: the reader's own once accepted,
/// else the proposal's line read from the part (its sides from the game
/// id, `season_week_AWAY_HOME`). Null when the part cannot be read as one.
Pick? trackedPickOf(BuildContext context, Map<String, Object?> p) {
  final gameId = '${p['game_id'] ?? ''}';
  final board = _boardMarket(p);
  final market = '${p['market'] ?? ''}';
  if (isTracked(context, p)) {
    return PicksScope.maybeOf(
      context,
    )?.of(gameId, board?.name.toUpperCase() ?? market);
  }
  final parts = gameId.split('_');
  if (parts.length != 4 || trackBlocked(p) != null) return null;
  final side = '${p['side'] ?? ''}';
  final pickSide = side.toLowerCase() == 'under'
      ? PickSide.under
      : PickSide.over;
  final line = _num(p['line']) ?? _num(p['posted']);
  return Pick(
    gameId: gameId,
    away: parts[2],
    home: parts[3],
    propId: board?.name.toUpperCase() ?? market,
    player: board == null
        ? '${p['player'] ?? ''}'
        : board == PickMarket.total
        ? ''
        : side.toUpperCase(),
    words: '${p['words'] ?? ''}',
    line: board == PickMarket.moneyline ? 0 : line ?? 0,
    binary: false,
    side: board == null || board == PickMarket.total ? pickSide : PickSide.over,
    chance: _num(p['per100'])?.round(),
    at: DateTime.now(),
    market: board ?? PickMarket.prop,
    team: board == null || board == PickMarket.total
        ? null
        : side.toUpperCase(),
  );
}

/// A tracked line's card as this device reads its game (owner 2026-09-30):
/// once saved, it settles by the same path as Saved picks (the league's
/// record first, then the feed's final score and the live final box), and
/// while its game is in play it shows its count in 100 live sims beside
/// its count when proposed. A proposal keeps its Accept.
class TrackedLineBuilder extends StatefulWidget {
  const TrackedLineBuilder({
    super.key,
    required this.props,
    required this.accepted,
    required this.readings,
    required this.builder,
  });
  final Map<String, Object?> props;
  final bool accepted;
  final GameReadingRepository? readings;
  final Widget Function(BuildContext context, TrackedLine line) builder;

  @override
  State<TrackedLineBuilder> createState() => _TrackedLineBuilderState();
}

class _TrackedLineBuilderState extends State<TrackedLineBuilder> {
  Future<GameReading?>? _reading;
  String? _readingOf;

  /// The game's reading, read once per game, for its settlement.
  Future<GameReading?> reading(String gameId) {
    if (_readingOf != gameId || _reading == null) {
      _readingOf = gameId;
      _reading =
          widget.readings
              ?.load(gameId)
              .then<GameReading?>((r) => r, onError: (_) => null) ??
          Future.value(null);
    }
    return _reading!;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.props;
    final gameId = '${p['game_id'] ?? ''}';
    final feed = QuantlayLiveScope.maybeOf(context);
    final repo = feed == null || feed.preview ? null : feed.liveSummaries;
    return FutureBuilder<GameReading?>(
      future: reading(gameId),
      builder: (context, read) => repo == null
          ? _card(context, read.data, feed)
          : ListenableBuilder(
              listenable: repo,
              builder: (context, _) => _card(context, read.data, feed),
            ),
    );
  }

  Widget _card(
    BuildContext context,
    GameReading? reading,
    LiveFeedRepository? feed,
  ) {
    final p = widget.props;
    var line = trackedLineOf(p, accepted: widget.accepted);
    final pick = trackedPickOf(context, p);
    if (pick == null) return widget.builder(context, line);
    final entry = feed == null || feed.preview ? null : feed.liveFor(pick.gameId);
    final repo = feed?.liveSummaries;
    if (entry != null && repo != null && entry.over) {
      repo
        ..place(entry)
        ..wantFinalState(entry);
    }
    final result = GameResult.of(feed, pick.gameId);
    final state = pickState(
      pick,
      pickSettlement(
        reading: reading?.settlement,
        feedFinal: result.over ? result.score : null,
        finalState: repo?.finalStateOf(pick.gameId),
        requireObservedEvidence: entry?.sourceKind == 'tensorlens_marginal',
      ),
    );
    // A saved line settles on this device the moment its game does.
    if (widget.accepted && state != PickState.open) {
      return widget.builder(
        context,
        line.copyWith(
          status: switch (state) {
            PickState.won => TrackedLineStatus.won,
            PickState.lost => TrackedLineStatus.lost,
            PickState.push => TrackedLineStatus.push,
            _ => TrackedLineStatus.voided,
          },
        ),
      );
    }
    final live = liveNowOf(context, pick.gameId);
    if (live != null) {
      line = line.copyWith(
        status: widget.accepted ? TrackedLineStatus.kickoff : null,
        liveCount: live.countOf(pick),
        liveClock: live.clock,
        liveMarginal: live.summary?.isMarginal == true,
        atProposal: _num(p['per100'])?.round() ?? pick.chance,
      );
    }
    return widget.builder(context, line);
  }
}

/// A leg of a ticket the Desk read (its `Ticket` part), as the line a
/// tracked card saves: a player's prop by its id and side, or a board line
/// (the total's side, a spread's or a winner's team). Null when Saved picks
/// cannot keep it (a team's points), with the reason in [why].
Map<String, Object?>? ticketLegAsLine(
  Map<Object?, Object?> leg, {
  void Function(String why)? why,
}) {
  final propId = '${leg['prop_id'] ?? ''}';
  final gameId = '${leg['game_id'] ?? ''}';
  final side = '${leg['side'] ?? ''}'.toLowerCase();
  final count = _num(leg['count']), support = _num(leg['support']);
  final per100 = count != null && support != null && support > 0
      ? (100 * count / support).round()
      : null;
  if (propId.isEmpty || gameId.isEmpty) {
    why?.call('the Desk could not place it in a game');
    return null;
  }
  final species = propId.split(':').first;
  final subject = propId.contains(':') ? propId.split(':').last : '';
  final line = _num(leg['line']);
  return switch (species) {
    'TOTAL' => {'game_id': gameId, 'market': 'total', 'side': side, 'line': line, 'per100': per100},
    'SPREAD' => {'game_id': gameId, 'market': 'spread', 'side': subject, 'line': line, 'per100': per100},
    'MONEYLINE' => {'game_id': gameId, 'market': 'moneyline', 'side': subject, 'per100': per100},
    'TEAM_TOTAL' => () {
      why?.call('a team’s points aren’t kept in Saved picks yet');
      return null;
    }(),
    _ => {
      'game_id': gameId,
      'market': propId,
      // a yes-or-no leg (a touchdown) is the over side of its 0.5 line
      'side': side == 'yes' ? 'over' : side == 'no' ? 'under' : side,
      'line': ?line,
      'per100': per100,
      if (leg['player'] is String) 'player': leg['player'],
      if (leg['market_id'] is String) 'market_id': leg['market_id'],
    },
  };
}
