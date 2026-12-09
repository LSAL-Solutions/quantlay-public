import '../../layout/compact_layout.dart';
import '../navigation/section_router.dart';
import '../loading/loading_surface.dart';
import '../../layout/page_format.dart';
import '../../layout/spacing.dart';
import '../../layout/adaptation.dart';

import 'package:flutter/material.dart';

import '../../platform/device.dart';
import '../../platform/external_link.dart';
import '../../theme.dart';
import '../../widgets/action.dart';
import '../../widgets/final_score.dart';
import '../live/game_result.dart';
import '../../widgets/quantlay_header.dart';
import '../../widgets/quantlay_footer.dart';
import '../../widgets/inset_panel.dart';
import '../../widgets/team_crest.dart';
import '../explorer/inner_games_bar.dart';
import 'review_preferences.dart';
import 'review_settlements.dart';
import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_controller.dart';
import '../workspace/analyst_controller.dart';
import '../workspace/workspace_chat_dock.dart';
import '../builds/build_scope.dart';
import '../../widgets/conversation_dock.dart';
import '../live/live_feed.dart';
import '../live/live_feed_widgets.dart';
import 'review_charts.dart';
import '../homepage/week_result.dart';
import '../../widgets/result_split_band.dart';
import 'provenance_card.dart';
import 'review_data.dart';
import 'review_repository.dart';
import 'review_weeks.dart';
import 'week_recap.dart';
import '../published_week/published_week.dart';
import '../state/state_words.dart';

/// Completed games live in the normal frame. A source page's controller and
/// scroll are not reused or mutated when a visitor browses the review catalog.
class ReviewPage extends StatefulWidget {
  const ReviewPage({
    super.key,
    required this.repository,
    this.initialGameId,
    this.selection,
    this.onDestination,
    this.actuals,
    this.onExploreGame,
    this.embedded = false,
    this.collapsedControls,
  });
  final ReviewRepository repository;

  /// The shell's slot for the game selector once the page has compacted,
  /// so the selector is never lost to the collapse.
  final ValueNotifier<Widget?>? collapsedControls;
  final ValueChanged<String>? onExploreGame;
  final String? initialGameId;
  final ValueNotifier<String?>? selection;
  final ValueChanged<int>? onDestination;
  final List<FinalObservation>? actuals;
  final bool embedded;
  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  final scroll = ScrollController();

  /// What the collapsed bar currently shows, by the game, the games on
  /// offer and the finals known; it is republished only when that changes.
  String? publishedPicker;
  final compactSettlement = GlobalKey();
  ExplorerController? chatExplorer;
  WorkspaceAnalyst? chatAnalyst;
  List<ExplorerMember> members = const [];

  /// The season's schedule: the week menu lists every week it names, up to
  /// the latest one the page can open.
  List<ScheduleGame> schedule = const [];

  /// The finals the page settles ([rebuildActuals]): the feed's scoreboard
  /// ([feedActuals]), then each earlier week's own finals ([pastFinals]).
  List<FinalObservation> actuals = const [], feedActuals = const [];

  /// Each earlier week's finals in full, read from the feed once the page
  /// shows a week its entry has moved past ([readPastWeek]); when each was
  /// asked for, and the weeks whose finals the feed did not return.
  final pastFinals = <(int, int), List<LiveScore>>{};
  final pastAsked = <(int, int), DateTime>{};
  final pastUnread = <(int, int)>{};

  /// The game on the page before its settlement is linked: the saved
  /// forecast its pregame receipt names ([waiting], drawn grey on the
  /// waiting cards), which game it is for, whether it could not be read,
  /// and its saved player lines.
  PendingForecast? waiting;
  String? waitingFor;
  bool waitingRead = false, waitingUnread = false;
  WaitingLines? waitingLines;
  String? selected, selectionKey;

  /// The game on the page is the page's own default, one nobody chose: a
  /// week change from it lands without saying the matchup was not kept.
  bool defaulted = false;

  /// The week on the page: its games are the game menu's, the recap's and
  /// the rail's. The menu in the kicker moves it ([pickWeek]).
  (int, int)? week;

  /// One line after a week change that could not keep the reader's matchup,
  /// saying where the page landed; the next choice clears it.
  String? weekLine;

  /// The game last read in each week, so a return to a week lands on it.
  final readIn = <(int, int), String>{};

  /// The address names the week (`/what-happened?week=1`): the one last
  /// followed, whether the address has been read, and the week the page
  /// showed before the menu first wrote one, for a return through history.
  SectionNavigation? navigation;
  String? addressWeek;
  bool addressRead = false;
  (int, int)? openingWeek;
  CompletedReview? review;
  ExplorerMetric metric = ExplorerMetric.margin;
  bool loading = true, catalogLoading = true, quarters = false;
  String? error;
  DateTime? correctedAt;
  int revision = 0;
  late final preferences = ReviewPreferences(
    read: widget.repository.read,
    write: widget.repository.write,
  );

  /// Every final's settlement as numbers, by game: its link, tier, where it
  /// landed and whether it surprised. The full settlement, which holds its
  /// saved forecast, is [review]'s alone, for the game on the page.
  final reviews = <String, SettlementRead>{};
  final observedVersions = <String, String>{};
  List<ExplorerMember> get filteredMembers => weekGames
      .where((m) => preferences.matches(m, reviews[m.gameId]))
      .toList();

  /// The week on the page: the one chosen, else the selected game's, else
  /// the latest the page can open.
  (int, int)? get shownWeek {
    if (week != null) return week;
    final m = memberOf(selected);
    return m == null ? latestWeek : (m.season, m.week);
  }

  /// The latest week the page can open: the published week, or the saved
  /// catalog's latest.
  (int, int)? get latestWeek {
    final published = PublishedWeekScope.maybeOf(context);
    var latest = published == null ? null : (published.season, published.week);
    for (final m in members) {
      if (latest == null ||
          m.season * 100 + m.week > latest.$1 * 100 + latest.$2) {
        latest = (m.season, m.week);
      }
    }
    return latest;
  }

  /// The games of the week on the page, kept while their sources stand.
  List<ExplorerMember> get weekGames {
    final key = (PublishedWeekScope.maybeOf(context), members, shownWeek);
    if (key != weekGamesKey) {
      weekGamesKey = key;
      cachedWeekGames = gamesOf(key.$3);
    }
    return cachedWeekGames;
  }

  (PublishedWeek?, List<ExplorerMember>, (int, int)?)? weekGamesKey;
  List<ExplorerMember> cachedWeekGames = const [];

  /// The week menu: the season's weeks from the first the schedule names to
  /// the latest the page can open. A week between that the product never
  /// published is listed, and does not open.
  List<ReviewWeek> get weeks {
    final latest = latestWeek;
    if (latest == null) return const [];
    final published = PublishedWeekScope.maybeOf(context);
    final (season, last) = latest;
    final held = [
      for (final m in members) (m.season, m.week),
      if (published != null) (published.season, published.week),
    ];
    return [
      for (final n in ReviewWeek.span(season, last, schedule, held))
        weekAt(season, n),
    ];
  }

  /// One week for the menu: its games, how many are final, and its
  /// headline game (the published week's featured game, the feed's headline
  /// for the week it holds, else the saved catalog's lead).
  ReviewWeek weekAt(int season, int number) {
    final feed = QuantlayLiveScope.maybeOf(context);
    final entry = feed == null || feed.preview ? null : feed.week;
    final published = PublishedWeekScope.maybeOf(context);
    final games = gamesOf((season, number));
    return ReviewWeek(
      season: season,
      week: number,
      games: games,
      finals: games.where((m) => GameResult.of(feed, m.gameId).over).length,
      headline:
          published != null &&
              (published.season, published.week) == (season, number)
          ? published.featured.gameId
          : entry != null && (entry.season, entry.week) == (season, number)
          ? entry.headline ?? leadGameId
          : leadGameId,
    );
  }

  /// The feed's state for a game, so a final reads its settlement again
  /// when the entry moves it (linking to settled).
  String? entryState(String? gameId) {
    final feed = QuantlayLiveScope.maybeOf(context);
    return feed == null || feed.preview
        ? null
        : feed.week?.game(gameId)?.state.wire;
  }

  /// Whether the feed's week entry has moved past [w]. The entry holds the
  /// earliest saved week that has not settled, so an earlier week is over:
  /// each of its games linked, or met the ceiling. Its states are read from
  /// its own finals and settlements ([GameCardStatus.past]).
  bool isPast((int, int) w) {
    final feed = QuantlayLiveScope.maybeOf(context);
    final entry = feed == null || feed.preview ? null : feed.week;
    return entry != null && w.$1 * 100 + w.$2 < entry.season * 100 + entry.week;
  }

  /// Reads the finals of the week on the page once the entry has moved past
  /// it, so its games settle as the entry's week does: once a week, again
  /// after a minute when the feed did not answer, and again every few
  /// minutes while its box scores (the players' results) have not arrived.
  void readPastWeek() {
    final w = shownWeek;
    if (widget.actuals == null && w != null && isPast(w)) {
      // Read once; read again, a few minutes on, while none of its finals
      // carries its box score yet.
      final held = pastFinals[w];
      final waiting =
          held != null &&
          held.every((s) => s.resultDetails?['players'] == null);
      final asked = pastAsked[w];
      final wait = held == null
          ? const Duration(minutes: 1)
          : const Duration(minutes: 5);
      if ((held == null || waiting) &&
          (asked == null || DateTime.now().difference(asked) >= wait)) {
        readWeekFinals(w);
      }
    }
  }

  void readWeekFinals((int, int) w) {
    pastAsked[w] = DateTime.now();
    widget.repository.weekFinals(w.$1, w.$2).then((scores) {
      if (!mounted) return;
      setState(() {
        if (scores == null) {
          // Finals already held stand; only a week never read is unread.
          if (!pastFinals.containsKey(w)) pastUnread.add(w);
        } else {
          pastUnread.remove(w);
          pastFinals[w] = scores;
          rebuildActuals();
        }
      });
      if (scores != null) {
        loadSelected();
        indexActuals();
      }
    });
  }

  /// The finals the page settles: the feed's scoreboard, then each earlier
  /// week's own finals, a game in both keeping the scoreboard's record.
  void rebuildActuals() {
    if (widget.actuals case final given?) {
      actuals = given;
      return;
    }
    final byGame = {for (final a in feedActuals) a.gameId: a};
    for (final week in pastFinals.values) {
      for (final score in week) {
        if (ReviewRepository.fromScore(score) case final FinalObservation a) {
          byGame.putIfAbsent(a.gameId, () => a);
        }
      }
    }
    actuals = byGame.values.toList();
  }

  /// Each final's settlement, as numbers ([SettlementSummary]): read in
  /// turn, one at a time on a phone, each saved forecast let go once its
  /// numbers are taken. Only the game on the page holds its full settlement
  /// ([loadSelected]); the week's cards, the recap and the filters read
  /// these.
  void indexActuals() {
    for (final a in actuals.where((a) => a.valid)) {
      final state = entryState(a.gameId);
      // The box score's players arrive after the final: the settlement is
      // read again with them.
      final version = '${a.revision}|${a.updatedAt}|$state|${a.players.length}';
      // Settled by the feed but not yet here: its receipt may be newer
      // than the ones this page has read, so it is read again.
      final behind =
          state == WeekGameState.settled.wire &&
          reviews[a.gameId]?.matched == false;
      if (observedVersions[a.gameId] == version && !behind) continue;
      observedVersions[a.gameId] = version;
      widget.repository.summarize(a).then((r) {
        if (!mounted || observedVersions[a.gameId] != version) return;
        // The game on the page keeps its own, read in full.
        if (review?.actual.gameId == a.gameId) return;
        setState(() => reviews[a.gameId] = r);
        if (!filteredMembers.any((m) => m.gameId == selected)) {
          changeScope(() {});
        }
      });
    }
  }

  void changeScope(VoidCallback change) {
    setState(() {
      change();
      if (!filteredMembers.any((m) => m.gameId == selected)) {
        selected = filteredMembers.firstOrNull?.gameId;
        correctedAt = null;
        quarters = false;
      }
    });
    loadSelected();
  }

  @override
  void initState() {
    super.initState();
    if (widget.onExploreGame != null) {
      chatExplorer = ExplorerController(repository: widget.repository.explorer);
      chatAnalyst = WorkspaceAnalyst(chatExplorer!);
    }
    selected = widget.selection?.value ?? widget.initialGameId;
    widget.selection?.addListener(sharedSelectionChanged);
    loadCatalog();
  }

  void sharedSelectionChanged() {
    final id = widget.selection?.value;
    if (id == selected || !mounted) return;
    // A game from any week the page holds: choosing it moves the week too.
    final member = memberOf(id);
    if (member != null) {
      choose(member);
    } else {
      // Not held yet: its week follows once it is.
      setState(() {
        selected = id;
        defaulted = false;
        week = null;
      });
      loadSelected();
    }
  }

  void publishSelection() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.selection?.value != selected) {
        widget.selection?.value = selected;
      }
    });
  }

  void retry() {
    if (members.isEmpty) {
      loadCatalog();
    } else {
      selectionKey = null;
      loadSelected();
    }
  }

  Future<void> loadCatalog() async {
    setState(() {
      loading = true;
      catalogLoading = true;
      error = null;
    });
    try {
      var value = await widget.repository.explorer.catalog();
      var season = const <ScheduleGame>[];
      // The schedule knows when each saved game kicks off: a game to come
      // says when, and a game long over is known to be over. It names the
      // season's weeks for the week menu too.
      try {
        season = await widget.repository.explorer.schedule();
        final kickoffs = {for (final g in season) g.gameId: g.kickoff};
        value = [for (final m in value) m.withKickoff(kickoffs[m.gameId])];
      } catch (_) {
        // Without the schedule a saved game keeps its own record.
      }
      if (!mounted) return;
      setState(() {
        members = value;
        schedule = season;
        catalogLoading = false;
        loading = false;
      });
      selectionKey = null;
      // The address's week once the weeks are known, then the page's own
      // game when nothing has placed one: a link to a week lands on it
      // without a game the reader never chose.
      if (addressRead) followAddress();
      setState(() {
        if (selected == null) {
          selected = actuals.firstOrNull?.gameId ?? value.firstOrNull?.gameId;
          defaulted = selected != null;
        }
        if (memberOf(selected) case final m? when week == null) {
          week = (m.season, m.week);
        }
      });
      loadSelected();
    } catch (_) {
      if (mounted) {
        setState(() {
          error = 'The saved game catalog is unavailable.';
          catalogLoading = false;
          loading = false;
        });
      }
    }
  }

  String? publicationDigest;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The address is listened to, not depended on: a move elsewhere in the
    // site does not rebuild the page.
    final navigation = context
        .getInheritedWidgetOfExactType<SectionNavigationScope>()
        ?.notifier;
    if (navigation != this.navigation) {
      this.navigation?.removeListener(addressChanged);
      this.navigation = navigation?..addListener(addressChanged);
      WidgetsBinding.instance.addPostFrameCallback((_) => addressChanged());
    }
    final published = PublishedWeekScope.maybeOf(context);
    if (published != null && publicationDigest != published.digest) {
      publicationDigest = published.digest;
      widget.repository.invalidatePublication();
      selectionKey = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) loadCatalog();
      });
    }
    final feed = QuantlayLiveScope.maybeOf(context);
    feedActuals = [
      for (final score in feed?.scores ?? <LiveScore>[])
        if (ReviewRepository.fromScore(score) case final FinalObservation a) a,
    ];
    rebuildActuals();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        loadSelected();
        indexActuals();
      }
    });
  }

  void loadSelected() async {
    publishSelection();
    if (catalogLoading) return;
    // An earlier week's games settle from its own finals, read once.
    readPastWeek();
    final actual = actuals
        .where((a) => a.gameId == selected && a.valid)
        .firstOrNull;
    final key =
        '$selected|${actual?.revision}|${actual?.updatedAt}|${entryState(selected)}'
        '|${actual?.players.length}';
    if (key == selectionKey) return;
    selectionKey = key;
    if (chatExplorer != null &&
        selected != null &&
        chatExplorer!.bundle?.member.gameId != selected) {
      chatExplorer!.load(selected!).then((_) {
        if (mounted) setState(() {});
      });
    }
    final previous = review?.actual;
    if (actual != null &&
        previous?.gameId == actual.gameId &&
        (previous!.homeScore != actual.homeScore ||
            previous.awayScore != actual.awayScore)) {
      correctedAt = actual.updatedAt;
    }
    final token = ++revision;
    setState(() {
      if (review?.actual.gameId != actual?.gameId) review = null;
      error = null;
      loading = actual != null;
    });
    // A game with no final yet waits on the world: its cards draw the saved
    // forecast its receipt names, for the final to mark.
    if (actual == null) {
      readWaiting(selected);
      return;
    }
    final next = await widget.repository.load(actual);
    if (mounted && token == revision) {
      setState(() {
        review = next;
        reviews[next.actual.gameId] = SettlementSummary.of(next);
        loading = false;
      });
      next.matched ? readPlayers(next) : readWaiting(next.actual.gameId);
    }
  }

  /// How long a read of saved data may take before it is named a failure:
  /// a read ends in its figure or a named failure, never a wait.
  static const readLimit = Duration(seconds: 30);

  /// Reads the player lines the linked forecast saved, for the game on the
  /// page only: a saved population is read for the game being read, never
  /// for the week. A read that throws, fails or outlasts [readLimit] ends
  /// unread, and says so.
  void readPlayers(CompletedReview r) {
    if (!r.matched || r.savedPlayers != null || r.savedPlayersUnread) return;
    Future.sync(() => widget.repository.savedPlayers(r))
        .timeout(readLimit)
        .then(
          (players) => r.withPlayers(players),
          onError: (Object _) => r.withPlayers(const [], unread: true),
        )
        .then((read) {
          // A settlement read again since holds its own lines.
          if (!mounted || !identical(review, r)) return;
          setState(() {
            review = read;
            reviews[r.actual.gameId] = SettlementSummary.of(read);
          });
        });
  }

  /// Reads the linked forecast's player lines again after they could not
  /// be.
  void retryPlayers() {
    final r = review;
    if (r == null || !r.matched) return;
    final fresh = r.withPlayers(null);
    setState(() {
      review = fresh;
      reviews[r.actual.gameId] = SettlementSummary.of(fresh);
    });
    readPlayers(fresh);
  }

  /// Reads the saved forecast [gameId]'s pregame receipt names, and its
  /// player lines, for its waiting cards: once per game, brief, and ending
  /// in the figure, in none (no receipt names the game), or in a named
  /// failure.
  void readWaiting(String? gameId) {
    if (gameId == null || gameId == waitingFor || !awaited) return;
    setState(() {
      waitingFor = gameId;
      waiting = null;
      waitingRead = waitingUnread = false;
      waitingLines = null;
    });
    Future.sync(() => widget.repository.pending(gameId))
        .timeout(readLimit)
        .then(
          (forecast) {
            if (!mounted || waitingFor != gameId) return;
            setState(() {
              waiting = forecast;
              waitingRead = true;
            });
            if (forecast != null) readWaitingLines(gameId, forecast);
          },
          onError: (Object _) {
            if (!mounted || waitingFor != gameId) return;
            setState(() => waitingUnread = true);
          },
        );
  }

  /// Reads the waiting game's saved forecast, or its player lines, again
  /// after they could not be read.
  void retryWaiting() {
    final gameId = waitingFor, forecast = waiting;
    if (gameId == null) return;
    if (waitingUnread) {
      waitingFor = null;
      readWaiting(gameId);
    } else if (forecast != null) {
      readWaitingLines(gameId, forecast);
    }
  }

  /// Whether the game on the page waits on the world: its cards draw the
  /// figure its final will mark.
  bool get awaited {
    final m = memberOf(selected);
    return m != null && statusOf(m).awaited;
  }

  /// The players card's lines for a game not linked yet: being read while
  /// its settlement, its saved forecast or its lines are on their way,
  /// unread when either could not be read, none when no receipt names the
  /// game or it will never be marked.
  WaitingLines? get playersWaiting {
    final r = review;
    if (r?.matched == true) return null;
    if (r == null && loading) return (lines: null, unread: false);
    if (!awaited) return null;
    if (waitingFor != selected || (!waitingRead && !waitingUnread)) {
      return (lines: null, unread: false);
    }
    if (waitingUnread) return (lines: null, unread: true);
    if (waiting == null) return null;
    return waitingLines ?? (lines: null, unread: false);
  }

  void readWaitingLines(String gameId, PendingForecast forecast) {
    setState(() => waitingLines = (lines: null, unread: false));
    Future.sync(
          () => widget.repository.savedPlayersOf(
            forecast.receipt,
            forecast.bundle,
          ),
        )
        .timeout(readLimit)
        .then(
          (lines) {
            if (!mounted || waitingFor != gameId) return;
            setState(() => waitingLines = (lines: lines, unread: false));
          },
          onError: (Object _) {
            if (!mounted || waitingFor != gameId) return;
            setState(() => waitingLines = (lines: null, unread: true));
          },
        );
  }

  /// The waiting forecast of the game on the page, while it is not linked
  /// and waits on the world.
  PendingForecast? get waitingForecast =>
      waitingFor == selected && review?.matched != true && awaited
      ? waiting
      : null;

  /// [line] is said beneath the selectors when a week change had to choose
  /// the game ([moveToWeek]); any other choice clears it.
  void choose(ExplorerMember member, {String? line}) {
    if (!mounted) return;
    setState(() {
      if (!preferences.matches(member, reviews[member.gameId])) {
        preferences.scope = ReviewScope.everything;
        preferences.teams.clear();
      }
      selected = member.gameId;
      defaulted = false;
      week = (member.season, member.week);
      weekLine = line;
      correctedAt = null;
      quarters = false;
    });
    loadSelected();
  }

  /// The reader's week, from the menu in the kicker: the page moves to it,
  /// and the address names it, so the week can be sent and back returns to
  /// the week before.
  void pickWeek(ReviewWeek to) {
    if (!to.opens || to.key == shownWeek) return;
    if (addressWeek == null) openingWeek = shownWeek;
    moveToWeek(to);
    addressWeek = '${to.week}';
    addressRead = true;
    navigation?.reviewWeek(to.week);
  }

  /// Moves the page to [to]: the reader's matchup when the week has it, the
  /// game last read there, else the week's headline game, said in one line.
  void moveToWeek(ReviewWeek to) {
    final from = defaulted ? null : memberOf(selected);
    final at = shownWeek, id = selected;
    if (at != null && id != null) readIn[at] = id;
    final landed = to.land(from, kept: readIn[to.key]);
    if (landed == null) return;
    final game = landed.game;
    choose(
      game,
      line: landed.moved && from != null
          ? WeekWords.matchupNotIn(
              '${from.awayCode} at ${from.homeCode}',
              to.week,
              '${game.awayCode} at ${game.homeCode}',
              headline: game.gameId == to.headline,
            )
          : null,
    );
  }

  /// The address names the week: `/what-happened?week=1` opens week 1 of
  /// the season, and a link or a move through the history moves the page
  /// with it. The menu writes it ([pickWeek]).
  void addressChanged() {
    final navigation = this.navigation;
    if (!mounted ||
        widget.embedded ||
        navigation == null ||
        navigation.selected != 3) {
      return;
    }
    final named = navigation.uri.queryParameters['week'];
    if (addressRead && named == addressWeek) return;
    final returning = addressRead && navigation.returning;
    addressRead = true;
    addressWeek = named;
    if (!catalogLoading) followAddress(returning: returning);
  }

  /// Moves the page to the address's week once the catalog is in. An
  /// address without one, reached through the history, returns to the week
  /// the page showed before the menu named one. A week that does not open
  /// leaves the page where it is and says why, once the published week has
  /// answered: a week still on its way is not one that never opens.
  void followAddress({bool returning = false}) {
    final number = int.tryParse(addressWeek ?? '');
    final season = latestWeek?.$1;
    final target = number == null
        ? (returning ? openingWeek : null)
        : season == null
        ? null
        : (season, number);
    if (target == null || (target == shownWeek && selected != null)) return;
    final to = weekAt(target.$1, target.$2);
    if (!to.opens) {
      final publication = context
          .getInheritedWidgetOfExactType<PublishedWeekScope>()
          ?.notifier;
      final pending =
          publication != null &&
          publication.value == null &&
          publication.error == null;
      if (!pending) {
        setState(() => weekLine = WeekWords.notOpened(target.$2));
      }
      return;
    }
    moveToWeek(to);
  }

  @override
  void didUpdateWidget(covariant ReviewPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A new shared selection takes the listener; the one handed back is let
    // go.
    if (oldWidget.selection != widget.selection) {
      oldWidget.selection?.removeListener(sharedSelectionChanged);
      widget.selection?.addListener(sharedSelectionChanged);
    }
  }

  @override
  void dispose() {
    navigation?.removeListener(addressChanged);
    widget.selection?.removeListener(sharedSelectionChanged);
    chatAnalyst?.dispose();
    chatExplorer?.dispose();
    scroll.dispose();
    super.dispose();
  }

  /// Every game in [target] (season, week): the published week's when it
  /// is that week, otherwise the saved catalog's games of that week.
  List<ExplorerMember> gamesOf((int, int)? target) {
    if (target == null) return const [];
    final published = PublishedWeekScope.maybeOf(context);
    if (published != null && (published.season, published.week) == target) {
      return published.members;
    }
    return [
      for (final m in members)
        if ((m.season, m.week) == target) m,
    ];
  }

  ExplorerMember? memberOf(String? id) => id == null
      ? null
      : members.where((m) => m.gameId == id).firstOrNull ??
            PublishedWeekScope.maybeOf(context)?.members
                .where((m) => m.gameId == id)
                .firstOrNull;

  /// One game's card: its state as the feed's week entry names it (none
  /// when the feed serves no entry for its week), with its score, its final
  /// and the final's settlement. A week the entry has moved past reads its
  /// state from its own finals once they are in.
  GameCardStatus statusOf(ExplorerMember m) {
    final feed = QuantlayLiveScope.maybeOf(context);
    final week = (m.season, m.week);
    final actual = actuals
        .where((a) => a.gameId == m.gameId && a.valid)
        .firstOrNull;
    final settlement =
        reviews[m.gameId] ??
        (review?.actual.gameId == m.gameId ? review : null);
    return GameCardStatus.of(
      m,
      game: feed == null || feed.preview ? null : feed.week?.game(m.gameId),
      state: pastFinals.containsKey(week) && isPast(week)
          ? GameCardStatus.past(actual: actual, review: settlement)
          : null,
      // The game's own result, whatever week it was played in.
      score: GameResult.of(feed, m.gameId).score,
      actual: actual,
      review: settlement,
    );
  }

  /// The game's score as the masthead words it ("ATL 13 · PIT 20"): the
  /// observed final, else the feed's result. Weighted once the game is
  /// over, plain while it is played, none before kickoff.
  ({String text, int? away, int? home})? scoreLine(ExplorerMember? member) {
    if (member == null) return null;
    final actual = actuals
        .where((a) => a.gameId == member.gameId && a.valid)
        .firstOrNull;
    final live = GameResult.read(context, member.gameId).score;
    final away = actual?.awayScore ?? live?.awayScore;
    final home = actual?.homeScore ?? live?.homeScore;
    if (away == null || home == null) return null;
    final over = actual != null || live?.phase == GamePhase.finalScore;
    return (
      text: '${member.awayCode} $away · ${member.homeCode} $home',
      away: over ? away : null,
      home: over ? home : null,
    );
  }

  void destination(int i) {
    if (i == 3) {
      scroll.animateTo(0, duration: context.qlMotion, curve: Curves.easeOut);
      return;
    }
    if (widget.onDestination != null) {
      widget.onDestination!(i);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final member = memberOf(selected);
    final r = review;
    // The week on the page, for the whole of its life: what is in, what is
    // live, what is to come and what the recap waits for.
    final games = weekGames;
    final recap = games.isEmpty
        ? null
        : WeekRecap.of(games.first.week, [for (final m in games) statusOf(m)]);
    final weeks = this.weeks;
    final status = member == null ? null : statusOf(member);
    // The game selector rides the collapsed title bar too, so compaction
    // never loses it, and the game's score travels with it as the masthead
    // words it: the same menu and line, published to the shell's bar once
    // the frame is done, whenever the game, the games on offer, the finals
    // known or the score and its phase change.
    final controls = widget.collapsedControls;
    if (controls != null) {
      final score = scoreLine(member);
      final key = member == null
          ? null
          : '${member.gameId}|${filteredMembers.map((m) => m.gameId).join(',')}|${actuals.length}'
                '|${score?.text}|${score?.home != null}';
      if (key != publishedPicker || (key != null && controls.value == null)) {
        publishedPicker = key;
        final picker = member == null
            ? null
            : LayoutBuilder(
                builder: (context, box) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // The menu keeps the room it had alone in the bar.
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: box.maxWidth),
                      child: _GameTitleMenu(
                        member: member,
                        members: filteredMembers,
                        status: _status,
                        onSelect: choose,
                        enabled: !widget.embedded && filteredMembers.length > 1,
                        compact: true,
                      ),
                    ),
                    // The bar's 44: the data size, one line, and the score
                    // (with its gap) gives way before the menu does.
                    if (score != null)
                      Flexible(
                        child: ClipRect(
                          child: Padding(
                            padding: const EdgeInsets.only(left: QCompact.gap),
                            // Never cut to dots: short of room the score
                            // scales down.
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: QFinalScoreText(
                                score.text,
                                key: const ValueKey('review-score-collapsed'),
                                away: score.away,
                                home: score.home,
                                style: context.qlType.data,
                                maxLines: 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) controls.value = picker;
        });
      }
    }
    final body = SingleChildScrollView(
      controller: scroll,
      key: const ValueKey('review-scroll'),
      padding: EdgeInsets.fromLTRB(
        0,
        QCompact.of(context) ? 0 : context.qlSpacing.vertical(QSpace.base),
        0,
        // A phone's page ends at the shell's own reserve, the full dock; the
        // desktop dock's room is the desktop's alone.
        QCompact.of(context)
            ? QCompactScrollViewport.tail(context)
            : chatAnalyst == null
            ? 48
            : ConversationDock.footerSpace(context) + 24,
      ),
      // The body on its own layer: a scroll frame moves the recorded page
      // instead of recording all of it again.
      child: RepaintBoundary(
        child: Center(
          child: QPageFrame(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: QCompact.of(context)
                      ? QCompact.blockGap
                      : context.qlSpacing.vertical(QSpace.roomy),
                  children: [
                    if (QCompact.of(context))
                      _compactOpening(
                        member,
                        r,
                        status,
                        weeks: weeks,
                        week: recap == null
                            ? null
                            : WeekRecapCard(recap: recap),
                      )
                    else ...[
                      _header(member, r, weeks),
                      ?(recap == null ? null : WeekRecapCard(recap: recap)),
                    ],
                    // The one state that never resolves is named on the page and
                    // counted out of the week, never left in it as a zero.
                    for (final g in recap?.failed ?? const <GameCardStatus>[])
                      CouldNotLinkCard(game: g, counted: recap!.counted),
                    if (QCompact.of(context))
                      QInsetPanel(
                        key: compactSettlement,
                        treatment: QInsetTreatment.register,
                        label: SettlementWords.resolvedCard,
                        // While the games are still arriving it waits as the
                        // desktop card does, never saying what a link will bring.
                        child: catalogLoading && member == null
                            ? LoadingSurface(
                                label: 'Resolved questions',
                                height: 420,
                                onRetry: retry,
                              )
                            : _events(r),
                      ),
                    if (loading && r != null)
                      Text(
                        'Refreshing the result. The previous linked revision remains visible.',
                        style: context.qlType.caption,
                      ),
                    if (error != null)
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(error!, style: context.qlType.caption),
                          TextButton(
                            onPressed: retry,
                            child: const Text('Retry saved results'),
                          ),
                        ],
                      ),
                    if (catalogLoading && member == null)
                      AnalysisPair(
                        primaryFlex: 4,
                        supportFlex: 3,
                        supportOffset: 0,
                        primary: QInsetPanel(
                          treatment: QInsetTreatment.register,
                          label: SettlementWords.landedCard,
                          child: LoadingSurface(
                            label: 'Saved result',
                            height: 420,
                            layout: SkeletonLayout.review,
                            onRetry: retry,
                          ),
                        ),
                        // A phone has its own card for this above, as below.
                        support: QCompact.of(context)
                            ? null
                            : QInsetPanel(
                                treatment: QInsetTreatment.register,
                                label: SettlementWords.resolvedCard,
                                child: LoadingSurface(
                                  label: 'Resolved questions',
                                  height: 420,
                                  onRetry: retry,
                                ),
                              ),
                      )
                    else if (filteredMembers.isEmpty && members.isNotEmpty) ...[
                      _scope(member),
                      QInsetPanel(
                        treatment: QInsetTreatment.register,
                        label: 'Scope · No matching games',
                        child: Text(
                          '${_scopeName(preferences.scope)}${preferences.teams.isEmpty ? '' : ' · ${preferences.teams.join(' + ')}'} has no matching games. Choose another scope or add a team.',
                          style: context.qlType.body,
                        ),
                      ),
                    ] else ...[
                      AnalysisPair(
                        primaryFlex: 4,
                        supportFlex: 3,
                        // Matched once both hold their settled content; a waiting
                        // card is as tall as what it holds, never stretched to its
                        // neighbour's.
                        equalHeight: r?.matched == true,
                        supportOffset: 0,
                        // A card is as tall as what it holds: the settled figure
                        // sets the pair's floor, a waiting one its own height.
                        primary: QInsetPanel(
                          treatment: QInsetTreatment.register,
                          label: SettlementWords.landedCard,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight:
                                  QCompact.of(context) || r?.matched != true
                                  ? 0
                                  : 420,
                            ),
                            child: _range(r),
                          ),
                        ),
                        support: QCompact.of(context)
                            ? null
                            : QInsetPanel(
                                treatment: QInsetTreatment.register,
                                label: SettlementWords.resolvedCard,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minHeight: r?.matched == true ? 420 : 0,
                                  ),
                                  child: _events(r),
                                ),
                              ),
                      ),
                      // What the settled card's chip rests on, each piece of
                      // evidence by name and value.
                      if (r != null && r.matched)
                        QInsetPanel(
                          key: const ValueKey('review-provenance'),
                          treatment: QInsetTreatment.register,
                          label: ProvenanceWords.panel,
                          child: ProvenanceCard(review: r),
                        ),
                      AnalysisPair(
                        primaryFlex: 4,
                        supportFlex: 3,
                        // Matched to its neighbour only when it holds rows: a
                        // line alone is never stretched to a table's height.
                        equalHeight: r?.matched == true
                            ? r!.playerSettlements.isNotEmpty
                            : playersWaiting?.lines?.isNotEmpty == true,
                        supportOffset: 0,
                        primary: QInsetPanel(
                          treatment: QInsetTreatment.register,
                          label: 'Player settlements · Same saved population',
                          child: ReviewPlayers(
                            review: r,
                            pending: playersWaiting,
                            onRetry: r?.matched == true
                                ? retryPlayers
                                : retryWaiting,
                          ),
                        ),
                        support: QColumn(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          gap: QSpace.base,
                          children: [
                            if (members.isNotEmpty) _scope(member),
                            QInsetPanel(
                              treatment: QInsetTreatment.register,
                              label: 'The surprises · Rarest first',
                              child: ReviewSurprises(review: r),
                            ),
                          ],
                        ),
                      ),
                      if (r != null) ...[
                        QWrap(
                          gap: QSpace.tight,
                          lineGap: QSpace.tight,
                          children: [
                            for (final value in ExplorerMetric.values)
                              ChoiceChip(
                                label: Text(
                                  value == ExplorerMetric.total
                                      ? 'Total points'
                                      : 'Score margin',
                                ),
                                selected: metric == value,
                                onSelected: (_) =>
                                    setState(() => metric = value),
                              ),
                          ],
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () =>
                                openExternalLink(Uri.parse(r.actual.url)),
                            icon: const Icon(Icons.north_east, size: 16),
                            label: Text('Final · ${r.actual.source}'),
                          ),
                        ),

                        if (correctedAt != null)
                          Text(
                            'Final score corrected · ${correctedAt!.toUtc()}. The original forecast is unchanged.',
                            style: context.qlType.caption,
                          ),
                        QWrap(
                          gap: QSpace.base,
                          children: [
                            TextButton.icon(
                              onPressed: () => widget.onExploreGame != null
                                  ? widget.onExploreGame!(r.actual.gameId)
                                  : destination(1),
                              icon: const Icon(Icons.arrow_forward, size: 18),
                              label: const Text('Return to game exploration'),
                            ),
                            TextButton.icon(
                              onPressed: () =>
                                  setState(() => quarters = !quarters),
                              icon: Icon(
                                quarters
                                    ? Icons.expand_less
                                    : Icons.expand_more,
                              ),
                              label: Text(
                                quarters
                                    ? 'Hide quarter details'
                                    : 'View quarter details',
                              ),
                            ),
                          ],
                        ),
                        if (quarters) ReviewProgression(actual: r.actual),
                        ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          title: const Text('Sources and timing'),
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: _sources(r),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ],
                ),
                // The same foot as every other page, after the page's own rhythm.
                if (!widget.embedded)
                  QuantlayFooter(onExplorer: () => destination(1)),
              ],
            ),
          ),
        ),
      ),
    );
    if (widget.embedded) return body;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            if (!PersistentShellScope.contains(context))
              QPageFrame(
                child: QuantlayHeader(
                  expanded: false,
                  selected: 3,
                  animate: false,
                  feed: const LatestStrip(carousel: true),
                  onSelect: destination,
                ),
              ),
            if (!PersistentShellScope.contains(context))
              InnerGamesBar(
                repository: widget.repository.explorer,
                selectedGameId: selected,
                onSelect: choose,
                // The bar names the week the page is on, never another.
                followSelection: true,
              ),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(child: QCompactScrollViewport(child: body)),
                  // Compact: the shell hosts the one conversation sheet.
                  if (chatAnalyst != null &&
                      !QCompact.of(context) &&
                      chatExplorer!.bundle?.member.gameId == selected)
                    Positioned.fill(
                      child: WorkspaceChatDock(
                        analyst: chatAnalyst!,
                        onExplore: () => widget.onExploreGame!(selected!),
                        onBuilds: () {
                          ResearchBuildScope.maybeOf(context)?.show();
                          widget.onExploreGame!(selected!);
                        },
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Compact: the "Game · Where it landed" card, reshaped. Its label is the
  /// kicker, its chip the chip, its result the headline, its actual value the
  /// number, and its linked-forecast line the body. The action opens What
  /// resolved below, by that card's name.
  Widget _compactOpening(
    ExplorerMember? member,
    CompletedReview? r,
    GameCardStatus? status, {
    required List<ReviewWeek> weeks,
    Widget? week,
  }) {
    // Each state in its own words: when a game will be played, where it
    // stands, or what it is waiting for, never a borrowed absence. A final
    // reads as its winner only once it is linked, as the card's headline
    // does; until then it is the card's own line.
    final headline = r == null || !r.matched
        ? error ?? status?.headline ?? 'What happened'
        : _wonBy(r);
    // While the week's games are arriving the card has no game to head it:
    // its headline is the still line, never the page's own title. Its action
    // waits for the card it opens, as it does once the games could not be
    // read.
    final arriving = catalogLoading && member == null;
    final VoidCallback? open = arriving || error != null
        ? null
        : () => QCompact.reveal(context, compactSettlement);
    // The kicker is the card's label and the chip its state, as the card
    // wears them; the card below says what it waits on. Only a game counted
    // out says more here, and says it once.
    final body = status?.state == WeekGameState.couldNotLink
        ? status?.outstanding ?? ''
        : '';
    // The settled card, reshaped: the split band is the scene, the result the
    // headline, the block's own histogram the figure, the placement the
    // number with its claims line as meta. An earlier week's finals are its
    // own, read for it.
    final scores = [
      ...?QuantlayLiveScope.maybeOf(context)?.scores,
      for (final week in pastFinals.values) ...week,
    ];
    final result = r != null && r.matched && r.bundle != null
        ? WeekResult(r.bundle!, scores, r)
        : null;
    final d = r?.distribution(metric);
    final rank = r == null || d == null ? null : d.atOrBelow(r.value(metric));
    final bounded = r != null && r.isBounded ? r.landing(metric) : null;
    final claims = result?.claims;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QCompactPageHeader(
          title: 'What happened',
          eyebrow: _eyebrow,
          // The week's menu on the kicker's own line, so the title keeps
          // the line every page's title has. Until the week is known that
          // line is held for it, so the title does not move when it lands.
          eyebrowOverlay: _weekControl(weeks, compact: true),
          eyebrowControl: _weekArriving
              ? Padding(
                  padding: const EdgeInsets.only(
                    top: QCompact.headerGap,
                    bottom: 4,
                  ),
                  child: LoadingLine(
                    label: 'the week',
                    style: QCompact.kicker(context),
                    widthFactor: .28,
                  ),
                )
              : null,
          below: _weekLine(),
        ),
        // The game selector, its score and its state, directly beneath the
        // title as the desktop masthead carries them.
        if (member != null) ...[
          _gameControls(member, status),
          const SizedBox(height: QCompact.blockGap),
        ],
        if (week != null) ...[week, const SizedBox(height: QCompact.blockGap)],
        if (result != null && result.settled && d != null && rank != null)
          // The settled card opens on its result: no team band above it.
          QCompactSceneHero(
            key: const ValueKey('review-settled-card'),
            headline: headline,
            chip: statusChip(status),
            // The landing's own figure, heard as the card's is.
            figure: Semantics(
              image: true,
              label: ReviewRange.spoken(d, r!.value(metric)),
              child: SizedBox(
                height: 42,
                child: CustomPaint(
                  painter: MiniDistribution(
                    d,
                    r.value(metric),
                    context.qlColors.chartContext,
                    QuantlayCarouselTheme.of(context).edge,
                  ),
                ),
              ),
            ),
            // The percentile named for its measure, as the landing names it.
            number: percentileLabel(rank),
            meta:
                '${SettlementWords.percentileForLine(_measureOf(r))}${claims == null ? '' : ' · ${SettlementWords.receiptClaims(claims.$2, claims.$1)}'}',
            // The card it opens, by the name the card wears.
            action: SettlementWords.resolvedName,
            onPressed: open,
          )
        else
          QCompactHero(
            kicker: SettlementWords.landedCard,
            chip: statusChip(status),
            headline: headline,
            pending: arriving
                ? LoadingLine(
                    label: 'the game',
                    style: QCompact.headline(context),
                  )
                : null,
            body: body,
            // A forecast that saved bounds places the final as a range of
            // percentiles, never a point.
            number: r == null
                ? null
                : bounded != null
                ? (bounded.$1 == bounded.$2
                      ? percentileLabel(bounded.$1)
                      : '${percentileLabel(bounded.$1)}–${percentileLabel(bounded.$2)}')
                : '${r.value(metric)}',
            meta: r == null
                ? null
                : bounded != null
                ? SettlementWords.boundedMeta(
                    _measureOf(r),
                    '${reviewNumber(r.bounded!.unresolved * 100)}%',
                  )
                : SettlementWords.actualOf(
                    total: metric == ExplorerMetric.total,
                    home: r.actual.home,
                    away: r.actual.away,
                  ),
            // The card it opens, by the name the card wears.
            action: SettlementWords.resolvedName,
            onPressed: open,
          ),
      ],
    );
  }

  /// Whether the week on the page is still on its way: the catalog is being
  /// read, or the published week has not answered. Neither once the page
  /// has a week, or could not read one.
  bool get _weekArriving {
    if (shownWeek != null || error != null) return false;
    if (catalogLoading) return true;
    final publication = context
        .getInheritedWidgetOfExactType<PublishedWeekScope>()
        ?.notifier;
    return publication != null &&
        publication.value == null &&
        publication.error == null;
  }

  /// The kicker's words: the week on the page.
  String get _eyebrow => switch (shownWeek) {
    (final season, final number)? => 'Week $number · $season',
    null => '',
  };

  /// The kicker as the week's control: the season's weeks, as the game
  /// selector beside the title offers the week's games. One week alone is
  /// the kicker's words, nothing to open.
  Widget? _weekControl(List<ReviewWeek> weeks, {bool compact = false}) {
    final shown = shownWeek;
    if (shown == null) return null;
    return _WeekMenu(
      week: shown,
      weeks: weeks,
      onSelect: pickWeek,
      enabled: !widget.embedded && weeks.length > 1,
      compact: compact,
    );
  }

  /// Where a week change landed when it could not keep the matchup, why the
  /// address's week did not open, or that an earlier week's finals did not
  /// come back from the feed.
  Widget? _weekLine() {
    final shown = shownWeek;
    final line =
        weekLine ??
        (shown != null && pastUnread.contains(shown)
            ? SettlementWords.weekFinalsUnread(shown.$2)
            : null);
    return line == null
        ? null
        : Text(
            line,
            key: const ValueKey('review-week-line'),
            style: context.qlType.caption,
          );
  }

  QPageMasthead _header(
    ExplorerMember? member,
    CompletedReview? r,
    List<ReviewWeek> weeks,
  ) {
    final status = member == null ? null : statusOf(member);
    return QPageMasthead(
      key: const ValueKey('review-masthead'),
      title: 'What happened',
      // Two selectors in a row, week then game: the kicker is the week's.
      eyebrow: _eyebrow,
      eyebrowControl: _weekControl(weeks),
      supporting: _weekLine(),
      controls: _gameControls(member, status),
    );
  }

  /// The game selector with the game's score and its state beside it: the
  /// masthead's controls on the desktop, the title's next line on a phone.
  Widget _gameControls(ExplorerMember? member, GameCardStatus? status) {
    final score = scoreLine(member);
    return QWrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      gap: QSpace.base,
      lineGap: QSpace.snug,
      children: [
        if (member != null)
          _GameTitleMenu(
            member: member,
            members: filteredMembers,
            status: _status,
            onSelect: choose,
            enabled: !widget.embedded && filteredMembers.length > 1,
          ),
        QColumn(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          gap: QSpace.tight,
          children: [
            if (score != null)
              QFinalScoreText(
                score.text,
                away: score.away,
                home: score.home,
                style: context.qlType.score,
              ),
            // The chip names the game's state, and its provenance tier
            // once settled; with no state from the feed, it claims none.
            // The kicker is the week's.
            ?statusChip(status),
          ],
        ),
      ],
    );
  }

  String _status(String id) {
    final m = memberOf(id);
    return m == null ? '' : statusOf(m).menuLine;
  }

  String _scopeName(ReviewScope scope) => switch (scope) {
    ReviewScope.everything => 'Everything',
    ReviewScope.following => 'Following',
    ReviewScope.saved => 'Saved by me',
    ReviewScope.surprises => 'Surprises',
  };

  /// The scope counts the week on the page, as the game menu lists it.
  Widget _scope(ExplorerMember? member) {
    final games = weekGames;
    final teams = <String>{
      for (final m in games) ...[m.awayCode, m.homeCode],
    }.toList()..sort();
    final shown = <String>{
      ...preferences.teams,
      if (member != null) ...[member.awayCode, member.homeCode],
    };
    return QInsetPanel(
      treatment: QInsetTreatment.register,
      label: 'Scope · Whose results are on screen',
      child: QColumn(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: [
          QWrap(
            gap: QSpace.tight,
            lineGap: QSpace.tight,
            children: [
              for (final scope in ReviewScope.values)
                ChoiceChip(
                  key: ValueKey('review-scope:${scope.name}'),
                  label: Text(
                    '${_scopeName(scope)} · ${games.where((m) => preferences.matches(m, reviews[m.gameId], scope: scope)).length}',
                  ),
                  selected: preferences.scope == scope,
                  onSelected: (_) =>
                      changeScope(() => preferences.scope = scope),
                ),
            ],
          ),
          QWrap(
            gap: QSpace.tight,
            lineGap: QSpace.tight,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final team in shown)
                FilterChip(
                  key: ValueKey('review-team:$team'),
                  label: Text(team),
                  selected: preferences.teams.contains(team),
                  onSelected: (_) => changeScope(
                    () => preferences.toggle(preferences.teams, team),
                  ),
                ),
              MenuAnchor(
                menuChildren: [
                  for (final team in teams)
                    MenuItemButton(
                      onPressed: () => changeScope(
                        () => preferences.toggle(preferences.teams, team),
                      ),
                      leadingIcon: Icon(
                        preferences.teams.contains(team)
                            ? Icons.check
                            : Icons.add,
                        size: 18,
                      ),
                      child: Text(team),
                    ),
                ],
                builder: (context, controller, _) => OutlinedButton.icon(
                  onPressed: () => controller.isOpen
                      ? controller.close()
                      : controller.open(),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Team'),
                ),
              ),
              if (preferences.teams.isNotEmpty)
                TextButton(
                  onPressed: () => changeScope(preferences.teams.clear),
                  child: const Text('All teams'),
                ),
            ],
          ),
          if (member != null)
            QWrap(
              gap: QSpace.tight,
              children: [
                // Following is a state that stays on, so each team is a
                // toggle, selected while it is followed.
                for (final team in [member.awayCode, member.homeCode])
                  FilterChip(
                    selected: preferences.following.contains(team),
                    onSelected: (_) => changeScope(
                      () => preferences.toggle(preferences.following, team),
                    ),
                    label: Text(
                      '${preferences.following.contains(team) ? 'Following' : 'Follow'} $team',
                    ),
                  ),
                QAction(
                  role: QActionRole.save,
                  selected: preferences.saved.contains(member.gameId),
                  onPressed: () => changeScope(
                    () => preferences.toggle(preferences.saved, member.gameId),
                  ),
                  icon: preferences.saved.contains(member.gameId)
                      ? Icons.bookmark
                      : Icons.bookmark_border,
                  label: preferences.saved.contains(member.gameId)
                      ? 'Saved on this device'
                      : 'Save this game',
                ),
              ],
            ),
          Text(
            'Teams add together. Scope narrows those games. Follows and saves stay on this device.',
            style: context.qlType.caption,
          ),
        ],
      ),
    );
  }

  /// What resolved: the linked settlement's questions, or the waiting
  /// game's saved questions with their result drawn empty.
  Widget _events(CompletedReview? r) => ReviewEvents(
    review: r,
    pending: waitingForecast,
    unread: r?.matched != true && waitingFor == selected && waitingUnread,
  );

  Widget _range(CompletedReview? r) {
    final type = context.qlType;
    final game = memberOf(selected);
    final status = game == null ? null : statusOf(game);
    if (r == null || !r.matched) return _waiting(r, status);
    final d = r.distribution(metric);
    // The sides by name, so a margin's reading names its winner.
    final named = memberOf(r.actual.gameId);
    final sides = metric == ExplorerMetric.margin
        ? (named?.away ?? r.actual.away, named?.home ?? r.actual.home)
        : null;
    if (QCompact.of(context)) {
      return QColumn(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.base,
        children: [
          QWrap(
            alignment: WrapAlignment.spaceBetween,
            gap: QSpace.snug,
            children: [
              QFinalScoreText(
                '${r.actual.away} ${r.actual.awayScore} · ${r.actual.home} ${r.actual.homeScore} · FINAL',
                away: r.actual.awayScore,
                home: r.actual.homeScore,
                style: type.metadata,
              ),
              ?statusChip(status),
            ],
          ),
          if (d != null)
            ReviewRange(
              distribution: d,
              actual: r.value(metric),
              percentileFor: _measureOf(r),
              unit: metric == ExplorerMetric.total
                  ? 'Combined points'
                  : '${r.actual.home} − ${r.actual.away} points',
              sides: sides,
            )
          else
            ?_bounded(r),
        ],
      );
    }
    return QColumn(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.base,
      children: [
        QWrap(
          alignment: WrapAlignment.spaceBetween,
          gap: QSpace.snug,
          children: [
            Text(_wonBy(r), style: type.headline),
            QFinalScoreText(
              '${r.actual.away} ${r.actual.awayScore} · ${r.actual.home} ${r.actual.homeScore} · FINAL',
              away: r.actual.awayScore,
              home: r.actual.homeScore,
              style: type.metadata,
            ),
            ?statusChip(status),
          ],
        ),
        if (d != null) ...[
          ReviewRange(
            distribution: d,
            actual: r.value(metric),
            percentileFor: _measureOf(r),
            unit: metric == ExplorerMetric.total
                ? 'Combined points'
                : '${r.actual.home} − ${r.actual.away} points',
            sides: sides,
          ),
        ] else if (_bounded(r) case final bounded?)
          bounded
        else ...[
          Text('${r.value(metric)}', style: type.dataLarge),
          Text(
            SettlementWords.actualOf(
              total: metric == ExplorerMetric.total,
              home: r.actual.home,
              away: r.actual.away,
            ),
            style: type.body,
          ),
          if ((status?.outstanding ?? r.reason) case final line?)
            Text(line, style: type.body),
        ],
      ],
    );
  }

  /// The landing card before its settlement is linked. Not a skeleton and
  /// not an absence: its headline and its one chip, then the figure the
  /// final will mark (the saved distribution the pregame receipt names,
  /// grey, the axis the final lands on drawn and empty) and one line saying
  /// what the world has not delivered yet. With nothing saved to draw, or a
  /// game counted out, the card is its headline and one line, no taller.
  Widget _waiting(CompletedReview? r, GameCardStatus? status) {
    final type = context.qlType;
    final game = memberOf(selected);
    final awaited = status?.awaited == true, waits = status?.waiting;
    final line = awaited ? waits : status?.outstanding ?? r?.reason;
    final forecast = awaited ? waitingForecast : null;
    final d = forecast?.distribution(metric);
    final bounded = forecast?.bounded;
    return QColumn(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.base,
      children: [
        QWrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          gap: QSpace.snug,
          children: [
            QFinalScoreText(
              error ?? status?.headline ?? 'What happened',
              key: const ValueKey('review-card-headline'),
              away: error == null ? status?.finalAway : null,
              home: error == null ? status?.finalHome : null,
              style: type.headline,
            ),
            ?statusChip(status),
          ],
        ),
        if (d != null)
          WaitingRange(
            distribution: d,
            line: waits,
            ends: metric == ExplorerMetric.margin && game != null
                ? (game.awayCode, game.homeCode)
                : null,
          )
        else if (bounded != null)
          BoundedRange.waiting(
            waiting: waits,
            unresolved: bounded.unresolved,
            lines: [for (final (t, _, _) in bounded.ladder(metric)) t],
          )
        else ...[
          ?(line == null ? null : Text(line, style: type.body)),
          if (waitingUnread && waitingFor == selected)
            Text(SettlementWords.forecastUnread, style: type.body),
        ],
      ],
    );
  }

  /// A linked final's headline, on the card and on the phone's opening
  /// alike: its winner by the saved catalog's name, else the final's own.
  String _wonBy(CompletedReview r) {
    final member = members
        .where((m) => m.gameId == r.actual.gameId)
        .firstOrNull;
    return SettlementWords.wonBy(
      r.actual.margin > 0
          ? member?.home ?? r.actual.home
          : member?.away ?? r.actual.away,
      r.actual.margin,
    );
  }

  /// The measure a landing's percentile is named for: the home side for a
  /// margin, TOTAL for the total.
  String _measureOf(CompletedReview r) =>
      metric == ExplorerMetric.margin ? r.actual.home : 'TOTAL';

  /// Where the final landed in a forecast that saved bounds: its range of
  /// percentiles on the measure shown, never a point; none otherwise.
  Widget? _bounded(CompletedReview r) {
    final landing = r.landing(metric), saved = r.bounded;
    if (!r.isBounded || landing == null || saved == null) return null;
    return BoundedRange(
      landing: landing,
      actual: r.value(metric),
      unresolved: saved.unresolved,
      percentileFor: _measureOf(r),
      unit: metric == ExplorerMetric.total
          ? 'Combined points'
          : '${r.actual.home} − ${r.actual.away} points',
      lines: saved.finalScoreMass == null
          ? [for (final (t, _, _) in saved.ladder(metric)) t]
          : null,
    );
  }

  Widget _sources(CompletedReview r) => QColumn(
    crossAxisAlignment: CrossAxisAlignment.start,
    gap: QSpace.snug,
    children: [
      Text(
        'Final observation · ${r.actual.updatedAt.toUtc()} · ${r.actual.source}\nRevision · ${r.actual.revision}',
        style: context.qlText.bodyMedium,
      ),
      if (r.actual.identity != null)
        Text(
          'Event ${r.actual.identity!.provider}:${r.actual.identity!.eventId} · '
          'Kickoff ${r.actual.identity!.kickoff}',
          style: context.qlText.bodySmall,
        ),
      if (r.matched) ...[
        // An attested run was never published with a receipt: its run
        // time, never a publication time; the evidence card names the rest.
        Text(
          r.tier == ProvenanceTier.attested
              ? 'Forecast issued · ${r.issueAt!.toUtc()}\n'
                    '${ProvenanceWords.runAt('${r.receipt!.publishedAt.toUtc()}')}'
              : 'Forecast issued · ${r.issueAt!.toUtc()}\nPublished · ${r.receipt!.publishedAt.toUtc()}\n'
                    'Information cutoff · ${r.receipt!.informationCutoff.toUtc()}',
          style: context.qlText.bodyMedium,
        ),
        Text(
          'Original forecast · ${r.receipt!.id}\nDigest · ${r.receipt!.digest}',
          style: context.qlText.bodySmall,
        ),
        if (r.tier == ProvenanceTier.verified)
          TextButton(
            onPressed: () =>
                openExternalLink(Uri.parse(r.receipt!.publicationEvidence)),
            child: const Text('Publication receipt'),
          ),
      ] else
        Text(
          'Issue time alone does not prove pregame publication. No range or pregame chance is inferred from it.',
          style: context.qlText.bodyMedium,
        ),
    ],
  );
}

/// The matchup is a compact control beside the section title.
class _GameTitleMenu extends StatelessWidget {
  const _GameTitleMenu({
    required this.member,
    required this.members,
    required this.status,
    required this.onSelect,
    this.enabled = true,
    this.compact = false,
  });
  final bool enabled;

  /// In the collapsed title bar: the team codes rather than the names, its
  /// own keys beside the masthead's copy, and the bar's own scale. It draws
  /// 34 tall, like the bar's help circle, inside the same 44 target, with
  /// smaller crests and type, so it never fills the bar edge to edge.
  final bool compact;

  /// The bar's control height, matching its help circle.
  static const compactHeight = 34.0;
  final ExplorerMember member;
  final List<ExplorerMember> members;
  final String Function(String gameId) status;
  final ValueChanged<ExplorerMember> onSelect;

  @override
  Widget build(BuildContext context) => MenuAnchor(
    key: ValueKey(compact ? 'review-picker-collapsed' : 'review-picker'),
    consumeOutsideTap: true,
    // A week is sixteen games: the menu holds eight and a half of them and
    // scrolls, so it opens beneath the title instead of climbing the page.
    style: const MenuStyle(
      maximumSize: WidgetStatePropertyAll(Size(560, 8.5 * 48 + 16)),
    ),
    menuChildren: [
      for (final m in members)
        MenuItemButton(
          key: ValueKey('review-pick:${m.gameId}'),
          leadingIcon: m.gameId == member.gameId
              ? const Icon(Icons.check, size: 20)
              : const SizedBox(width: 20),
          onPressed: () => onSelect(m),
          child: Text('${m.away} at ${m.home} · ${status(m.gameId)}'),
        ),
    ],
    builder: (context, controller, _) => MergeSemantics(
      child: Semantics(
        expanded: enabled ? controller.isOpen : null,
        label: enabled ? 'All games this week' : 'Selected game',
        child: OutlinedButton(
          key: ValueKey(compact ? 'review-title-collapsed' : 'review-title'),
          onPressed: enabled
              ? () => controller.isOpen ? controller.close() : controller.open()
              : null,
          style: compact
              ? QuantlayComponentThemes.scopeSelector(context).copyWith(
                  visualDensity: VisualDensity.standard,
                  minimumSize: const WidgetStatePropertyAll(
                    Size(0, compactHeight),
                  ),
                  fixedSize: const WidgetStatePropertyAll(
                    Size.fromHeight(compactHeight),
                  ),
                  padding: WidgetStatePropertyAll(
                    EdgeInsets.symmetric(
                      horizontal: context.qlSpacing.horizontal(QSpace.snug),
                    ),
                  ),
                )
              : QuantlayComponentThemes.scopeSelector(context),
          child: QRow(
            mainAxisSize: MainAxisSize.min,
            gap: compact ? QSpace.tight : QSpace.snug,
            children: [
              SizedBox(
                width: compact ? 26 : 32,
                height: compact ? 16 : 20,
                child: Stack(
                  children: [
                    QTeamCrest(member.awayCode, size: compact ? 16 : 20),
                    Positioned(
                      left: compact ? 10 : 12,
                      child: QTeamCrest(
                        member.homeCode,
                        size: compact ? 16 : 20,
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: Text(
                  compact
                      ? '${member.awayCode} at ${member.homeCode}'
                      : '${member.away} at ${member.home}',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: compact
                      ? context.qlType.label
                      : context.qlType.labelMultiline,
                ),
              ),
              if (enabled)
                Icon(
                  controller.isOpen ? Icons.expand_less : Icons.expand_more,
                  size: compact ? 18 : 20,
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The week is the kicker above the title, and its control: the season's
/// weeks, as the game selector beside the title offers the week's games one
/// level down. A week the product published no forecasts for is listed and
/// says so; it never opens empty.
class _WeekMenu extends StatelessWidget {
  const _WeekMenu({
    required this.week,
    required this.weeks,
    required this.onSelect,
    this.enabled = true,
    this.compact = false,
  });
  final (int, int) week;
  final List<ReviewWeek> weeks;
  final ValueChanged<ReviewWeek> onSelect;
  final bool enabled;

  /// In the phone's header: the compact kicker, laid over the kicker's words
  /// so the title keeps its line (QCompactPageHeader.eyebrowOverlay). Its
  /// target takes the header's gap above the kicker and the 4 beneath it,
  /// and under a finger reaches on over the top of the title row.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final style = compact ? QCompact.kicker(context) : context.qlType.kicker;
    final label = Text(
      'Week ${week.$2} · ${week.$1}'.toUpperCase(),
      style: style,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
    );
    // The header's own gap, kept by the kicker's words or its target.
    final gap = compact
        ? const EdgeInsets.only(top: QCompact.headerGap, bottom: 4)
        : EdgeInsets.zero;
    if (!enabled) return Padding(padding: gap, child: label);
    return MenuAnchor(
      key: const ValueKey('review-week-picker'),
      consumeOutsideTap: true,
      // A season is eighteen weeks: the menu holds eight and a half of them
      // and scrolls, as the game menu does.
      style: const MenuStyle(
        maximumSize: WidgetStatePropertyAll(Size(420, 8.5 * 48 + 16)),
      ),
      menuChildren: [
        for (final w in weeks)
          MenuItemButton(
            key: ValueKey('review-week:${w.week}'),
            leadingIcon: w.key == week
                ? const Icon(Icons.check, size: 20)
                : const SizedBox(width: 20),
            // Listed, never opened empty: its line says why.
            onPressed: w.opens ? () => onSelect(w) : null,
            child: Text('Week ${w.week} · ${w.line}'),
          ),
      ],
      builder: (context, controller, _) => MergeSemantics(
        child: Semantics(
          expanded: controller.isOpen,
          label: 'All weeks this season',
          child: TextButton(
            key: const ValueKey('review-week'),
            onPressed: () =>
                controller.isOpen ? controller.close() : controller.open(),
            // The kicker's own face and place: flush with the title, 24 to
            // a pointer, a finger's target under a finger. On the phone the
            // header's gap is part of the target and the words keep the
            // kicker's line at its top; what a finger needs beyond that
            // overlaps the title row, never moves it.
            style: QuantlayComponentThemes.actionLink(context).copyWith(
              minimumSize: WidgetStatePropertyAll(
                Size(0, QDevice.atLeast(compact ? gap.vertical + 12 : 24)),
              ),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              alignment: compact ? Alignment.topLeft : Alignment.centerLeft,
              padding: WidgetStatePropertyAll(gap),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 2,
              children: [
                Flexible(child: label),
                Icon(
                  controller.isOpen ? Icons.expand_less : Icons.expand_more,
                  size: 14,
                  color: style.color,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
