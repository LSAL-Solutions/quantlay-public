import '../calculations/forecast_kernel.dart';
import '../markets/market_population.dart';
import '../picks/picks.dart';
import '../reading/game_reading.dart';
import 'live_feed.dart' show LiveScore;
import 'live_game.dart';
import 'live_population.dart';
import 'live_summary_repository.dart';

/// Species a population keeps as the sum of others (MarketPopulation's and
/// the kernel's own list).
const _summed = {
  'PASS_RUSH_YARDS': ['PASS_YARDS', 'RUSH_YARDS'],
  'RUSH_RECEIVING_YARDS': ['RUSH_YARDS', 'RECEIVING_YARDS'],
  'PASS_RUSH_RECEIVING_YARDS': ['PASS_YARDS', 'RUSH_YARDS', 'RECEIVING_YARDS'],
};

/// A pick's winning condition as the population kernel reads a clause
/// ([ForecastDataset]): a prop by its measure against its line, a spread by
/// the team's margin against minus its line, a total by the points, a
/// winner by the margin (a tie pushes). Win-only: a push is not a win. Null
/// when the pick names a team not in its game.
Map<String, dynamic>? pickClause(Pick pick) {
  String? side() => pick.team == pick.home
      ? 'H'
      : pick.team == pick.away
      ? 'A'
      : null;
  switch (pick.market) {
    case PickMarket.prop:
      final at = pick.propId.indexOf(':');
      if (at <= 0) return null;
      return {
        'species': pick.propId.substring(0, at),
        'entity': pick.propId.substring(at + 1),
        'period': 'fullGame',
        'line': pick.line,
        'comparator': pick.side == PickSide.over ? 'over' : 'under',
        'settlement': 'pushAtLine',
      };
    case PickMarket.spread:
      final s = side();
      if (s == null) return null;
      return {
        'species': 'SPREAD',
        'entity': s,
        'period': 'fullGame',
        // The team covers when its margin plus its line is above nothing.
        'line': -pick.line,
        'comparator': 'over',
        'settlement': 'pushAtLine',
      };
    case PickMarket.total:
      return {
        'species': 'TOTAL',
        'entity': 'G',
        'period': 'fullGame',
        'line': pick.line,
        'comparator': pick.side == PickSide.over ? 'over' : 'under',
        'settlement': 'pushAtLine',
      };
    case PickMarket.moneyline:
      final s = side();
      if (s == null) return null;
      return {
        'species': 'MONEYLINE',
        'entity': s,
        'period': 'fullGame',
        'line': 0,
        'comparator': 'wins',
        'settlement': 'tiePush',
      };
  }
}

/// One saved pick, live: its count in 100 live sims now, the count it was
/// picked at, and its band.
class LiveLeg {
  const LiveLeg({required this.pick, this.now, this.counting = false, this.isMarginal = false});
  final Pick pick;

  /// Null while [counting], or when the live sims cannot settle it.
  final int? now;
  final bool counting;
  final bool isMarginal;
  int? get atPick => pick.chance;
  LiveBand? get band => now == null ? null : LiveBand.of(now!);
}

/// The reader's picks in one game as one ticket: each leg's count, and the
/// ticket's own count on the same live paths (every leg winning on the same
/// path), so legs that move together count together. [atPick] is the same
/// joint count on tonight's pregame sims, while the page holds them.
class LiveTicket {
  const LiveTicket({
    required this.legs,
    this.now,
    this.counting = false,
    this.atPick,
    this.isMarginal = false,
  });
  final List<LiveLeg> legs;
  final int? now;
  final bool counting;
  final int? atPick;
  final bool isMarginal;
  LiveBand? get band => now == null ? null : LiveBand.of(now!);

  /// The leg the ticket most depends on: the one least likely now.
  LiveLeg? get weakest {
    LiveLeg? low;
    for (final l in legs) {
      if (l.now == null) continue;
      if (low == null || l.now! < low.now!) low = l;
    }
    return low;
  }
}

/// A leg's count from the summary alone, where it carries one: a prop at
/// its posted line, or a side to win. Null for a line the summary does not
/// count (a spread, a total, a prop at another line).
int? summaryCount(Pick pick, LiveSummary s) {
  switch (pick.market) {
    case PickMarket.prop:
      final p = s.props[pick.propId];
      if (p == null || p.line != pick.line) return null;
      return pick.side == PickSide.over ? p.over : p.under;
    case PickMarket.moneyline:
      if (pick.team == pick.home) return s.winHome;
      if (pick.team == pick.away) return s.winAway;
      return null;
    case PickMarket.spread:
    case PickMarket.total:
      return null;
  }
}

/// [picks] (one game's) counted on [summary]'s live sims: each leg from the
/// summary where it carries the count, else on the live paths; the ticket
/// on the same paths whenever it has more than one leg.
LiveTicket liveTicket({
  required List<Pick> picks,
  required LiveSummary summary,
  LiveSummaryRepository? repository,
}) {
  final legs = <LiveLeg>[];
  final clauses = <Map<String, dynamic>>[];
  var complete = true;
  for (final pick in picks) {
    final clause = pickClause(pick);
    if (clause == null) {
      complete = false;
    } else {
      clauses.add(clause);
    }
    final quick = summaryCount(pick, summary);
    if (quick != null || clause == null || repository == null) {
      legs.add(LiveLeg(pick: pick, now: quick, isMarginal: summary.isMarginal));
      continue;
    }
    final n = repository.count(summary, [clause]);
    legs.add(
      LiveLeg(
        pick: pick,
        now: n,
        isMarginal: summary.isMarginal,
        counting:
            n == null &&
            !repository.counted(summary, [clause]) &&
            !repository.populationFailed(summary),
      ),
    );
  }
  if (picks.length == 1) {
    final only = legs.single;
    return LiveTicket(
      legs: legs,
      now: only.now,
      counting: only.counting,
      atPick: only.atPick,
      isMarginal: summary.isMarginal,
    );
  }
  if (!complete || repository == null) return LiveTicket(legs: legs, isMarginal: summary.isMarginal);
  final n = repository.count(summary, clauses);
  return LiveTicket(
    legs: legs,
    isMarginal: summary.isMarginal,
    now: n,
    counting:
        n == null &&
        !repository.counted(summary, clauses) &&
        !repository.populationFailed(summary),
    // A leg picked during the game was counted on the live sims then, not
    // on tonight's: the ticket has no one count "when you made it", and each
    // leg keeps its own.
    atPick: picks.any((p) => p.liveAt != null)
        ? null
        : pregameTicket(summary.gameId, clauses),
  );
}

/// The same legs counted together on tonight's pregame sims, when the page
/// already holds that game's population (never read for this: a phone
/// holds one population, and it is the page's). Null otherwise.
int? pregameTicket(String gameId, List<Map<String, dynamic>> clauses) {
  for (final p in MarketPopulationRepository.retained) {
    if (p.bundle.member.gameId != gameId) continue;
    try {
      return countPer100(p.calculations, clauses);
    } catch (_) {
      return null;
    }
  }
  return null;
}

/// The player's number so far for a prop pick: the summary's `soFar`, else
/// the state's box score (a summed stat adds its parts). Null when the box
/// does not name him.
double? propSoFar(Pick pick, LiveSummary s) {
  final p = s.props[pick.propId];
  if (p?.soFar != null) return p!.soFar;
  if (s.isMarginal) {
    final at = pick.propId.indexOf(':');
    if (at <= 0 || s.state.boxCheckpointAligned != true) return null;
    final species = pick.propId.substring(0, at), player = pick.propId.substring(at + 1);
    final parts = _summed[species] ?? [species];
    if (parts.any((part) => s.state.boxEvidence[player]?[part] != true ||
        s.state.box[player]?[part] == null)) {
      return null;
    }
    return parts.fold<double>(0, (sum, part) => sum + s.state.box[player]![part]!);
  }
  return boxValue(s.state.box, pick.propId);
}

/// A prop's value in a box score, by its market identity
/// (`SPECIES:playerId`); a player the box names with no count of it has
/// none (0). Null when the box does not name the player.
double? boxValue(Map<String, Map<String, double>> box, String propId) {
  final at = propId.indexOf(':');
  if (at <= 0) return null;
  final species = propId.substring(0, at), player = propId.substring(at + 1);
  final row = box[player];
  if (row == null) return null;
  final parts = _summed[species];
  if (parts == null) return row[species] ?? 0;
  return parts.fold<double>(0, (sum, s) => sum + (row[s] ?? 0));
}

/// What settles the reader's picks in a game that has ended: the league's
/// record once the reading carries it; before that the feed's final score
/// (board lines) and the final state's box score (props) the moment the
/// game ends, with the reading's provisional settlement filling what the
/// box does not name. Null while nothing has settled.
ReadingSettlement? pickSettlement({
  ReadingSettlement? reading,
  LiveScore? feedFinal,
  LiveObservedState? finalState,
  bool requireObservedEvidence = false,
}) {
  if (reading != null && reading.official) return reading;
  final exactState = requireObservedEvidence || finalState?.requiresBoxEvidence == true;
  final home = exactState && finalState != null ? finalState.home : feedFinal?.homeScore ?? finalState?.home;
  final away = exactState && finalState != null ? finalState.away : feedFinal?.awayScore ?? finalState?.away;
  if (home == null || away == null) return exactState ? null : reading;
  final values = <String, double?>{};
  if (finalState != null) {
    for (final MapEntry(key: player, value: row) in finalState.box.entries) {
      for (final MapEntry(key: species, value: v) in row.entries) {
        if (!exactState || (finalState.boxCheckpointAligned == true &&
            finalState.boxEvidence[player]?[species] == true)) {
          values['$species:$player'] = v;
        }
      }
      for (final MapEntry(key: species, value: parts) in _summed.entries) {
        // Missing is still unsettled. A present null means a confirmed void
        // in the saved-reading contract, so unknown evidence must be omitted.
        if (exactState && parts.any((part) =>
            finalState.boxCheckpointAligned != true || finalState.boxEvidence[player]?[part] != true ||
            row[part] == null)) {
          continue;
        }
        values['$species:$player'] = parts.fold<double>(
          0,
          (sum, s) => sum + (row[s] ?? 0),
        );
      }
    }
  }
  if (reading != null && !exactState) {
    for (final e in reading.values.entries) {
      values.putIfAbsent(e.key, () => e.value);
    }
  }
  final quarters = finalState == null
      ? const <({int home, int away})>[]
      : [
          for (
            var i = 0;
            i < finalState.homeQuarters.length &&
                i < finalState.awayQuarters.length;
            i++
          )
            (
              home: finalState.homeQuarters[i],
              away: finalState.awayQuarters[i],
            ),
        ];
  return ReadingSettlement(
    official: false,
    source: feedFinal?.source ?? finalState?.source ?? 'ESPN',
    home: home,
    away: away,
    overtime: quarters.length > 4,
    periods: quarters.isNotEmpty ? quarters : exactState ? const [] : reading?.periods ?? const [],
    values: values,
  );
}
