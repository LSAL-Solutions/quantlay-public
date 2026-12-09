import 'package:flutter/foundation.dart';

import '../../model/game_clock.dart';
import '../../platform/local_preferences.dart';

import '../explorer/explorer_bundle.dart';
import '../live/live_feed.dart';

/// One calendar for the landing cards and the interior navigation strip.
/// A saved forecast's issue date is never a kickoff time.
class SlateGame {
  const SlateGame(this.bundle, this.score, this.kickoff) : _member = null;
  final ExplorerBundle? bundle;
  final ExplorerMember? _member;
  const SlateGame.member(ExplorerMember member, this.score, this.kickoff)
    : _member = member,
      bundle = null;
  ExplorerMember get member => _member ?? bundle!.member;
  final LiveScore? score;
  final DateTime? kickoff;
  String get id => member.gameId;
  bool get live => score?.phase == GamePhase.live;
  DateTime? get local =>
      kickoff == null ? null : SlateSchedule.local(kickoff!);
  String get category {
    final at = local;
    if (at == null) return 'Time TBC';
    if (at.weekday == DateTime.sunday) {
      return at.hour < 12
          ? 'Sun morning'
          : at.hour < 15
          ? 'Sun early'
          : at.hour < 19
          ? 'Sun late'
          : 'SNF';
    }
    if (at.weekday == DateTime.monday && at.hour >= 17) return 'MNF';
    return SlateSchedule.days[at.weekday - 1];
  }
}

class SlateSlot {
  const SlateSlot({
    required this.id,
    required this.label,
    required this.games,
    this.live = false,
  });
  final String id, label;
  final List<SlateGame> games;
  final bool live;
}

class SlateFilter {
  const SlateFilter(this.label, this.games);
  final String label;
  final List<SlateGame> games;
  int get count => games.length;
}

class SlateSchedule {
  /// [finals] are the feed's kept finals (GameResult): a game the scoreboard
  /// does not hold at all reads its final from them.
  SlateSchedule(
    List<ExplorerBundle> bundles,
    List<LiveScore> scores, {
    Map<String, LiveScore> finals = const {},
  }) : games = List.unmodifiable(_games(bundles, scores, null, finals));
  SlateSchedule.members(
    List<ExplorerMember> members,
    List<LiveScore> scores, {
    Map<String, LiveScore> finals = const {},
  }) : games = List.unmodifiable(_games(const [], scores, members, finals));
  final List<SlateGame> games;
  static const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static DateTime eastern(DateTime at) =>
      GameClock.inZone(at, 'America/New_York');

  /// A kickoff on the reader's clock, as every list of the week tells it,
  /// in [zone].
  static DateTime local(DateTime at) =>
      GameClock.inZone(at, GameClock.reader.name);

  /// The zone the week is told in: the reader's (see [GameClock.reader]).
  static ReaderZone get zone => GameClock.reader;

  /// A kickoff as a row's line gives it: "Sun 1:00 PM ET".
  static String kickoffLabel(DateTime at) {
    final t = local(at);
    return '${days[t.weekday - 1]} ${timeLabel(t)} ${zone.label}';
  }
  static String timeLabel(DateTime at) => GameClock.timeLabel(at);

  /// The latest week among [members].
  static (int, int)? latestWeek(List<ExplorerMember> members) {
    if (members.isEmpty) return null;
    final m = members.reduce(
      (a, b) => a.season * 100 + a.week >= b.season * 100 + b.week ? a : b,
    );
    return (m.season, m.week);
  }

  /// The whole season in kickoff order: every scheduled game, carrying the
  /// saved member where the catalog has one, and any saved game the schedule
  /// does not list. This is the one calendar every page's bar shows.
  static List<ExplorerMember> season(
    List<ExplorerMember> catalog,
    List<ScheduleGame> schedule,
  ) {
    final saved = {for (final m in catalog) m.gameId: m};
    final listed = <String>{};
    final out = <ExplorerMember>[
      for (final g in schedule)
        if (listed.add(g.gameId))
          saved[g.gameId]?.withKickoff(g.kickoff) ??
              ExplorerMember.scheduled(g),
      for (final m in catalog)
        if (!listed.contains(m.gameId)) m,
    ];
    return List.unmodifiable(out);
  }

  /// The bar shows one week, and no clock picks it (the week cutover): the
  /// week the feed's [entry] holds, else the latest week the app holds
  /// saved forecasts for, so every game on the bar can be opened. The
  /// scores and the time a caller passes are not read.
  static List<ExplorerMember> currentWeek(
    List<ExplorerMember> members,
    List<LiveScore> _,
    DateTime _, {
    WeekEntry? entry,
  }) {
    final held = entry == null
        ? null
        : members
              .where((m) => m.season == entry.season && m.week == entry.week)
              .toList();
    if (held != null && held.isNotEmpty) return List.unmodifiable(held);
    final week = latestWeek([
      for (final m in members)
        if (m.openable) m,
    ]);
    if (week == null) return members;
    return List.unmodifiable(
      members.where((m) => m.season == week.$1 && m.week == week.$2),
    );
  }

  static String slotLabel(DateTime? at) {
    if (at == null) return 'Time TBC';
    final t = local(at);
    return '${days[t.weekday - 1]} ${timeLabel(t)}';
  }

  static List<SlateGame> _games(
    List<ExplorerBundle> bundles,
    List<LiveScore> scores, [
    List<ExplorerMember>? members,
    Map<String, LiveScore> finals = const {},
  ]) {
    final seen = <String>{};
    final rows = <SlateGame>[];
    final saved = {for (final b in bundles) b.member.gameId: b};
    for (final b in members ?? bundles.map((b) => b.member)) {
      if (!seen.add(b.gameId)) continue;
      final matches = scores
          .where(
            (s) =>
                s.gameId == b.gameId &&
                s.season == b.season &&
                s.away == b.awayCode &&
                s.home == b.homeCode,
          )
          .toList();
      // Conflicting event rows are not a source for a calendar.
      final score = matches.length == 1 ? matches.single : null;
      final d = score?.resultDetails;
      final raw = d?['kickoff'];
      final sameEvent =
          d?['season'] == b.season &&
          d?['week'] == b.week &&
          d?['away'] == b.awayCode &&
          d?['home'] == b.homeCode;
      // The feed's kickoff for a game it reports; the schedule's otherwise.
      final kickoff =
          sameEvent &&
              score?.phase != GamePhase.postponed &&
              raw is String &&
              RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(raw)
          ? DateTime.tryParse(raw)?.toUtc()
          : score == null || score.phase == GamePhase.pregame
          ? b.kickoff
          : null;
      // A game the scoreboard does not hold at all (an earlier week's) reads
      // the final the feed kept for it, at the schedule's kickoff.
      final shown = matches.isEmpty ? finals[b.gameId] : score;
      rows.add(
        saved[b.gameId] != null
            ? SlateGame(saved[b.gameId]!, shown, kickoff)
            : SlateGame.member(b, shown, kickoff),
      );
    }
    rows.sort((a, b) {
      if (a.kickoff == null && b.kickoff != null) return 1;
      if (a.kickoff != null && b.kickoff == null) return -1;
      final time = a.kickoff?.compareTo(b.kickoff!) ?? 0;
      return time != 0 ? time : a.id.compareTo(b.id);
    });
    return rows;
  }

  List<SlateFilter> get filters {
    final categories = <String, List<SlateGame>>{};
    for (final g in games) {
      categories.putIfAbsent(g.category, () => []).add(g);
    }
    return [
      SlateFilter('All', games),
      for (final e in categories.entries)
        SlateFilter(e.key, List.unmodifiable(e.value)),
      if (games.any((g) => g.live))
        SlateFilter('Live', games.where((g) => g.live).toList()),
    ];
  }

  List<SlateSlot> slots({bool liveFirst = true, String? only}) {
    final visible = games
        .where(
          (g) =>
              only == null ||
              only == 'All' ||
              (only == 'Live' ? g.live : g.category == only),
        )
        .toList();
    final grouped = <String, List<SlateGame>>{};
    for (final g in visible) {
      if (liveFirst && g.live) continue;
      final key = g.kickoff?.toIso8601String() ?? 'unknown';
      grouped.putIfAbsent(key, () => []).add(g);
    }
    return [
      if (liveFirst && visible.any((g) => g.live))
        SlateSlot(
          id: 'live',
          label: 'Live now',
          live: true,
          games: visible.where((g) => g.live).toList(),
        ),
      for (final e in grouped.entries)
        SlateSlot(
          id: e.key,
          // Across a season a kickoff slot says which week it belongs to.
          label: spansWeeks
              ? 'W${e.value.first.member.week} · ${slotLabel(e.value.first.kickoff)}'
              : slotLabel(e.value.first.kickoff),
          games: List.unmodifiable(e.value),
        ),
    ];
  }

  /// True when the calendar spans more than one week, so a slot must say
  /// which week it belongs to.
  bool get spansWeeks =>
      games.map((g) => '${g.member.season}:${g.member.week}').toSet().length >
      1;
}

/// The week's four states as the development menu names them, to force the
/// Games page's live read (lib/features/live/live_game_mock.dart). The week
/// itself is the feed's entry alone (WeekEntryState): no page decides it
/// from this.
enum WeekPageState { ahead, inPlay, settled, nextWeekUp }

/// Development only: forces the Games page's live read while its layout is
/// worked on (in play mocks one; the others hold the live read back). It
/// never moves the week: the strip, the hero and the title follow the
/// feed's entry. `null` leaves the live scores to decide. Kept in the
/// browser so a reload keeps the choice. Inert in release builds.
class WeekStateOverride extends ValueNotifier<WeekPageState?> {
  WeekStateOverride() : super(kDebugMode ? parse(readPreference(key)) : null);
  static const key = 'quantlay.dev.weekState.v2';
  static WeekPageState? parse(String? stored) => switch (stored) {
    'ahead' => WeekPageState.ahead,
    'inplay' => WeekPageState.inPlay,
    'settled' => WeekPageState.settled,
    'nextweekup' => WeekPageState.nextWeekUp,
    _ => null,
  };
  void choose(WeekPageState? next) {
    if (!kDebugMode) return;
    value = next;
    writePreference(key, switch (next) {
      null => 'live',
      WeekPageState.ahead => 'ahead',
      WeekPageState.inPlay => 'inplay',
      WeekPageState.settled => 'settled',
      WeekPageState.nextWeekUp => 'nextweekup',
    });
  }
}

final weekStateOverride = WeekStateOverride();

/// Development only (owner 2026-10-13, the board's game-state styles): every
/// game of the week's strip shown postponed, which no week state reaches.
/// The theme menu's dev section toggles it beside the week states, which
/// set the strip's other states (ahead and next week up upcoming, in play
/// its first game live, settled final). Inert in release builds.
final gamesPostponedOverride = ValueNotifier<bool>(false);

/// Development only (owner 2026-10-13, choosing how networks are drawn): the
/// week's strip shows ESPN's own network logos where ESPN serves one (option
/// 2) instead of every network as a wordmark (option 1). Inert in release.
final networkLogosOverride = ValueNotifier<bool>(false);

/// Development only (owner 2026-10-15, the new boards for the matchup folding
/// into the top header): a game to be played folds into the split board
/// (option 2: the kickoff and network beside the seam on the away side, the
/// weather on the home side, the fields solid) instead of the centred board
/// (option 1: the kickoff, network and weather as one group over the seam, the
/// scene's sky merging into the fields). Kept in the browser so a reload keeps
/// the choice. Inert in release builds.
class BandSplitOverride extends ValueNotifier<bool> {
  BandSplitOverride() : super(kDebugMode && readPreference(key) == 'split');
  static const key = 'quantlay.dev.bandSplit.v1';
  void choose(bool next) {
    if (!kDebugMode) return;
    value = next;
    writePreference(key, next ? 'split' : 'centred');
  }
}

final bandSplitOverride = BandSplitOverride();

/// Development only: treats every settled saved game's own forecast
/// population as its linked settlement, so the calibrated form of the week
/// page can be reviewed before settlements are sealed. The numbers are the
/// real saved distributions; only the seal is missing. Inert in release.
class WeekLinkOverride extends ValueNotifier<bool> {
  WeekLinkOverride() : super(kDebugMode && readPreference(key) == 'linked');
  static const key = 'quantlay.dev.weekLinked.v1';
  void choose(bool next) {
    if (!kDebugMode) return;
    value = next;
    writePreference(key, next ? 'linked' : 'live');
  }
}

final weekLinkOverride = WeekLinkOverride();
