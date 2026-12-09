import '../published_week/game_card_read.dart';
import '../../platform/boot_trail.dart';

import 'dart:async';
import 'dart:collection';


import '../homepage/calibrated_gap.dart';
import '../homepage/calibrated_gap_repository.dart';
import '../homepage/home_analysis.dart';
import '../players/player_history_repository.dart';
import '../markets/market_question_label.dart';

import 'package:flutter/foundation.dart';

import 'explorer_bundle.dart';
import 'game_view.dart';
import 'explorer_repository.dart';
import 'marginal_game_identity.dart';
import 'odds.dart';
import '../commands/command.dart';
import '../markets/market_controller.dart';
import '../markets/market_contract.dart';
import '../markets/market_population.dart';
import '../markets/market_table_filter.dart';
import '../../platform/main_thread_decode.dart';

class ExplorerController extends ChangeNotifier {
  ExplorerController({ExplorerRepository? repository, MarketPopulationRepository? marketRepository})
    : repository = repository ?? ExplorerRepository() {
    market = MarketFilterController(
      repository: marketRepository ?? MarketPopulationRepository(assets: this.repository.assets),
    );
    market.addListener(_marketChanged);
    GameLines.revision.addListener(_linesChanged);
  }

  /// A game's lines arrived or moved (a catalog read, the schedule's
  /// kickoffs): the questions on the page are asked again at them.
  void _linesChanged() {
    if (_disposed) return;
    _selectableKey = null;
    notifyListeners();
  }
  late final MarketFilterController market;
  late final GameViewLibrary views = GameViewLibrary();
  GameView? activeView;
  CalibratedGapSlate? gapSlate;
  Future<void>? _gapLoad;
  int selectionRevision = 0;
  String? _observedQuery;
  int _selectionRequest = 0;
  final _selectionWaiters = <Completer<void>>{};

  List<CalibratedGap> get gameGaps =>
      gapSlate?.currentAt(DateTime.now()) == true
      ? gapSlate!.candidates
            .where((g) => g.bundle.snapshotKey == bundle?.snapshotKey)
            .toList()
      : const [];
  CalibratedGap? get defaultGap => gapSlate?.currentAt(DateTime.now()) == true
      ? gapSlate!.shortlist
            .where((g) => g.bundle.snapshotKey == bundle?.snapshotKey)
            .firstOrNull
      : null;
  MarketDefinition? get selectedDefinition => market.hasApplied
      ? market.applied!.population == null &&
                market.applied!.clauses.length == 1
            ? market.applied!.clauses.single.definition
            : null
      : bundle != null
      ? MarketDefinition.forQuestion(bundle!, question)
      : null;
  GapCalibration? historyFor(MarketDefinition d) => gameGaps
      .where((g) => g.calibration.covers(d, bundle!))
      .firstOrNull
      ?.calibration;

  void acceptGapSlate(CalibratedGapSlate? value) {
    if (_disposed || isMarginal || !forecastSourceReady) return;
    gapSlate = value;
    notifyListeners();
  }

  /// Each game's recorded player history, read one game at a time and shared
  /// by the player sheets the page opens; let go with this controller.
  PlayerHistoryRepository get playerHistory => _playerHistory ??=
      PlayerHistoryRepository(PlayerHistoryService(repository.assets));
  PlayerHistoryRepository? _playerHistory;

  /// A phone's one-game market comparisons ([ensureGapSlate]); let go with
  /// this controller.
  CalibratedGapRepository get gapGames =>
      _gapGames ??= CalibratedGapRepository(CalibratedGapService(repository));
  CalibratedGapRepository? _gapGames;

  /// The saved game a phone's comparison was last asked for, and whether a
  /// page has asked a phone for one at all.
  String? _gapSnapshot;
  bool _gapsWanted = false;

  /// The week's market comparison. A desktop reads every game's saved
  /// population in turn, once. A phone never does (its main-thread and memory
  /// limits): it compares the one game it shows, from the saved game and
  /// population the page already holds, and again for each game it goes on
  /// to show. It never reads a population for the comparison alone: until the
  /// page holds one, the population's arrival asks again ([_marketChanged]).
  Future<void> ensureGapSlate() {
    if (!forecastSourceReady || isMarginal) return Future.value();
    if (!MainThreadDecode.limited) return _gapLoad ??= _loadGaps();
    _gapsWanted = true;
    final b = bundle, p = market.population;
    if (b == null || p == null || p.bundle.snapshotKey != b.snapshotKey) {
      return Future.value();
    }
    if (_gapSnapshot == b.snapshotKey && _gapLoad != null) return _gapLoad!;
    _gapSnapshot = b.snapshotKey;
    return _gapLoad = _loadGameGaps(p);
  }

  Future<void> _loadGameGaps(MarketPopulation held) async {
    final snapshot = held.bundle.snapshotKey, revision = selectionRevision;
    // The lead card's comparison of every game already covers this one.
    if (gapSlate == null || gapSlate!.onlyGame != null) {
      final read = await gapGames.game(held);
      if (_disposed || _gapSnapshot != snapshot) return;
      // The game left behind lets its comparison go with it.
      final next = read is GapSlateReady ? read.slate : null;
      if (!identical(next, gapSlate)) acceptGapSlate(next);
      if (next == null) return;
    }
    if (!_disposed &&
        bundle?.snapshotKey == snapshot &&
        selectionRevision == revision &&
        !hasFilter &&
        !market.dirty) {
      await selectDefaultGap();
    }
  }

  Future<void> _loadGaps() async {
    final snapshot = bundle?.snapshotKey, revision = selectionRevision;
    if (gapSlate == null) {
      try {
        final next = await loadCalibratedGapSlate(
          HomepageRepository(assets: repository.assets),
          repository,
        );
        if (_disposed) return;
        acceptGapSlate(next);
      } catch (_) {
        return;
      }
    }
    if (!_disposed &&
        bundle?.snapshotKey == snapshot &&
        selectionRevision == revision &&
        !hasFilter &&
        !market.dirty) {
      await selectDefaultGap();
    }
  }

  Future<void> selectDefaultGap() async {
    final next = defaultGap;
    if (next == null || hasFilter || market.dirty) return;
    await selectMarket(next.definition, userInitiated: false);
  }

  /// A rail, hero or view all select the same exact event. Later user input
  /// wins over a slow population fetch or a late-arriving default.
  Future<bool> selectMarket(MarketDefinition d, {bool userInitiated = true}) async {
    final b = bundle;
    if (_disposed || b == null || d.gameId != b.member.gameId) return false;
    final request = ++_selectionRequest;
    final revision = selectionRevision;
    for (final q in ExplorerQuestion.values) {
      if (MarketDefinition.forQuestion(b, q)?.identity == d.identity) {
        choose(q, userInitiated: userInitiated);
        return true;
      }
    }
    if (market.loading) {
      final ready = Completer<void>();
      _selectionWaiters.add(ready);
      void changed() {
        if (!market.loading && !ready.isCompleted) ready.complete();
      }

      market.addListener(changed);
      await ready.future;
      _selectionWaiters.remove(ready);
      market.removeListener(changed);
    } else {
      await market.load();
    }
    if (_disposed ||
        bundle?.snapshotKey != b.snapshotKey ||
        selectionRevision != revision ||
        request != _selectionRequest ||
        (!userInitiated && market.dirty) ||
        market.population == null ||
        market.population!.unavailable(d) != null) {
      return false;
    }
    market.replaceQuery(
      MarketQuery(
        snapshotKey: b.snapshotKey,
        revision: 0,
        clauses: [MarketClause(id: 'selected-market', definition: d)],
        displayLabel: marketQuestionLabel(d),
      ),
    );
    if (!await market.applyAsync()) return false;
    if (userInitiated) userQuestionCount++;
    return true;
  }

  /// Move one active threshold. Its siblings and parent population stay put;
  /// an offer/quote for the old line is never carried onto the new question.
  Future<bool> moveThreshold({
    required String clauseId,
    required MarketDefinition from,
    required MarketDefinition to,
  }) async {
    final b = bundle;
    if (_disposed ||
        b == null ||
        from.gameId != b.member.gameId ||
        from.ladderIdentity != to.ladderIdentity ||
        from.identity == to.identity ||
        market.population == null) {
      return false;
    }
    final MarketQuery query;
    if (market.hasApplied) {
      final current = market.applied!;
      final clause = current.clauses.where((c) => c.id == clauseId).firstOrNull;
      if (clause?.definition.identity != from.identity) return false;
      query = MarketQuery(
        snapshotKey: current.snapshotKey,
        revision: current.revision,
        join: current.join,
        population: current.population,
        clauses: [
          for (final clause in current.clauses)
            if (clause.id == clauseId)
              MarketClause(id: clause.id, definition: to)
            else
              clause,
        ],
      );
    } else {
      // The question on screen is the lit chip's or, with nothing chosen,
      // the default gap's: either can be dragged to a new threshold.
      final onScreen =
          selectedDefinition ?? (!hasFilter ? defaultGap?.definition : null);
      if (onScreen?.identity != from.identity) return false;
      query = MarketQuery(
        snapshotKey: b.snapshotKey,
        revision: 0,
        clauses: [MarketClause(id: clauseId, definition: to)],
      );
    }
    ++_selectionRequest;
    if (!await market.applyDirectAsync(query)) return false;
    userQuestionCount++;
    return true;
  }

  Future<bool> useView(GameView view) async {
    if (market.population == null) return false;
    selectionRevision++;
    ++_selectionRequest;
    view.validate(market.population!);
    market.replaceQuery(view.query);
    if (!await market.applyAsync()) return false;
    activeView = view;
    notifyListeners();
    return true;
  }

  /// Immutable condition identity shared with related readers. Hover and draft
  /// edits never become research context until explicitly applied.
  MarketQuery? get researchQuery => market.hasApplied
      ? market.applied
      : switch (bundle == null
            ? null
            : MarketDefinition.forQuestion(bundle!, question)) {
          final d? => MarketQuery(
            snapshotKey: bundle!.snapshotKey,
            revision: selectionRevision,
            clauses: [MarketClause(id: 'game-question', definition: d)],
          ),
          null => null,
        };

  Object? _marketPublished;
  Object get _marketState => (
    market.population,
    market.applied,
    market.result,
    market.loading,
    market.error,
    market.catalog,
    market.catalogAvailable,
    // A phone's market list came into view: the page reads its prices.
    market.pricesWanted,
  );
  bool _suppressMarket = false;
  void _marketChanged() {
    if (_disposed) return;
    final state = _marketState;
    if (state == _marketPublished) return;
    _marketPublished = state;
    if (_suppressMarket) return;
    final query = market.applied?.contentKey;
    if (query != _observedQuery) {
      _observedQuery = query;
      selectionRevision++;
    }
    if (activeView?.query.contentKey != market.applied?.contentKey) {
      activeView = null;
    }
    if (market.hasApplied) question = ExplorerQuestion.all;
    if (market.hasApplied &&
        selectedOrdinal != null &&
        !market.result!.matching.contains(selectedOrdinal)) {
      selectedOrdinal = null;
      selectedCheckpoint = null;
      checkpointNotice =
          'The selected path no longer matches these conditions.';
    }
    notifyListeners();
    // A phone compares the game it shows once the page holds its population,
    // after this notification: a default it selects never lands inside it.
    if (_gapsWanted && market.population != null) {
      unawaited(Future.microtask(ensureGapSlate));
    }
  }

  bool isQuickQuestion(ExplorerQuestion q) {
    if (q == ExplorerQuestion.all) return !hasFilter;
    if (!market.hasApplied) return question == q;
    return market.applied!.population == null &&
        market.applied!.clauses.length == 1 &&
        market.applied!.clauses.single.definition.identity ==
            MarketDefinition.forQuestion(bundle!, q)?.identity;
  }

  String get questionLabel => market.hasApplied
      ? market.applied!.label
      : cardIdentity == null
      ? 'All games'
      : GameCardRead(cardIdentity!).questionLabel(question);
  bool get hasFilter => market.hasApplied || question != ExplorerQuestion.all;
  int? selectedCheckpoint;
  String? checkpointNotice;
  ExplorerPath? pathFor(int ordinal) => ordinal < (bundle?.paths.length ?? 0)
      ? bundle!.paths[ordinal]
      : market.population?.paths.elementAtOrNull(ordinal);

  /// The path under the pointer on the fan, for readers that follow it (the
  /// open path sheet). A value notifier, so a hover never rebuilds the page.
  final hoveredPath = ValueNotifier<int?>(null);
  void hoverPath(int? ordinal) {
    if (hoveredPath.value != ordinal) hoveredPath.value = ordinal;
  }

  void checkpoint(int station) {
    if (selected == null || station < 0 || station > 5) return;
    selectedCheckpoint = station;
    checkpointNotice = null;
    notifyListeners();
  }

  void closeCheckpoint() {
    selectedCheckpoint = null;
    notifyListeners();
  }

  void clearFilters() {
    _suppressMarket = true;
    market.clear();
    _suppressMarket = false;
    choose(ExplorerQuestion.all);
  }

  final ExplorerRepository repository;
  ExplorerBundle? bundle;
  GameIdentity? get cardIdentity {
    if (_marginalForecast case final source?) {
      final member = _publishedMembers[_requestedGameId];
      // A V2 reading needs the verified week's matchup, not an archived
      // population. Registration can arrive after the reading index.
      return member == null || !member.currentMatchup || member.saved
          ? null
          : MarginalGameIdentity(member, predictionId: source.predictionId);
    }
    return bundle;
  }
  ExplorerQuestion question = ExplorerQuestion.all;
  int? selectedOrdinal, pinnedOrdinal;
  ExplorerPrice? _quote;
  final _examplePrices = <(String, ExplorerQuestion), int>{};

  /// Local activation sequence. Guide/default choices do not count.
  String? _userQuestionSnapshot;
  ExplorerQuestion? _userQuestion;
  bool activated = false;
  int userQuestionCount = 0, matchingGameOpenCount = 0;
  ExplorerMarketDefinition get marketDefinition =>
      ExplorerMarketDefinition.forQuestion(bundle!, comparisonQuestion)!;
  void recordOpenedPath(int ordinal) {
    if (bundle == null || !isSelectable(ordinal)) {
      return;
    }
    if (_userQuestionSnapshot == bundle!.snapshotKey &&
        _userQuestion == question &&
        question != ExplorerQuestion.all) {
      matchingGameOpenCount++;
      activated = true;
    }
  }

  /// The question a comparison reads: the one chosen, or with none (or one
  /// the game no longer asks) the game's lead question.
  ExplorerQuestion get comparisonQuestion =>
      question == ExplorerQuestion.all || !(bundle?.asks(question) ?? true)
      ? bundle?.leadQuestion ?? ExplorerQuestion.homeWin
      : question;
  int get comparisonCount => bundle?.countFor(comparisonQuestion) ?? 0;
  double get comparisonChance =>
      bundle == null ? 0 : comparisonCount / bundle!.populationCount;
  ExplorerPrice? get comparisonPrice => priceFor(comparisonQuestion);
  ExplorerPrice? priceFor(ExplorerQuestion question) {
    final id = bundle?.member.gameId;
    if (id == null) return null;
    if (_quote?.matches(bundle!, question) ?? false) {
      return _quote;
    }
    final example = _examplePrices[(bundle!.snapshotKey, question)];
    return example == null
        ? null
        : ExplorerPrice(
            gameId: id,
            question: question,
            american: example,
            source: 'Sportsbook example',
            hypothetical: true,
            definition: ExplorerMarketDefinition.forQuestion(bundle!, question),
            forecastDigest: bundle!.member.digest,
          );
  }

  void setExamplePrice(int american) {
    final b = bundle;
    if (_disposed || b == null || !validAmericanOdds(american)) return;
    _quote = null;
    _examplePrices[(b.snapshotKey, comparisonQuestion)] = american;
    notifyListeners();
  }

  /// The reader's example is theirs to remove; a real quote is untouched.
  void clearExamplePrice() {
    final b = bundle;
    if (_disposed || b == null) return;
    if (_examplePrices.remove((b.snapshotKey, comparisonQuestion)) != null) {
      notifyListeners();
    }
  }

  void acceptQuote(ExplorerPrice quote) {
    if (_disposed ||
        bundle == null ||
        !quote.matches(bundle!, quote.question)) {
      return;
    }
    _quote = quote;
    notifyListeners();
  }

  String? error;
  bool loading = false, _disposed = false;

  /// The read of a game, as the page's command: the newest ask wins, and a
  /// read still in flight for the game before drops what it brings. What
  /// the page shows while a game is read ([loading], [error]) follows the
  /// game's delivery as well as this read, so those stay the controller's.
  late final loadGame =
      Command1<void, ({String gameId, String? expectedDigest})>(
        _load,
        supersedes: true,
      );
  String _requestedGameId = leadGameId;
  String? _requestedDigest;
  MarginalForecastSource? _marginalForecast;
  bool _resolvingForecastSource = false;
  bool _forecastSourceRejected = false;
  bool get forecastSourceReady => !_resolvingForecastSource && !_forecastSourceRejected;
  bool get isMarginal => _marginalForecast != null;
  String? get requestedForecastDigest =>
      _marginalForecast?.predictionId ?? _requestedDigest ?? requestedMember?.digest;
  String? get requestedForecastHorizon => _marginalForecast?.horizon;
  Future<void> retry() => load(_requestedGameId, expectedDigest: _requestedDigest);
  ExplorerMetric get metric => market.hasApplied
      ? (market.applied!.clauses.firstOrNull?.definition.species == 'TOTAL'
            ? ExplorerMetric.total
            : ExplorerMetric.margin)
      : cardIdentity == null
      ? ExplorerMetric.margin
      : GameCardRead(cardIdentity!).metricFor(question);
  List<int> get matching => market.hasApplied
      ? market.result!.matching
            .where((i) => i < bundle!.paths.length)
            .toList(growable: false)
      : bundle?.shownFor(question) ?? const [];
  List<int> get selectablePaths => market.hasApplied
      ? market.result!.matching
      : market.population == null
      ? matching
      : [
          for (final p in market.population!.paths)
            if (bundle!.matches(p, question)) p.ordinal,
        ];

  /// The selectable ordinals as a set, kept while the read stands, so a
  /// tap, a selection check or a chart's eligibility is a lookup rather
  /// than a scan of the population on every build.
  (Object?, Object?, Object?, Object?, ExplorerQuestion)? _selectableKey;
  Set<int>? _selectableSet;
  Set<int> get selectableSet {
    final key = (
      cardIdentity,
      market.population,
      market.applied,
      market.result,
      question,
    );
    if (_selectableSet == null || key != _selectableKey) {
      _selectableKey = key;
      _selectableSet = UnmodifiableSetView(selectablePaths.toSet());
    }
    return _selectableSet!;
  }

  bool isSelectable(int? ordinal) =>
      ordinal != null && selectableSet.contains(ordinal);
  int get fullCount => market.hasApplied
      ? market.result!.count
      : bundle?.countFor(question) ?? 0;
  ExplorerPath? get selected =>
      selectedOrdinal == null ? null : pathFor(selectedOrdinal!);
  final _publishedMembers = <String, ExplorerMember>{};
  void registerPublishedMembers(Iterable<ExplorerMember> members) {
    _publishedMembers.addEntries(members.map((m) => MapEntry(m.gameId, m)));
    notifyListeners();
  }

  /// The published week's member for [gameId], when the week names one.
  ExplorerMember? publishedMember(String gameId) => _publishedMembers[gameId];

  // Metadata may be published before an admissible trajectory population.
  // It never supplies probabilities or masquerades as an ExplorerBundle.
  ExplorerMember? get requestedMember =>
      cardIdentity?.member ?? _publishedMembers[_requestedGameId];
  String get requestedGameId => _requestedGameId;
  Future<void> load(String gameId, {String? expectedDigest}) =>
      loadGame.execute((gameId: gameId, expectedDigest: expectedDigest));

  Future<Result<void>> _load(
    ({String gameId, String? expectedDigest}) ask,
  ) async {
    final (:gameId, :expectedDigest) = ask;
    final sourceTicket = loadGame.ticket;
    final changedGame = _requestedGameId != gameId;
    _requestedGameId = gameId;
    _requestedDigest = expectedDigest;
    _marginalForecast = null;
    _resolvingForecastSource = true;
    _forecastSourceRejected = false;
    loading = true;
    error = null;
    bundle = null;
    activeView = null;
    selectedCheckpoint = null;
    checkpointNotice = null;
    selectedOrdinal = null;
    pinnedOrdinal = null;
    _quote = null;
    question = ExplorerQuestion.all;
    _observedQuery = null;
    if (changedGame) questionFilter.value = QuestionFilter.none;
    _suppressMarket = true;
    market.bind(null);
    _suppressMarket = false;
    notifyListeners();
    try {
      final source = await repository.marginalSource(gameId);
      if (_disposed || !loadGame.isCurrent(sourceTicket)) return const Result.ok(null);
      if (source != null &&
          (expectedDigest == null || expectedDigest == source.predictionId)) {
        _marginalForecast = source;
        _resolvingForecastSource = false;
        selectionRevision++;
        ++_selectionRequest;
        loading = false;
        // Old trajectories may still exist in the archive. They do not
        // supply this prediction's filters, prices or conditional outcomes.
        gapSlate = null;
        _gapLoad = null;
        _gapSnapshot = null;
        _gapsWanted = false;
        notifyListeners();
        return const Result.ok(null);
      }
      _resolvingForecastSource = false;
    } catch (e) {
      if (_disposed || !loadGame.isCurrent(sourceTicket)) return const Result.ok(null);
      _resolvingForecastSource = false;
      _forecastSourceRejected = true;
      loading = false;
      error = 'The forecast source could not be verified. Try again.';
      notifyListeners();
      return const Result.ok(null);
    }
    // A book's line is admitted only from before its game's kickoff, which
    // the schedule gives the line resolver once read.
    unawaited(repository.schedule());
    bootTrail('game $gameId: loading saved');
    final ticket = loadGame.ticket;
    selectionRevision++;
    ++_selectionRequest;
    if (_requestedGameId != gameId) questionFilter.value = QuestionFilter.none;
    _requestedGameId = gameId;
    _requestedDigest = expectedDigest;
    loading = true;
    error = null;
    bundle = null;
    activeView = null;
    _suppressMarket = true;
    market.bind(null);
    _suppressMarket = false;
    selectedCheckpoint = null;
    checkpointNotice = null;
    selectedOrdinal = null;
    pinnedOrdinal = null;
    _quote = null;
    question = ExplorerQuestion.all;
    notifyListeners();
    try {
      final value = await repository.load(
        gameId,
        expectedDigest: expectedDigest,
      );
      if (_disposed || !loadGame.isCurrent(ticket)) return const Result.ok(null);
      bundle = value;
      _suppressMarket = true;
      market.bind(value);
      _observedQuery = market.applied?.contentKey;
      _suppressMarket = false;
      loading = false;
      notifyListeners();
      bootTrail('game $gameId: bound');
      await selectDefaultGap();
      bootTrail('game $gameId: gap selected');
    } catch (e) {
      bootTrail('game $gameId failed: $e');
      if (_disposed || !loadGame.isCurrent(ticket)) return const Result.ok(null);
      loading = false;
      error = e is FormatException
          ? e.message
          : 'The saved game could not be loaded. Try again.';
      notifyListeners();
    }
    return const Result.ok(null);
  }

  void choose(ExplorerQuestion value, {bool userInitiated = false}) {
    // A question the game has no line for is withdrawn: nothing asks it.
    if (!(cardIdentity?.asks(value) ?? true)) return;
    if (bundle == null) return;
    selectionRevision++;
    ++_selectionRequest;
    activeView = null;
    _suppressMarket = true;
    market.clear();
    _observedQuery = market.applied?.contentKey;
    _suppressMarket = false;
    question = value;
    if (userInitiated && value != ExplorerQuestion.all) {
      _userQuestionSnapshot = bundle!.snapshotKey;
      _userQuestion = value;
      userQuestionCount++;
    } else if (value != _userQuestion) {
      _userQuestionSnapshot = null;
      _userQuestion = null;
    }
    if (selectedOrdinal != null && !isSelectable(selectedOrdinal)) {
      selectedOrdinal = null;
      selectedCheckpoint = null;
      checkpointNotice = 'The selected path no longer matches this question.';
    }
    notifyListeners();
  }

  void select(int ordinal, {String? snapshotKey}) {
    final b = cardIdentity;
    if (b == null ||
        (snapshotKey != null && snapshotKey != b.snapshotKey) ||
        !isSelectable(ordinal)) {
      return;
    }
    if (selectedOrdinal != ordinal) selectedCheckpoint = null;
    selectedOrdinal = ordinal;
    checkpointNotice = null;
    notifyListeners();
  }

  void clearSelection() {
    selectedOrdinal = null;
    selectedCheckpoint = null;
    notifyListeners();
  }

  /// A settled question's result on the chart: the drawn path its final
  /// landed on, focused whether or not it meets the question (a question
  /// that did not happen still shows where the game went), or none. The
  /// Games list sets it when a settled row is tapped; a later question
  /// lets it go as it lets any path go.
  void selectSettledPath(int? ordinal) {
    if (_disposed || cardIdentity == null) return;
    if (ordinal != null && pathFor(ordinal) == null) return;
    if (ordinal == selectedOrdinal) return;
    selectedOrdinal = ordinal;
    selectedCheckpoint = null;
    checkpointNotice = null;
    notifyListeners();
  }

  void nextPath([int direction = 1]) {
    final rows = selectablePaths;
    if (rows.isEmpty) return;
    final i = rows.indexOf(selectedOrdinal ?? -1);
    select(
      rows[i < 0
          ? (direction < 0 ? rows.length - 1 : 0)
          : (i + direction) % rows.length],
    );
  }

  void pin() {
    if (selectedOrdinal == null) return;
    pinnedOrdinal = pinnedOrdinal == selectedOrdinal ? null : selectedOrdinal;
    notifyListeners();
  }

  void clearPin() {
    pinnedOrdinal = null;
    notifyListeners();
  }

  @override
  void dispose() {
    hoveredPath.dispose();
    disposeQuestionFilter(this);
    _disposed = true;
    for (final waiter in _selectionWaiters) {
      if (!waiter.isCompleted) waiter.complete();
    }
    _selectionWaiters.clear();
    loadGame.cancel();
    loadGame.dispose();
    GameLines.revision.removeListener(_linesChanged);
    market.removeListener(_marketChanged);
    market.dispose();
    _playerHistory?.dispose();
    _gapGames?.dispose();
    super.dispose();
  }
}
