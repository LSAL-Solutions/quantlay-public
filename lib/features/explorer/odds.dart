import 'explorer_bundle.dart';

/// Binary settlement must match the retained event, including ties and OT.
/// In particular the favourite by 3 or more is its spread at −2.5, the
/// game's own line; at a whole −3 the event is 4 or more, never a push.
class ExplorerMarketDefinition {
  const ExplorerMarketDefinition({
    required this.gameId,
    required this.outcome,
    required this.threshold,
    required this.line,
    this.period = 'full_game',
    this.includesOvertime = true,
    this.settlement = 'binary_no_push',
    this.population = 'unconditional_fixed_personnel',
  });
  /// [q]'s outcome at the game's own lines; null for all games and for a
  /// question the game has no line for.
  static ExplorerMarketDefinition? forQuestion(
    ExplorerBundle b,
    ExplorerQuestion q,
  ) {
    final lines = b.lines;
    return switch (q) {
      ExplorerQuestion.all => null,
      ExplorerQuestion.over => switch (lines.total) {
        final t? => ExplorerMarketDefinition(
          gameId: b.member.gameId,
          outcome: 'total_over',
          threshold: t.value,
          line: t.value,
        ),
        null => null,
      },
      ExplorerQuestion.homeWin => ExplorerMarketDefinition(
        gameId: b.member.gameId,
        outcome: 'home_win',
        threshold: 0,
        line: null,
        settlement: 'tie_is_nonwin',
      ),
      ExplorerQuestion.awayWin => ExplorerMarketDefinition(
        gameId: b.member.gameId,
        outcome: 'away_win',
        threshold: 0,
        line: null,
        settlement: 'tie_is_nonwin',
      ),
      ExplorerQuestion.homeBySeven => switch (lines.margin) {
        final m? => ExplorerMarketDefinition(
          gameId: b.member.gameId,
          outcome: m.home ? 'home_margin_at_least' : 'away_margin_at_least',
          threshold: m.by,
          line: -m.value,
        ),
        null => null,
      },
    };
  }
  final String gameId, outcome, period, settlement, population;
  final num threshold;
  final num? line;
  final bool includesOvertime;
  String get scopeLabel => switch (outcome) {
    'home_margin_at_least' || 'away_margin_at_least' =>
      '${outcome.startsWith('home') ? 'Home' : 'Away'} −${_number(line!.abs())} winning event · including OT · no push',
    'total_over' => 'Over ${_number(line!)} · including OT · no push',
    _ =>
      '${outcome == 'home_win' ? 'Home' : 'Away'} win · including OT · tied finish is not a win',
  };
  static String _number(num v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();
  @override
  bool operator ==(Object other) =>
      other is ExplorerMarketDefinition &&
      other.gameId == gameId &&
      other.outcome == outcome &&
      other.threshold == threshold &&
      other.line == line &&
      other.period == period &&
      other.includesOvertime == includesOvertime &&
      other.settlement == settlement &&
      other.population == population;
  @override
  int get hashCode => Object.hash(
    gameId,
    outcome,
    threshold,
    line,
    period,
    includesOvertime,
    settlement,
    population,
  );
}

class ExplorerPrice {
  ExplorerPrice({
    required this.gameId,
    required this.question,
    required this.american,
    required this.source,
    this.quotedAt,
    this.hypothetical = false,
    this.definition,
    this.forecastDigest,
  }) {
    if (question == ExplorerQuestion.all ||
        !validAmericanOdds(american) ||
        source.trim().isEmpty ||
        (!hypothetical &&
            (quotedAt == null ||
                definition == null ||
                forecastDigest == null))) {
      throw ArgumentError(
        'A quote needs an exact outcome, settlement, forecast binding, valid odds, source and time.',
      );
    }
  }
  final String gameId, source;
  final ExplorerQuestion question;
  final int american;
  final DateTime? quotedAt;
  final bool hypothetical;
  final ExplorerMarketDefinition? definition;
  final String? forecastDigest;
  bool matches(ExplorerBundle b, ExplorerQuestion q) =>
      gameId == b.member.gameId &&
      question == q &&
      forecastDigest == b.member.digest &&
      definition == ExplorerMarketDefinition.forQuestion(b, q);
  double get impliedChance =>
      american > 0 ? 100 / (american + 100) : -american / (-american + 100);
}

bool validAmericanOdds(int value) =>
    value.abs() >= 100 && value.abs() <= 999999;
String americanLabel(num value) =>
    value >= 0 ? '+${value.round()}' : '−${value.abs().round()}';
int? equivalentAmericanOdds(double chance) {
  if (!chance.isFinite || chance <= 0 || chance >= 1) return null;
  return (chance < .5
          ? 100 * (1 - chance) / chance
          : -100 * chance / (1 - chance))
      .round();
}
