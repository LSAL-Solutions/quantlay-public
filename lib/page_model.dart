import 'features/week_analysis/week_analysis.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;

import 'features/calculations/forecast_calculator.dart'
    show compactMemoryBudget;
import 'backend/backend_readings.dart';
import 'backend/backend_week.dart';
import 'features/explorer/explorer_bundle.dart';
import 'features/explorer/explorer_controller.dart';
import 'features/explorer/explorer_repository.dart';
import 'features/explorer/game_view.dart';
import 'features/homepage/home_analysis.dart';
import 'features/homepage/slate_schedule.dart' show weekLinkOverride;
import 'features/live/live_feed.dart';
import 'features/venue/game_weather_source.dart';
import 'features/navigation/section_router.dart';
import 'features/published_week/published_week.dart';
import 'features/reading/game_reading_repository.dart';
import 'features/reading/reading_model.dart';
import 'backend/backend_record.dart';
import 'features/workspace/analyst_controller.dart';
import 'platform/boot_trail.dart';
import 'platform/main_thread_decode.dart';

/// The page's state and the flows that move it: which section shows, the
/// game the one explorer reads, the week the feed names and when the page
/// takes a new one, and the reads a landing chip or a shared view asks for.
/// The page widget draws from it and hands it the reader's asks; nothing
/// here knows a widget.
class QuantlayPageModel extends ChangeNotifier {
  QuantlayPageModel({
    SectionNavigation? navigation,
    ExplorerRepository? explorerRepository,
    PublishedWeekRepository? publishedWeekRepository,
  }) : ownsNavigation = navigation == null,
       navigation = navigation ?? SectionNavigation() {
    if (explorerRepository == null || publishedWeekRepository != null) {
      publishedWeek = PublishedWeekController(
        repository: publishedWeekRepository,
      );
    }
    // The running site reads the backend: the week, each game's current forecast and its reading. Injected
    // repositories (tests, offline fixtures) keep their bundled readings.
    final backend = explorerRepository == null ? BackendGameReadings() : null;
    readings = backend ?? GameReadingRepository(assets: explorerRepository!.assets);
    explorer = ExplorerController(
      repository: explorerRepository ??
          ExplorerRepository(marginalSources: backend!.marginalSource, scheduleSource: BackendSchedule().season),
    );
    _destination = this.navigation.selected;
    homepage = HomepageRepository(assets: explorer.repository.assets);
    explorer.addListener(explorerChanged);
    weekLinkOverride.addListener(explorerChanged);
    // Injected archive repositories stay offline unless a weekly source is
    // explicitly provided. The running site follows the admitted publication.
    if (publishedWeek != null) {
      final selected = this.navigation.uri.queryParameters['game'];
      if (selected != null) publishedWeek!.select(selected);
      publishedWeek!.addListener(publishedWeekChanged);
    }
  }

  final SectionNavigation navigation;
  final bool ownsNavigation;
  late final ExplorerController explorer;
  PublishedWeekController? publishedWeek;
  late final HomepageRepository homepage;
  late final pageAnalyst = WorkspaceAnalyst(explorer, readings: readings);

  /// Each game's reading (its current forecast), and the game page's view model over them.
  late final GameReadingRepository readings;

  /// The week for readers: the Desk's published analyses.
  late final weekAnalysis = WeekAnalysisRepository(
    assets: explorer.repository.assets,
  );
  late final gameReading = GameReadingModel(
    explorer: explorer,
    repository: readings,
    reads: weekAnalysis,
  );

  /// The forecast record from the backend: the week's strip reads where each
  /// final landed through it, and the track record its season.
  final record = BackendRecord();
  bool _disposed = false;

  /// The section the page shows. It follows the navigation, once a
  /// section's code is here.
  int get destination => _destination;
  int _destination = 0;
  set destination(int value) {
    if (_destination == value) return;
    _destination = value;
    notifyListeners();
  }

  bool applyingPublication = false, gameReadStarted = false;

  /// A phone on the landing page holds back the week's game read: the page
  /// shows none of it, and the game's population (several megabytes of
  /// simulated paths, decoded in the worker and held on both sides) is
  /// what a phone can least afford. The read starts when the reader leaves
  /// for a page that shows a game.
  bool gameReadDeferred = false;
  bool get deferGameRead =>
      compactMemoryBudget && destination == SectionNavigation.landing;
  String? appliedPublicationDigest;

  /// The game the slate's hero holds, as the feed's week entry names it:
  /// the one in play, the week's own on its day, the one just settled,
  /// tonight's game, or the next kickoff. The home page follows it while it
  /// has a saved forecast in the published week, else the week's featured
  /// game.
  String? slateHero;
  String homeGame(PublishedWeek week) {
    final hero = slateHero;
    return hero != null && week.contains(hero) ? hero : week.featuredGameId;
  }

  /// The week the page shows, held from load or from the last return to the
  /// page: a new week, and a new game for the hero, are taken only then,
  /// never while someone is reading (NEVER CUT OVER MID-READ). Within the
  /// week the entry updates as it lands: a kickoff, a final, a link.
  WeekEntry? shownEntry;

  /// A cutover may be taken: from load until the feed first answers, and
  /// again on every return to the page.
  bool cutoverDue = true;

  /// The home page's game may move to the slate's hero on the next
  /// publication pass: on load, on return, and when a cutover is taken.
  bool heroDue = true;

  /// The game the reader last had on the Games page. The week page's hero
  /// loads its game into the one explorer both pages read, so going back to
  /// Games returns to this game, not to whatever the hero put there.
  String? gamesGame;

  /// The ticker's season calendar, in its order, for the compact swipe.
  List<ExplorerMember> season = const [];
  List<ExplorerMember>? catalogMembers;
  Future<List<HomeAnalysis>>? currentAnalyses;

  /// The feed has answered, with or without a week entry: it has served an
  /// envelope or failed to, or there is no feed to wait on.
  bool feedAnswered(LiveFeedRepository? feed) =>
      feed == null ||
      feed.source == null ||
      feed.preview ||
      feed.lastSuccess != null ||
      feed.health == FeedHealth.offline;

  /// The published week has answered: with the week, or with a failure the
  /// week page says with its retry, or there is no published week to wait
  /// on (an injected archive). Until it has, the week page waits in its
  /// own shape, never as "the week opens once its forecasts are saved"
  /// (owner 2026-10-21: "the old UI shows until the new loads").
  bool get publishedWeekAnswered => switch (publishedWeek) {
    null => true,
    final week => week.value != null || week.error != null,
  };

  /// The week entry the page presents. Read while the page builds, so it
  /// never notifies: a cutover it takes lands after the frame.
  WeekEntry? presentEntry(LiveFeedRepository? feed) {
    final latest = feed == null || feed.preview ? null : feed.week;
    final held = shownEntry;
    final sameWeek =
        held != null &&
        latest != null &&
        held.season == latest.season &&
        held.week == latest.week;
    if (latest != null && (cutoverDue || held == null || sameWeek)) {
      shownEntry = latest;
    }
    if (cutoverDue && feedAnswered(feed)) {
      cutoverDue = false;
      bootTrail(
        shownEntry == null
            ? 'feed: no week entry'
            : 'feed: week ${shownEntry!.week} ${shownEntry!.state.wire}',
      );
      final hero = shownEntry?.hero;
      slateHero = hero != null && hero.saved ? hero.gameId : null;
      heroDue = true;
      if (publishedWeek?.value != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_disposed && destination == 0) publishedWeekChanged();
        });
      }
    }
    return shownEntry;
  }

  /// The newest forecast the site names for [gameId]: the published
  /// week's, or for a game of the week before still open (a late game in
  /// play when the next week is published), the catalog's (owner
  /// 2026-10-05: ATL at NO "game ended but still shows live", its page
  /// stuck on "its reading follows it" after week 5 was published).
  String? newestDigest(String gameId) =>
      explorer.publishedMember(gameId)?.digest ??
      catalogMembers?.where((m) => m.gameId == gameId).firstOrNull?.digest;

  /// Whether the site names a newer forecast for [gameId] than the one the
  /// page holds.
  bool savedAgain(String gameId) {
    final published = newestDigest(gameId);
    final shown = explorer.cardIdentity?.member.digest;
    return published != null &&
        published.isNotEmpty &&
        shown != null &&
        explorer.requestedGameId == gameId &&
        published != shown;
  }

  void publishedWeekChanged() {
    final source = publishedWeek!;
    final next = source.value;
    if (next != null) {
      applyingPublication = true;
      try {
        if (appliedPublicationDigest != next.digest) {
          appliedPublicationDigest = next.digest;
          bootTrail('published week ${next.week}');
          // A game or a forecast changed: what was read of them goes, and the open game's reading follows its
          // current forecast.
          explorer.repository.invalidatePublication();
          readings.invalidate();
          gameReading.refresh();
          explorer.registerPublishedMembers(next.members);
          GameWeatherSource.learnStadiums(next.stadiums);
          if (gameReadStarted && next.contains(explorer.requestedGameId)) {
            unawaited(explorer.load(explorer.requestedGameId));
          }
        }
        // The home page takes the slate's hero on load and on return; in
        // between it keeps the game it shows, so neither a publication nor
        // a new hero moves the page under a reader.
        final String? selected;
        if (destination == 0) {
          selected = heroDue || !gameReadStarted
              ? homeGame(next)
              : explorer.requestedGameId;
          heroDue = false;
        } else {
          selected = source.selectedGameId;
        }
        if (selected != null &&
            (!gameReadStarted || explorer.requestedGameId != selected)) {
          if (deferGameRead) {
            gameReadDeferred = true;
          } else {
            gameReadStarted = true;
            unawaited(explorer.load(selected));
          }
        } else if (selected != null && savedAgain(selected)) {
          // The open game's forecast was saved again in this publication:
          // open the new version, so the forecast on screen and its reading
          // (which follows the newest forecast) agree. Owner 2026-10-01: a
          // page left open turned to "its reading follows it" until another
          // game was opened.
          unawaited(explorer.load(selected));
        }
      } finally {
        applyingPublication = false;
      }
    } else if (source.error != null && !gameReadStarted) {
      if (deferGameRead) {
        gameReadDeferred = true;
      } else {
        gameReadStarted = true;
        unawaited(explorer.load(leadGameId));
      }
    }
    if (!_disposed) notifyListeners();
  }

  /// Compact: a sideways swipe on the Games page moves the ticker's
  /// selection to the neighbouring saved game and loads it in place, as a
  /// tap on its pill does. Left goes forward through the season.
  void swipeGame(int step) {
    final saved = [
      for (final m in publishedWeek?.value?.members ?? season)
        if (m.openable) m,
    ];
    if (saved.isEmpty) return;
    final current = saved.indexWhere(
      (m) => m.gameId == explorer.requestedGameId,
    );
    final next = current < 0
        ? (step > 0 ? 0 : saved.length - 1)
        : current + step;
    if (next < 0 || next >= saved.length) return;
    final member = saved[next];
    navigation.show(1, game: member.gameId);
    if (explorer.requestedGameId != member.gameId) {
      explorer.load(member.gameId, expectedDigest: member.digest);
    }
  }

  /// What the page reads of the game's controller when it builds: a notice
  /// that moves none of it rebuilds the blocks that listen, not the page.
  Object? explorerSeen;

  /// The game and published version last reopened by [explorerChanged], so
  /// a version that will not line up is reopened once, never in a loop.
  String? reopenedVersion;

  /// Opens the newest version of the open game when the site names one
  /// the page does not hold, once per version.
  void reopenSavedAgain() {
    final game = explorer.requestedGameId;
    final newest = newestDigest(game);
    if (!applyingPublication &&
        !explorer.loading &&
        savedAgain(game) &&
        reopenedVersion != '$game@$newest') {
      reopenedVersion = '$game@$newest';
      unawaited(explorer.load(game));
    }
  }

  void explorerChanged() {
    final source = publishedWeek;
    if (!applyingPublication &&
        destination != 0 &&
        source?.value != null &&
        source!.selectedGameId != explorer.requestedGameId) {
      source.select(explorer.requestedGameId);
    }
    // A first load can finish on the build's own forecast after the
    // published week arrived: the week's check ran while nothing was shown
    // yet, so the page sat on "its reading follows it" until another game
    // was opened (owner 2026-10-01). Once the forecast is in, the same check
    // runs here and opens the published version, once per version.
    reopenSavedAgain();
    final seen = (
      explorer.requestedGameId,
      explorer.bundle?.snapshotKey,
      explorer.loading,
      explorer.error,
      explorer.question,
      explorer.cardIdentity?.snapshotKey,
      explorer.hasFilter,
    );
    if (seen == explorerSeen) return;
    explorerSeen = seen;
    if (!_disposed) notifyListeners();
  }

  /// The navigation moved, before the page follows it: what the section
  /// being left leaves behind.
  void leaving() {
    // Leaving Games: keep the game it showed for the way back.
    if (destination == 1 && navigation.selected != 1) {
      gamesGame = explorer.requestedGameId;
    }
    // A return to the page: the week and the hero's game may move now.
    if (navigation.selected == 0 && destination != 0) {
      cutoverDue = true;
      heroDue = true;
    }
  }

  /// The navigation moved: the reads the arriving section asks for.
  void arriving() {
    if (navigation.selected == 0 && publishedWeek?.value != null) {
      publishedWeekChanged();
    }
    final game = navigation.uri.queryParameters['game'];
    if (navigation.selected == 1 && game != null) {
      publishedWeek?.select(game);
    }
    // Leaving the landing page on a phone: the game read it held back
    // starts now, for the page arriving. The week page reads its own hero
    // above; a named game is read below.
    if (gameReadDeferred && navigation.selected != SectionNavigation.landing) {
      gameReadDeferred = false;
      if (navigation.selected != 0 && publishedWeek != null) {
        publishedWeekChanged();
      }
    }
    if (navigation.selected == 1 &&
        game != null &&
        game != explorer.requestedGameId) {
      explorer.load(game);
    }
  }

  /// The boot's reads. A shared view's token comes back for the page to
  /// open, since a view that cannot open is told to the reader there.
  String? start() {
    final token =
        navigation.uri.queryParameters['view'] ??
        Uri.base.queryParameters['view'];
    if (token != null) {
      gameReadStarted = true;
    } else if (publishedWeek == null ||
        navigation.uri.queryParameters['game'] != null) {
      gameReadStarted = true;
      explorer.load(navigation.uri.queryParameters['game'] ?? leadGameId).then((
        _,
      ) {
        // The lead game opens on its lead question: the favourite at the
        // game's spread, or who wins where no spread has been read.
        if (!_disposed && explorer.bundle != null) {
          explorer.choose(explorer.bundle!.leadQuestion);
        }
      });
    }
    publishedWeek?.start();
    return token;
  }

  /// "Ways to explore" reads its three saved games on their own, when the
  /// reader comes near it. Nothing else on the page needs a saved
  /// population, so a phone never decodes the whole saved week to draw it.
  void loadExamples({bool retry = false}) {
    if (currentAnalyses != null && !retry) return;
    bootTrail('examples load');
    currentAnalyses = exampleAnalyses()..ignore();
    notifyListeners();
  }

  /// "Ways to explore" from the first three saved games after the lead, in
  /// catalog order: the same games the examples always used, loaded on
  /// their own. The repository shares its cache with the week's load, so
  /// nothing is fetched twice. A game that fails gives its place to the
  /// next one; the lead is used only when nothing else is available.
  Future<List<HomeAnalysis>> exampleAnalyses() async {
    const wanted = 3;
    final members = await explorer.repository.catalog();
    final ordered = [
      ...members.where((m) => m.gameId != leadGameId),
      ...members.where((m) => m.gameId == leadGameId),
    ];
    Future<ExplorerBundle?> read(ExplorerMember m) => explorer.repository
        .load(m.gameId, expectedDigest: m.saved ? m.digest : null)
        .then<ExplorerBundle?>((b) => b, onError: (Object _) => null);
    // A phone reads the three one at a time, never three at once: a page
    // restored after a kill lands here again, before the reader moves.
    final picked = <ExplorerBundle>[
      if (!MainThreadDecode.limited)
        for (final b in await Future.wait(ordered.take(wanted).map(read))) ?b,
    ];
    // The phone's turn-by-turn read starts from the first game, the ones
    // a desktop read at once; a desktop goes on from the fourth.
    for (final m in MainThreadDecode.limited ? ordered : ordered.skip(wanted)) {
      if (picked.length >= wanted) break;
      if (await read(m) case final b?) picked.add(b);
    }
    if (picked.isEmpty) throw StateError('Saved examples unavailable');
    return homepage.exploreExamples(picked);
  }

  /// Opens a shared view on its own forecast. False when it could not be:
  /// the page tells the reader and falls back to the lead game.
  Future<bool> openSharedView(String token) async {
    try {
      final view = GameView.decode(token);
      await explorer.load(
        view.snapshot.gameId,
        expectedDigest: view.snapshot.digest,
      );
      if (_disposed) return true;
      await explorer.market.load();
      if (_disposed) return true;
      if (!await explorer.useView(view)) {
        throw const FormatException('This saved population is unavailable.');
      }
      explorer.views.put(view);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The lead game, in place of a view that could not open.
  Future<void> openLeadGame() => explorer.load(leadGameId);

  /// Reads an example's game and chooses its question. True when Games can
  /// open on it.
  Future<bool> prepareAnalysisGame(
    HomeAnalysis analysis, {
    ExplorerQuestion? question,
  }) async {
    await explorer.load(
      analysis.bundle.member.gameId,
      expectedDigest: analysis.bundle.member.digest,
    );
    if (_disposed || explorer.bundle?.snapshotKey != analysis.snapshotKey) {
      return false;
    }
    explorer.choose(question ?? analysis.question, userInitiated: true);
    return true;
  }

  @override
  void dispose() {
    _disposed = true;
    if (ownsNavigation) navigation.dispose();
    publishedWeek?.removeListener(publishedWeekChanged);
    publishedWeek?.dispose();
    explorer.removeListener(explorerChanged);
    weekLinkOverride.removeListener(explorerChanged);
    pageAnalyst.dispose();
    gameReading.dispose();
    explorer.dispose();
    super.dispose();
  }
}
