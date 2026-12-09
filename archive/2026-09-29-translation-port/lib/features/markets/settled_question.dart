import 'package:flutter/material.dart';

import '../../theme.dart';
import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_controller.dart';
import '../live/game_result.dart';
import '../published_week/game_path_delivery.dart' show PathState;
import '../review/review_data.dart' show ResolvedOccurrence, percentileLabel;
import '../state/state_words.dart';
import 'game_market_rows.dart';
import 'market_contract.dart';
import 'market_question_families.dart';
import 'summary_market_read.dart';

/// A game's final as a settled list reads it: the points, and whether the
/// game went to overtime when its record says so, by its status ("Final/OT")
/// or its periods. A plain "Final" from the season's finals does not say.
class MarketFinal {
  const MarketFinal({required this.away, required this.home, this.overtime});
  final int away, home;
  final bool? overtime;

  /// The final of a game that is over; null while it is to come or in play.
  static MarketFinal? of(GameResult result) {
    final away = result.away, home = result.home, score = result.score;
    if (away == null || home == null || score == null) return null;
    final periods = score.resultDetails?['periodCount'];
    return MarketFinal(
      away: away,
      home: home,
      overtime: score.status.contains('OT')
          ? true
          : periods is int && periods >= 4
          ? periods > 4
          : null,
    );
  }

  static MarketFinal? read(BuildContext context, String? gameId) =>
      of(GameResult.read(context, gameId));

  (int, int, bool?) get key => (away, home, overtime);
}

/// A question against its game's final, in What happened's words: whether
/// it happened, the share of the saved games in which what happened
/// happened, and where the final landed along the question's own measure.
class SettledQuestion {
  const SettledQuestion._(this.result, {this.share, this.landing});

  /// A question the final score cannot decide: a player's line, a quarter,
  /// overtime when the record does not say.
  static const unresolved = SettledQuestion._(ResolvedOccurrence.unresolved);

  final ResolvedOccurrence result;

  /// The share of the saved games in which what happened happened: the
  /// question's share if it happened, the rest if it did not. It weighs the
  /// question's name, as a share does anywhere. Null for a bounded read (a
  /// range is not a share) and for a question the final cannot decide.
  final double? share;

  /// Where the final landed along the question's measure, at or below with
  /// ties included, as What happened ranks a result: a point from a full
  /// population, a range while a sealed summary's unresolved mass remains.
  /// Null for a measure without an order (the exact score, overtime).
  final (double, double)? landing;

  bool get decided => result != ResolvedOccurrence.unresolved;

  /// What happened's word for it.
  String get word => switch (result) {
    ResolvedOccurrence.occurred => SettlementWords.happened,
    ResolvedOccurrence.didNotOccur => SettlementWords.didNot,
    ResolvedOccurrence.unresolved => SettlementWords.unresolved,
  };

  /// The percentile as What happened labels one ("78th"), a range while
  /// the landing is bounded ("4th–75th"), else the table's em dash.
  String get percentile {
    final at = landing;
    if (at == null) return '—';
    final low = percentileLabel(at.$1), high = percentileLabel(at.$2);
    return low == high ? low : '$low–$high';
  }

  /// A row's read aloud: "Result: did not, 4th to 75th percentile".
  String get spoken => [
    '${sentenceCase(SettlementWords.result.toLowerCase())}: '
        '${word.toLowerCase()}',
    if (landing != null) '${percentile.replaceAll('–', ' to ')} percentile',
  ].join(', ');

  /// The read in full, for the header's tooltip and a screen reader: the
  /// word, then what the percentile counts, in the list's own precision (a
  /// share to a tenth, a bounded read to a hundredth).
  String get sentence {
    final at = landing;
    String share(double v, int digits) => (v * 100).toStringAsFixed(digits);
    return [
      '$spoken.',
      if (!decided) SettlementWords.undecided,
      if (at != null) ...[
        at.$1 == at.$2
            ? SettlementWords.landedAt('${share(at.$1, 1)}%')
            : SettlementWords.landedWithin(
                '${share(at.$1, 2)}–${share(at.$2, 2)}%',
              ),
        SettlementWords.percentileTies,
      ],
    ].join(' ');
  }

  /// [row] against [game]: the share from the row's own saved count, the
  /// landing from its retained column (a full population) or from
  /// [summary]'s saved final scores (a sealed summary).
  static SettledQuestion of(
    GameMarketRow row,
    MarketFinal game, {
    SummaryMarketRead? summary,
  }) {
    final d = row.definition;
    final value = _valueAt(d, game);
    if (value == null) return unresolved;
    // A push reads as What happened reads it: the event did not occur.
    final happened = d.evaluate(value) == MarketOutcome.win;
    final chance = row.chance;
    return SettledQuestion._(
      happened ? ResolvedOccurrence.occurred : ResolvedOccurrence.didNotOccur,
      share: chance == null
          ? null
          : happened
          ? chance
          : 1 - chance,
      landing: _ordered.contains(d.species)
          ? _landing(row, value, summary)
          : null,
    );
  }

  /// Measures with an order to land in: points and margins. An exact score
  /// is a name, and overtime a yes or a no.
  static const _ordered = {'TOTAL', 'TEAM_TOTAL', 'SPREAD', 'MONEYLINE'};

  static (double, double)? _landing(
    GameMarketRow row,
    int value,
    SummaryMarketRead? summary,
  ) {
    final values = row.values;
    if (row.total > 0 && values.length == row.total) {
      final at = _atOrBelow(values, value) / values.length;
      return (at, at);
    }
    return summary?.landing(row.definition, value);
  }
}

/// The final's value on [d]'s measure where the final decides [d]: the
/// score's, as a sealed summary reads it, or overtime's once the record
/// says whether there was any.
int? _valueAt(MarketDefinition d, MarketFinal game) {
  if (d.species == 'OVERTIME') {
    final overtime = game.overtime;
    return d.entity == 'G' &&
            d.period == MarketPeriod.fullGame &&
            overtime != null
        ? (overtime ? 1 : 0)
        : null;
  }
  return SummaryMarketRead.decides(d)
      ? SummaryMarketRead.valueOf(d, away: game.away, home: game.home)
      : null;
}

/// Saved values at or below a final, counted once per column and value:
/// every line on a ladder shares its column.
final _counts = Expando<Map<int, int>>('settledAtOrBelow');
int _atOrBelow(List<int> values, int value) =>
    (_counts[values] ??= {})[value] ??= values.where((v) => v <= value).length;

/// A field goal: a drawn path this near the final on a question's own
/// measure ends near its result. Farther is another game, and the chart
/// lights none rather than a far path.
const _near = 3;

/// The drawn path a settled question's result landed on: the one that
/// ended at the final, else the nearest on the question's own measure (a
/// side's margin, the total, a side's points; the score itself for an
/// exact score, whether there was any for overtime) that settles the
/// question as the final did, within a field goal, a tie going to the path
/// nearer the final score. Null when none is that near, or when the final
/// cannot decide the question.
int? settledPath(
  MarketDefinition d,
  MarketFinal game,
  Iterable<ExplorerPath> drawn,
) {
  final target = _valueAt(d, game);
  if (target == null) return null;
  final settles = d.evaluate(target) == MarketOutcome.win;
  (int, int, int)? best;
  for (final p in drawn) {
    final (away, home) = SummaryMarketRead.finalOf(p);
    final value = d.species == 'OVERTIME'
        ? (p.overtime ? 1 : 0)
        : SummaryMarketRead.valueOf(d, away: away, home: home);
    if ((d.evaluate(value) == MarketOutcome.win) != settles) continue;
    final score = (away - game.away).abs() + (home - game.home).abs();
    final distance = d.species == 'EXACT_SCORE'
        ? score
        : (value - target).abs();
    if (distance > _near) continue;
    final rank = (distance, score, p.ordinal);
    if (best == null ||
        rank.$1 < best.$1 ||
        rank.$1 == best.$1 &&
            (rank.$2 < best.$2 || rank.$2 == best.$2 && rank.$3 < best.$3)) {
      best = rank;
    }
  }
  return best?.$3;
}

/// The paths the Games chart draws: a saved forecast's display paths, or a
/// sealed summary's while they are delivered.
List<ExplorerPath> drawnPaths(ExplorerController c) =>
    c.bundle?.paths ??
    (c.pathDelivery?.state == PathState.error
        ? const []
        : c.partialSummary?.paths ?? const []);

/// The question on the chart settled from the list's own rows, for the
/// list's header: the row at its line where the list holds its question,
/// else its summary's read.
SettledQuestion settleQuestion(
  ExplorerController c,
  MarketDefinition d,
  MarketFinal game,
) {
  final key = questionFamilyKey(d);
  final row =
      gameMarketQuestions(c).where((q) => q.key == key).firstOrNull?.read(d) ??
      GameMarketRow(
        definition: d,
        count: 0,
        total: 0,
        values: const [],
        bounds: c.summaryReader?.bounds(d),
      );
  return SettledQuestion.of(row, game, summary: c.summaryReader);
}

/// A settled word's ink, as What happened colours its RESULT column.
Color settledInk(
  BuildContext context,
  ResolvedOccurrence result,
) => switch (result) {
  ResolvedOccurrence.occurred => QuantlayRegisterTheme.of(context).onAvailable,
  ResolvedOccurrence.didNotOccur => QuantlayRegisterTheme.of(context).accent,
  ResolvedOccurrence.unresolved => context.qlScheme.onSurfaceVariant,
};

/// A settled question's read where its count stood before the game: What
/// happened's word in its ink, then the percentile the final landed at.
/// Still, as a settled state is: nothing here runs.
class SettledRead extends StatelessWidget {
  const SettledRead({
    super.key,
    required this.settlement,
    required this.style,
    this.pathNear = true,
  });
  final SettledQuestion settlement;

  /// The percentile's role; the word keeps What happened's.
  final TextStyle style;

  /// False when no drawn path ends near the result, so the chart lights
  /// none.
  final bool pathNear;

  @override
  Widget build(BuildContext context) {
    final s = settlement;
    final message = [
      s.sentence,
      if (s.decided && !pathNear) SettlementWords.noPathNear,
    ].join(' ');
    return Tooltip(
      message: message,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: s.word,
              style: context.qlType.metadata.copyWith(
                color: settledInk(context, s.result),
              ),
            ),
            if (s.landing != null) TextSpan(text: '  ${s.percentile}'),
          ],
        ),
        key: const ValueKey('game-selection-settled'),
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        semanticsLabel: message,
      ),
    );
  }
}
