import 'package:flutter/foundation.dart';

import '../explorer/explorer_bundle.dart';
import '../state/state_words.dart';

/// One week of the season in What happened's week menu (the kicker above
/// the title): the games the page opens for it, how far its finals have
/// come, and the game it opens on. A week this product published no
/// forecasts for has no games; the menu lists it and says so, and it never
/// opens empty.
@immutable
class ReviewWeek {
  const ReviewWeek({
    required this.season,
    required this.week,
    this.games = const [],
    this.finals = 0,
    this.headline,
  });
  final int season, week;

  /// The week's games the page can open: the published week's, or the
  /// saved catalog's.
  final List<ExplorerMember> games;

  /// How many of [games] are over, by the feed's finals (GameResult).
  final int finals;

  /// The week's headline game, when the week names one: the published
  /// week's featured game, the feed's headline for the week it holds, or
  /// the saved catalog's lead.
  final String? headline;

  (int, int) get key => (season, week);
  bool get opens => games.isNotEmpty;

  /// The menu's line for the week.
  String get line => opens
      ? WeekWords.finalsLine(finals, games.length)
      : WeekWords.noForecasts;

  /// The game the week opens on when nothing else places the reader: its
  /// headline game, else its first by kickoff.
  ExplorerMember? get opening {
    final named = games.where((m) => m.gameId == headline).firstOrNull;
    if (named != null || games.isEmpty) return named;
    final ordered = games.toList()
      ..sort((a, b) {
        if (a.kickoff == null && b.kickoff != null) return 1;
        if (a.kickoff != null && b.kickoff == null) return -1;
        return a.kickoff?.compareTo(b.kickoff!) ?? 0;
      });
    return ordered.first;
  }

  /// Where a reader coming from [from] lands in this week: the same matchup
  /// when the week has it, else [kept] (the game last read here), else the
  /// week's opening game. `moved` is true when the reader's matchup is not
  /// in the week and the page chose for them, which the page then says.
  ({ExplorerMember game, bool moved})? land(
    ExplorerMember? from, {
    String? kept,
  }) {
    if (from != null) {
      final teams = {from.awayCode, from.homeCode};
      final same = games
          .where((m) => teams.containsAll([m.awayCode, m.homeCode]))
          .firstOrNull;
      if (same != null) return (game: same, moved: false);
    }
    final back = games.where((m) => m.gameId == kept).firstOrNull;
    if (back != null) return (game: back, moved: false);
    final game = opening;
    return game == null ? null : (game: game, moved: from != null);
  }

  /// The season's week numbers for the menu: from the first the schedule
  /// lists to [last], the latest week the page can open; a week between
  /// that the product never published is listed as well.
  static List<int> span(
    int season,
    int last,
    Iterable<ScheduleGame> schedule,
    Iterable<(int, int)> held,
  ) {
    final weeks = {
      for (final g in schedule)
        if (g.season == season && g.week <= last) g.week,
      for (final (s, w) in held)
        if (s == season && w <= last) w,
    };
    return weeks.toList()..sort();
  }
}
