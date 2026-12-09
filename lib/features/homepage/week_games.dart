import '../explorer/explorer_bundle.dart';
import '../live/live_feed.dart';

/// Move forward only when both a schedule and that exact week's paths exist.
/// A future schedule alone must never borrow the previous week's forecast.
class WeekGames {
  const WeekGames({required this.bundles, required this.upcoming});
  final List<ExplorerBundle> bundles;
  final bool upcoming;

  factory WeekGames.select({
    required List<ExplorerBundle> available,
    required List<LiveScore> scores,
    ExplorerBundle? current,
    required DateTime now,
  }) {
    if (available.isEmpty) return const WeekGames(bundles: [], upcoming: false);
    final base = current ?? available.first;
    int order(ExplorerBundle b) => b.season * 100 + b.week;
    final next = <(ExplorerBundle, DateTime)>[];
    for (final b in available) {
      if (b.paths.isEmpty || order(b) <= order(base)) continue;
      final score = scoreFor(b, scores);
      final details = score?.resultDetails;
      final start = DateTime.tryParse(details?['kickoff'] as String? ?? '');
      if (score?.phase == GamePhase.pregame &&
          details?['week'] == b.week &&
          details?['season'] == b.season &&
          start != null &&
          start.isAfter(now)) {
        next.add((b, start));
      }
    }
    next.sort((a, b) => a.$2.compareTo(b.$2));
    final target = next.isEmpty ? base : next.first.$1;
    final games = available
        .where(
          (b) =>
              b.season == target.season &&
              b.week == target.week &&
              b.paths.isNotEmpty,
        )
        .toList();
    return WeekGames(
      bundles: List.unmodifiable(games),
      upcoming: next.isNotEmpty,
    );
  }

  /// The home results index stays on the most recent week with actual finals.
  /// It never advances just because a newer forecast became available.
  factory WeekGames.retrospective({
    required List<ExplorerBundle> available,
    required List<LiveScore> scores,
    ExplorerBundle? current,
  }) {
    final finals =
        available
            .where((b) => scoreFor(b, scores)?.phase == GamePhase.finalScore)
            .toList()
          ..sort(
            (a, b) =>
                (b.season * 100 + b.week).compareTo(a.season * 100 + a.week),
          );
    final target = finals.firstOrNull ?? current ?? available.firstOrNull;
    if (target == null) return const WeekGames(bundles: [], upcoming: false);
    return WeekGames(
      bundles: List.unmodifiable(
        (finals.isEmpty ? available : finals).where(
          (b) =>
              b.season == target.season &&
              b.week == target.week &&
              b.paths.isNotEmpty,
        ),
      ),
      upcoming: false,
    );
  }

  /// One saved week, exactly: the games of that season and week with paths.
  factory WeekGames.week({
    required List<ExplorerBundle> available,
    required int season,
    required int week,
  }) => WeekGames(
    bundles: List.unmodifiable(
      available.where((b) => b.season == season && b.week == week && b.paths.isNotEmpty),
    ),
    upcoming: false,
  );

  /// The most recently completed week: every saved game of it has a final.
  /// A week with finals still to come is not last week; when no week has
  /// finished, the most recent week with finals stands in.
  factory WeekGames.completed({
    required List<ExplorerBundle> available,
    required List<LiveScore> scores,
    ExplorerBundle? current,
  }) {
    final weeks = <int, List<ExplorerBundle>>{};
    for (final b in available) {
      if (b.paths.isEmpty) continue;
      weeks.putIfAbsent(b.season * 100 + b.week, () => []).add(b);
    }
    final finished = weeks.entries
        .where(
          (e) => e.value.every(
            (b) => scoreFor(b, scores)?.phase == GamePhase.finalScore,
          ),
        )
        .map((e) => e.key)
        .toList()
      ..sort();
    if (finished.isEmpty) {
      return WeekGames.retrospective(
        available: available,
        scores: scores,
        current: current,
      );
    }
    return WeekGames(
      bundles: List.unmodifiable(weeks[finished.last]!),
      upcoming: false,
    );
  }

  static LiveScore? scoreFor(GameIdentity b, List<LiveScore> scores) => scores
      .where(
        (s) =>
            s.gameId == b.member.gameId &&
            s.season == b.season &&
            s.home == b.homeCode &&
            s.away == b.awayCode,
      )
      .firstOrNull;

  List<ExplorerBundle> results(List<LiveScore> scores) => bundles
      .where((b) => scoreFor(b, scores)?.phase == GamePhase.finalScore)
      .toList();
  List<ExplorerBundle> remaining(List<LiveScore> scores) => bundles
      .where((b) => scoreFor(b, scores)?.phase != GamePhase.finalScore)
      .toList();
}
