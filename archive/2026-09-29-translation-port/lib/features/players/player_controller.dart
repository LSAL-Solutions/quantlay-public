import '../markets/market_controller.dart';
import 'player_posted_lines.dart';
import '../calculations/forecast_calculator.dart';
import '../markets/market_result.dart';
import '../markets/recorded_threshold.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../workspace/workspace_data.dart';
import '../explorer/explorer_bundle.dart';
import '../markets/market_contract.dart';
import '../markets/market_population.dart';
import 'player_evidence.dart';
import 'player_history_repository.dart';
import 'player_market_dossier.dart';

class PlayerAnalysisController extends ChangeNotifier {
  PlayerAnalysisController({
    required this.facts,
    required this.player,
    required this.assets,
    required this.populationFuture,
    this.reloadPopulation,
    this.researchQuery,
    this.marketFeed,
    PlayerHistoryRepository? playerHistory,
  }) : _ownsHistory = playerHistory == null,
       playerHistory =
           playerHistory ??
           PlayerHistoryRepository(PlayerHistoryService(assets)) {
    _observedResearch = researchQuery?.contentKey;
    marketFeed?.addListener(_quotesChanged);
    _quotesChanged(notify: false);
    load();
  }
  final MarketFilterController? marketFeed;
  final WorkspaceFacts facts;
  final WorkspacePlayer player;
  final AssetBundle assets;

  /// Where this sheet reads its game's recorded player history: the page's
  /// repository, shared by all its sheets, or, when none is given, one of
  /// the sheet's own, let go with it.
  final PlayerHistoryRepository playerHistory;
  final bool _ownsHistory;
  Future<MarketPopulation>? populationFuture;
  final Future<MarketPopulation> Function()? reloadPopulation;
  int loadVersion = 0, calculationVersion = 0;
  Future<void> retry() async {
    if (disposed) return;
    populationFuture = reloadPopulation?.call() ?? populationFuture;
    loading = true;
    error = null;
    notifyListeners();
    await load();
  }

  MarketPopulation? population;
  PlayerHistory? history;
  List<PlayerDossierLine> _savedDossierLines = const [];
  List<PlayerDossierLine> dossierLines = const [];
  List<PlayerPostedLine> _postedLines = const [];
  String? _quoteRevision;
  void _quotesChanged({bool notify = true}) {
    if (disposed) return;
    final feed = marketFeed;
    final catalog = feed?.catalogAvailable == true
        ? (feed?.pendingCatalog ?? feed?.catalog)
        : null;
    final valid = catalog?.gameId == facts.bundle.member.gameId
        ? catalog
        : null;
    if (valid?.revision == _quoteRevision) return;
    _quoteRevision = valid?.revision;
    _postedLines = playerPostedLines(player, valid);
    _mergeLines();
    if (notify) notifyListeners();
  }

  void _mergeLines() {
    final rows = <PlayerDossierLine>[..._savedDossierLines];
    final shown = <String>{};
    for (final quote in _postedLines) {
      // The existing sheet has one headline line per measure. The full odds
      // catalog remains available to its existing market reader.
      final d = quote.definition;
      if (!shown.add(d.species)) continue;
      final posted = PlayerDossierLine.fromPosted(quote);
      final i = rows.indexWhere(
        (r) =>
            r.species == posted.species &&
            r.line == posted.line &&
            r.side == posted.side,
      );
      if (i < 0) {
        rows.add(posted);
      } else {
        rows[i] = PlayerDossierLine(rows[i].raw, posted: quote);
      }
    }
    dossierLines = List.unmodifiable(rows);
  }

  bool marketsLoading = true;
  String? marketsError;
  PlayerResult? result;
  MarketClause? event, draftEvent;
  List<MarketClause> conditions = [], draftConditions = [];
  String scope = 'ALL',
      draftScope = 'ALL',
      coverage = 'ZONE',
      draftCoverage = 'ZONE',
      tab = 'Readout';
  bool validThreshold = true;
  bool expanded = false,
      editing = false,
      sources = false,
      loading = true,
      disposed = false;
  String? error, historyError, analysisError;
  MarketQuery? researchQuery;
  String? _observedResearch;
  String? _shownPathQuery;

  /// The page can inspect this result without feeding the event back into its
  /// own denominator when the reader reopens this same retained player.
  void rememberPathHandoff(MarketQuery query) =>
      _shownPathQuery = query.contentKey;
  bool updatingContext = false;
  int _contextVersion = 0;
  MarketQuery? _pendingResearch;
  String get conditionLabel => [
    if (researchQuery != null) researchQuery!.label,
    ...conditions.map((c) => c.definition.label),
  ].join(' and ');
  bool get conditional => researchQuery != null || conditions.isNotEmpty;
  bool get canBuild =>
      (researchQuery?.join ?? MarketJoin.all) == MarketJoin.all &&
      (researchQuery?.population?.join ?? MarketJoin.all) == MarketJoin.all;
  List<MarketClause> get buildConditions => [
    ...?researchQuery?.population?.clauses,
    ...?researchQuery?.clauses,
    ...conditions,
  ];

  Future<void> openFromResearch(
    MarketQuery? value, {
    MarketClause? offer,
  }) async {
    if (value != null && value.contentKey == _shownPathQuery) {
      if (offer != null) await updateResearch(researchQuery, offer: offer);
      return;
    }
    final changed = _observedResearch != value?.contentKey;
    if (!changed && offer == null) return;
    _observedResearch = value?.contentKey;
    await updateResearch(changed ? value : researchQuery, offer: offer);
  }

  Future<void> clearResearch() => updateResearch(null, clearConditions: true);
  Future<void> updateResearch(
    MarketQuery? value, {
    bool clearConditions = false,
    MarketClause? offer,
  }) async {
    if (value != null && value.snapshotKey != facts.bundle.snapshotKey) return;
    if (offer != null &&
        (offer.definition.gameId != facts.bundle.member.gameId ||
            offer.definition.entity != player.id)) {
      return;
    }
    final nextEvent = offer ?? event;
    final contextTicket = ++_contextVersion;
    final draftTicket = ++calculationVersion;
    _pendingResearch = value;
    if (offer != null) {
      tab = 'Readout';
      editing = false;
    }
    updatingContext = true;
    notifyListeners();
    final nextConditions = clearConditions
        ? <MarketClause>[]
        : List.of(conditions);
    if (nextEvent != null) {
      await prepare(nextEvent, nextConditions, research: value);
    }
    if (disposed || contextTicket != _contextVersion) return;
    researchQuery = value;
    if (offer != null) {
      event = nextEvent;
      if (draftTicket == calculationVersion) draftEvent = nextEvent;
    }
    if (clearConditions) conditions = draftConditions = [];
    updatingContext = false;
    rebuild();
    notifyListeners();
  }

  int? selectedBin;
  final Map<String, double> anchors = {};
  final Map<String, (String, double)> readingAnchors = {};
  List<MarketMeasure> get metrics =>
      population?.measures.values
          .where(
            (m) =>
                m.entity == player.id &&
                const {
                  'RECEIVING_YARDS',
                  'RECEPTIONS',
                  'RUSH_YARDS',
                  'PASS_YARDS',
                }.contains(m.species) &&
                m.values.whereType<int>().any((v) => v != 0),
          )
          .toList() ??
      [];
  // These sections describe one player and one window. Keep them together
  // instead of separating sparse market/history panels into empty tabs.
  List<String> get chapters => const ['Readout'];
  String coverageView = 'ALL';
  void showCoverage(String value) {
    if (!const ['ALL', 'MAN', 'ZONE', 'SHELL'].contains(value)) return;
    coverageView = value;
    if (value == 'MAN' || value == 'ZONE') coverage = draftCoverage = value;
    notifyListeners();
  }

  Future<void> load() async {
    final token = ++loadVersion;
    marketsLoading = true;
    marketsError = null;
    final marketWork = PlayerDossierLine.load(assets, facts, player)
        .then((lines) {
          if (!disposed && token == loadVersion) {
            _savedDossierLines = lines;
            _mergeLines();
            marketsLoading = false;
            notifyListeners();
          }
        })
        .catchError((Object e) {
          if (!disposed && token == loadVersion) {
            marketsError = 'The saved market dossier could not be loaded.';
            marketsLoading = false;
            notifyListeners();
          }
        });
    final historyWork = PlayerHistory.load(playerHistory, facts, player)
        .then((h) {
          if (!disposed && token == loadVersion) {
            history = h;
            if (h == null) historyError = 'Detailed historical receipts are not linked to this player in the selected game.';
            notifyListeners();
          }
        })
        .catchError((Object e) {
          if (!disposed && token == loadVersion) {
            historyError = player.hasObservedWorkload
                ? 'Detailed historical views are unavailable; the verified season total is retained.'
                : 'Historical views are not served for this player.';
            notifyListeners();
          }
        });
    try {
      final future = populationFuture;
      if (future == null) {
        throw const FormatException('No admitted player population.');
      }
      final p = await future;
      if (disposed || token != loadVersion) return;
      if (p.bundle.snapshotKey != facts.bundle.snapshotKey ||
          p.identities[player.id]?['team'] != player.teamCode) {
        throw const FormatException(
          'Player and population identities do not match.',
        );
      }
      population = p;
      final metric =
          metrics.where((m) => m.species == 'RECEIVING_YARDS').firstOrNull ??
          metrics.firstOrNull;
      if (metric != null && event == null) {
        final lines = p.references
            .where(
              (r) =>
                  r['entity'] == player.id &&
                  r['species'] == metric.species &&
                  r['line'] is num,
            )
            .toList();
        final line = lines.isEmpty
            ? 0.0
            : (lines.first['line'] as num).toDouble();
        event = MarketClause(
          id: 'player-question',
          definition: definition(metric.species, line),
        );
        draftEvent = event;
      }
      if (event != null) {
        await prepare(event!, conditions, research: researchQuery);
      }
      if (disposed || token != loadVersion) return;
      rebuild();
    } catch (_) {
      if (!disposed && token == loadVersion) error = 'Saved player outcomes are unavailable for this identity. Historical evidence remains separate.';
    }
    if (!disposed && token == loadVersion) {
      loading = false;
      notifyListeners();
    }
    await Future.wait([historyWork, marketWork]);
  }

  MarketDefinition definition(
    String species,
    double line, {
    MarketComparator comparator = MarketComparator.over,
  }) => MarketDefinition(
    gameId: facts.bundle.member.gameId,
    family: familyOfSpecies(species, player.id),
    period: MarketPeriod.fullGame,
    entity: player.id,
    subject: player.name,
    species: species,
    comparator: comparator,
    line: line,
  );
  Future<void> prepare(
    MarketClause next,
    List<MarketClause> conditions, {
    MarketQuery? research,
  }) async {
    final p = population;
    if (!backgroundCalculationsEnabled || p == null) return;
    await MarketResult.prepare(
      p,
      MarketQuery(
        snapshotKey: p.bundle.snapshotKey,
        revision: 0,
        clauses: [next],
      ),
    );
    final page = research == null
        ? null
        : await MarketResult.prepare(p, research);
    await MarketResult.prepare(
      p,
      MarketQuery(
        snapshotKey: p.bundle.snapshotKey,
        revision: 0,
        clauses: conditions,
      ),
      cohort: page?.matching.toSet(),
    );
  }

  void rebuild() {
    if (population != null &&
        event != null &&
        population!.unavailable(event!.definition) == null) {
      try {
        result = PlayerResult(
          population!,
          event!,
          List.unmodifiable(conditions),
          researchQuery: researchQuery,
        );
        analysisError = null;
      } on FormatException catch (e) {
        result = null;
        analysisError = e.message;
      }
    } else {
      result = null;
    }
    selectedBin = null;
  }

  void changeTab(String value) {
    tab = chapters.contains(value) ? value : 'Readout';
    editing = false;
    notifyListeners();
  }

  void toggleExpand() {
    expanded = !expanded;
    notifyListeners();
  }

  void showSources() {
    editing = false;
    sources = !sources;
    notifyListeners();
  }

  void setDraftScope(String value) {
    calculationVersion++;
    draftScope = value;
    notifyListeners();
  }

  void setDraftCoverage(String value) {
    calculationVersion++;
    draftCoverage = value;
    notifyListeners();
  }

  void edit() {
    editing = true;
    notifyListeners();
  }

  void cancel() {
    calculationVersion++;
    validThreshold = true;
    draftEvent = event;
    draftConditions = List.of(conditions);
    draftScope = scope;
    draftCoverage = coverage;
    editing = false;
    notifyListeners();
  }

  void draftMetric(String species) {
    calculationVersion++;
    validThreshold = true;
    final lines = population!.references.where(
      (r) =>
          r['entity'] == player.id &&
          r['species'] == species &&
          r['line'] is num,
    );
    draftEvent = MarketClause(
      id: 'player-question',
      definition: definition(
        species,
        lines.isEmpty ? 0 : (lines.first['line'] as num).toDouble(),
      ),
    );
    notifyListeners();
  }

  void draftLine(double line, MarketComparator comparator) {
    calculationVersion++;
    if (draftEvent == null || !line.isFinite) return;
    draftEvent = MarketClause(
      id: 'player-question',
      definition: definition(
        draftEvent!.definition.species,
        line,
        comparator: comparator,
      ),
    );
    notifyListeners();
  }

  void draftCohort(ExplorerQuestion question) {
    final bundle = facts.bundle;
    if (bundle is! ExplorerBundle) return;
    calculationVersion++;
    draftConditions = [
      if (MarketDefinition.forQuestion(bundle, question) case final d?)
        MarketClause(id: 'player-cohort', definition: d),
    ];
    notifyListeners();
  }

  String? get draftError {
    if (history != null && history!.view(draftScope, draftCoverage) == null) {
      return 'This player-conditioned view is not served. Choose a published view.';
    }
    return draftEvent == null
        ? null
        : population?.unavailable(draftEvent!.definition);
  }

  bool get canApply => !updatingContext && validThreshold && draftError == null;
  void thresholdInput(String text) {
    calculationVersion++;
    final n = double.tryParse(text);
    validThreshold =
        n != null &&
        n.isFinite &&
        (population == null ||
            draftEvent == null ||
            RecordedThresholdScale(
              population!,
              draftEvent!.definition,
            ).contains(n));
    if (validThreshold) {
      draftLine(n!, draftEvent!.definition.comparator);
    } else {
      notifyListeners();
    }
  }

  Future<void> apply() async {
    if (!canApply) return;
    final ticket = ++calculationVersion,
        next = draftEvent,
        conditions = List.of(draftConditions),
        nextScope = draftScope,
        nextCoverage = draftCoverage;
    if (next != null && backgroundCalculationsEnabled) {
      await prepare(next, conditions, research: researchQuery);
    }
    if (disposed ||
        ticket != calculationVersion ||
        next != draftEvent ||
        !listEquals(conditions, draftConditions) ||
        nextScope != draftScope ||
        nextCoverage != draftCoverage ||
        !canApply) {
      return;
    }
    event = draftEvent;
    this.conditions = conditions;
    scope = draftScope;
    coverage = draftCoverage;
    editing = false;
    rebuild();
    notifyListeners();
  }

  Future<void> reset() async {
    draftScope = scope = 'ALL';
    draftCoverage = coverage = 'ZONE';
    await updateResearch(
      updatingContext ? _pendingResearch : researchQuery,
      clearConditions: true,
    );
  }

  void inspect(int? i) {
    selectedBin = i;
    notifyListeners();
  }

  void selectOffer(MarketClause clause) {
    calculationVersion++;
    validThreshold = true;
    if (clause.definition.gameId != facts.bundle.member.gameId ||
        clause.definition.entity != player.id) {
      return;
    }
    draftEvent = clause;
    editing = true;
    tab = 'Readout';
    notifyListeners();
  }

  Future<void> openOffer(MarketClause clause) async {
    validThreshold = true;
    await updateResearch(
      updatingContext ? _pendingResearch : researchQuery,
      offer: clause,
    );
  }

  PlayerEvidence get evidence => PlayerEvidence(
    facts: facts,
    player: player,
    result: result,
    history: history,
    scope: scope,
    coverage: coverage,
    tab: tab,
  );
  @override
  void dispose() {
    disposed = true;
    marketFeed?.removeListener(_quotesChanged);
    if (_ownsHistory) playerHistory.dispose();
    super.dispose();
  }
}
