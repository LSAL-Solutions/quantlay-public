import '../explorer/explorer_bundle.dart';
import '../live/live_feed.dart';
import '../review/review_data.dart';
import 'week_games.dart';
import 'slate_schedule.dart';

/// Result facts and the saved forecast are separate. A percentile/claim count
/// appears only after the same pregame receipt What happened links: a
/// verified one, or an attested run in its closed week ([verified] is that
/// link, whichever tier the receipt carries).
class WeekResult {
  WeekResult(this.bundle, List<LiveScore> scores, this.review)
    : score = WeekGames.scoreFor(bundle, scores);
  final ExplorerBundle bundle;
  final LiveScore? score;
  final CompletedReview? review;
  bool get settled =>
      score?.phase == GamePhase.finalScore &&
      score?.homeScore != null &&
      score?.awayScore != null;
  int? get margin => settled ? score!.homeScore! - score!.awayScore! : null;
  bool get verified =>
      settled &&
      review?.matched == true &&
      review!.actual.gameId == bundle.member.gameId &&
      review!.actual.homeScore == score!.homeScore &&
      review!.actual.awayScore == score!.awayScore;
  ReviewDistribution? get distribution => verified
      ? review!.distribution(ExplorerMetric.margin)
      // Development preview: the saved forecast stands in for the seal.
      : settled && weekLinkOverride.value
      ? ReviewDistribution(
          bundle.distributions[ExplorerMetric.margin]!,
          bundle.populationCount,
        )
      : null;
  double? get rank => distribution?.atOrBelow(margin!);
  double? get surprise => rank == null ? null : (rank! - .5).abs();
  ExplorerBundle get forecast => verified ? review!.bundle! : bundle;
  String get sentence => !settled
      ? bundle.title
      : margin == 0
      ? 'A tie'
      : '${margin! > 0 ? bundle.home : bundle.away} by ${margin!.abs()}';
  String get receipt => settled
      ? '${score!.awayScore}–${score!.homeScore}'
      : score?.status ?? 'Saved forecast';
  /// The result landed inside the middle half of what was saved.
  bool get middleHalf =>
      distribution != null &&
      margin! >= distribution!.quantile(.25) &&
      margin! <= distribution!.quantile(.75);

  /// Outside the middle half but inside nine in ten.
  bool get towardEdge => distribution != null && !middleHalf && !unusual;

  /// The game's kickoff as the feed reports it, for the day a week ended.
  DateTime? get kickoff {
    final raw = score?.resultDetails?['kickoff'];
    return raw is String ? DateTime.tryParse(raw)?.toUtc() : null;
  }

  /// The result sits outside nine in ten saved games: the same cut as the
  /// placement sentence.
  bool get unusual =>
      distribution != null &&
      (margin! < distribution!.quantile(.05) ||
          margin! > distribution!.quantile(.95));
  String get placement => distribution == null
      ? 'Final recorded; the pregame forecast is not linked yet.'
      : margin! >= distribution!.quantile(.25) &&
            margin! <= distribution!.quantile(.75)
      ? 'Inside the middle half.'
      : margin! < distribution!.quantile(.05) ||
            margin! > distribution!.quantile(.95)
      ? 'Outside nine in ten saved games.'
      : 'Toward the edge.';
  /// The receipt's own published claims that came true, of those the final
  /// decides. The saved bundle's questions are not claims (each side's win
  /// is one of them), so a receipt without events counts none.
  (int, int)? get claims {
    if (!verified) return null;
    final results = review!.receipt!.events
        .map((e) => e.resolve(review!.actual).$1)
        .where((r) => r != ResolvedOccurrence.unresolved)
        .toList();
    return results.isEmpty
        ? null
        : (
            results.length,
            results.where((r) => r == ResolvedOccurrence.occurred).length,
          );
  }
}
