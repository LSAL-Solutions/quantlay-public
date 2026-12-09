import 'dart:async';

import '../calculations/forecast_calculator.dart';
import '../commands/command.dart';
import '../../platform/boot_trail.dart';

import 'package:flutter/foundation.dart';

import '../explorer/explorer_bundle.dart';
import 'market_contract.dart';
import 'market_population.dart';
import 'market_result.dart';

class MarketFilterController extends ChangeNotifier {
  MarketFilterController({
    MarketPopulationRepository? repository,
    this.backgroundCalculations = backgroundCalculationsEnabled,
  }) : repository = repository ?? MarketPopulationRepository();
  final MarketPopulationRepository repository;
  final bool backgroundCalculations;
  ExplorerBundle? bundle;
  GameIdentity? catalogIdentity;
  MarketPopulation? population;
  MarketCatalog? catalog, pendingCatalog;
  bool catalogAvailable = true;

  /// Each offer and quote this game's catalogs have carried, by id, as a
  /// fingerprint of what the id may never change: a check that holds no
  /// earlier revision's objects, so a catalog let go is gone.
  final Map<String, int> _offersSeen = {};
  final Map<String, int> _quotesSeen = {};
  static int _offerPrint(MarketOffer o) =>
      Object.hash(o.definition.identity, o.source);
  static int _quotePrint(MarketQuote q) =>
      Object.hash(q.offerId, q.american, q.source, q.quotedAt);
  void catalogUnavailable() {
    if (!catalogAvailable || catalog == null) return;
    catalogAvailable = false;
    notifyListeners();
  }

  /// Whether this game's book prices are read. A desktop reads them with
  /// the game; a phone only once a market list's rows are in view and need
  /// them (rows in view), so a phone's first screens of a game never decode
  /// its odds catalog. Asked once, it stands for the game.
  bool get pricesWanted => !compactMemoryBudget || _pricesWanted;
  bool _pricesWanted = false;

  /// A market list's rows are on screen: read their prices. A desktop
  /// reads them already, so nothing changes there.
  void wantPrices() {
    if (_disposed || pricesWanted) return;
    _pricesWanted = true;
    bootTrail('market ${catalogIdentity?.member.gameId}: rows in view');
    notifyListeners();
  }

  /// A phone holds one catalog ([compactMemoryBudget]): before a newer
  /// revision is read, the one held is let go rather than kept beside it.
  /// The newer one then takes its place, and the game's lines stay where
  /// they were, as a pending catalog leaves them.
  void releaseCatalog() {
    if (_disposed || (catalog == null && pendingCatalog == null)) return;
    catalog = pendingCatalog = null;
    _released = true;
    notifyListeners();
  }

  bool _released = false;

  MarketQuery? applied, draft;
  MarketResult? result;
  bool _disposed = false;
  int _revision = 0, _row = 0;

  /// The read of the game's saved population, as the view's command: what
  /// the rows show while they wait and when it did not come is its state.
  /// The controller passes its notices on, so the views that listen to the
  /// controller see the population arrive with the read's end in one step.
  late final loadPopulation = Command0<void>(_loadPopulation)
    ..addListener(_populationChanged);
  bool _binding = false;
  Completer<void>? _populationRequest;
  void _populationChanged() {
    if (!_binding && !_disposed) notifyListeners();
  }

  /// The population is on its way.
  bool get loading => loadPopulation.running;

  /// Why the population did not come, for the rows to show beside a retry.
  String? get error => loadPopulation.message;
  String get newRowId => 'condition-${++_row}';
  bool get hasApplied =>
      (applied?.clauses.isNotEmpty ?? false) || applied?.population != null;
  bool get dirty => draft?.contentKey != applied?.contentKey;
  List<MarketClause> get draftClauses => draft?.clauses ?? const [];
  bool get canApply =>
      !_disposed &&
      population != null &&
      draft != null &&
      [
        ...draftClauses,
        ...?draft?.population?.clauses,
      ].every((c) => population!.unavailable(c.definition) == null);
  String? get draftError => population == null
      ? error
      : draftClauses
            .map((c) => population!.unavailable(c.definition))
            .whereType<String>()
            .firstOrNull;
  MarketResult? _preview;
  int _previewTicket = 0, _applyTicket = 0;
  MarketResult? get preview => !canApply
      ? null
      : backgroundCalculations
      ? (_preview?.query.contentKey == draft?.contentKey ? _preview : null)
      : MarketResult.evaluate(population!, draft!);

  Timer? _previewDelay;
  void _schedulePreview() {
    if (!backgroundCalculations) return;
    _previewDelay?.cancel();
    ++_previewTicket;
    _previewDelay = Timer(const Duration(milliseconds: 120), _refreshPreview);
  }

  Future<void> _refreshPreview() async {
    if (!backgroundCalculations || !canApply) return;
    final ticket = ++_previewTicket, p = population!, q = draft!;
    final result = await MarketResult.prepare(p, q);
    if (_disposed ||
        ticket != _previewTicket ||
        population != p ||
        draft != q) {
      return;
    }
    _preview = result;
    notifyListeners();
  }

  Future<bool> applyAsync() async {
    if (!canApply) return false;
    final ticket = ++_applyTicket, p = population!, q = draft!;
    if (backgroundCalculations) await MarketResult.prepare(p, q);
    if (_disposed || ticket != _applyTicket || population != p || draft != q) {
      return false;
    }
    return apply();
  }

  Future<bool> applyDirectAsync(MarketQuery query) async {
    final p = population, ticket = ++_applyTicket;
    if (p == null || query.snapshotKey != bundle?.snapshotKey) return false;
    try {
      if (backgroundCalculations) await MarketResult.prepare(p, query);
    } on FormatException {
      return false;
    }
    if (_disposed || ticket != _applyTicket || population != p) return false;
    return applyDirect(query);
  }

  void bind(ExplorerBundle? value) {
    final GameIdentity? identity = value;
    if (bundle?.snapshotKey == value?.snapshotKey &&
        catalogIdentity?.snapshotKey == identity?.snapshotKey) {
      return;
    }
    ++_previewTicket;
    ++_applyTicket;
    _preview = null;
    repository.release();
    bundle = value;
    catalogIdentity = identity;
    population = null;
    catalog = pendingCatalog = null;
    catalogAvailable = true;
    _pricesWanted = _released = false;
    _offersSeen.clear();
    _quotesSeen.clear();
    result = null;
    _binding = true;
    loadPopulation.cancel();
    _populationRequest = null;
    _binding = false;
    applied = value == null
        ? null
        : MarketQuery(
            snapshotKey: value.snapshotKey,
            revision: ++_revision,
            clauses: const [],
          );
    draft = applied;
    notifyListeners();
  }

  /// Reads the game's saved population once. Concurrent callers await
  /// the same request, including callers preparing the complete Props list.
  Future<void> load() {
    final b = bundle;
    if (_disposed || b == null || population != null) {
      return Future.value();
    }
    if (_populationRequest case final request?) return request.future;
    final request = Completer<void>();
    _populationRequest = request;
    loadPopulation.execute().then<void>(
      (_) {
        if (identical(_populationRequest, request)) _populationRequest = null;
        request.complete();
      },
      onError: (Object error, StackTrace trace) {
        if (identical(_populationRequest, request)) _populationRequest = null;
        request.completeError(error, trace);
      },
    );
    return request.future;
  }

  Future<Result<void>> _loadPopulation() async {
    final b = bundle!;
    final ticket = loadPopulation.ticket;
    bool current() =>
        !_disposed &&
        loadPopulation.isCurrent(ticket) &&
        bundle?.snapshotKey == b.snapshotKey;
    try {
      final p = await repository.load(b);
      if (!current()) return const Result.ok(null);
      if (backgroundCalculations) {
        await MarketResult.prepareBatch(p, [
          applied!,
          for (final q in ExplorerQuestion.values)
            if (MarketDefinition.forQuestion(b, q) case final d?)
              MarketQuery(
                snapshotKey: b.snapshotKey,
                revision: 0,
                clauses: [MarketClause(id: 'quick-question', definition: d)],
              ),
        ]);
      }
      if (!current()) return const Result.ok(null);
      // The swap is staged: blocks hold their prior state until the
      // population is ready, and a population that lands mid-gesture waits
      // for the gesture to end, so the arrival never lands under a drag or
      // a scroll. It reads as the population arriving, not the page stalling.
      // The command's own end is the one notice, with the population set.
      void publish() {
        if (!current()) return;
        population = p;
        result = MarketResult.evaluate(p, applied!);
        _refreshPreview();
      }

      if (_hold) {
        final released = Completer<void>();
        _held = () {
          publish();
          released.complete();
        };
        await released.future;
      } else {
        publish();
      }
      return const Result.ok(null);
    } catch (_) {
      return const Result.failure(
        FormatException(
          'The full retained population is unavailable. No sample-based chance has been substituted.',
        ),
      );
    }
  }

  bool _hold = false;
  void Function()? _held;

  /// True while the reader is mid-gesture on the page: a population that
  /// arrives meanwhile is held and published when the gesture ends.
  bool get hold => _hold;
  set hold(bool value) {
    if (_hold == value) return;
    _hold = value;
    notifyListeners();
    if (!value) {
      final held = _held;
      _held = null;
      held?.call();
    }
  }

  void openDraft() {
    if (!dirty) draft = applied;
    load();
  }

  void replaceDraft(List<MarketClause> clauses) {
    final b = bundle;
    if (b == null || _disposed) return;
    draft = MarketQuery(
      snapshotKey: b.snapshotKey,
      revision: ++_revision,
      clauses: clauses,
      join: clauses.length < 2 ? MarketJoin.all : draft?.join ?? MarketJoin.all,
      population: draft?.population,
    );
    notifyListeners();
    _schedulePreview();
  }

  void replaceQuery(MarketQuery query) {
    if (_disposed || query.snapshotKey != bundle?.snapshotKey) return;
    draft = MarketQuery(
      snapshotKey: query.snapshotKey,
      revision: ++_revision,
      clauses: query.clauses,
      join: query.join,
      population: query.population,
      displayLabel: query.displayLabel,
    );
    notifyListeners();
    _schedulePreview();
  }

  void putDraft(MarketClause clause) => replaceDraft([
    for (final old in draftClauses)
      if (old.id == clause.id) clause else old,
    if (!draftClauses.any((old) => old.id == clause.id)) clause,
  ]);
  void removeDraft(String id) =>
      replaceDraft(draftClauses.where((c) => c.id != id).toList());
  void discardDraft() {
    draft = applied;
    _schedulePreview();
    notifyListeners();
  }

  bool apply() {
    if (!canApply) return false;
    final next = MarketResult.evaluate(population!, draft!);
    applied = draft;
    result = next;
    notifyListeners();
    return true;
  }

  /// Applies a direct manipulation while retaining any uncommitted editor.
  /// The caller supplies the complete query, including its parent and join.
  bool applyDirect(MarketQuery query) {
    final p = population;
    if (_disposed ||
        p == null ||
        query.snapshotKey != bundle?.snapshotKey ||
        [
          ...query.clauses,
          ...?query.population?.clauses,
        ].any((clause) => p.unavailable(clause.definition) != null)) {
      return false;
    }
    final next = MarketQuery(
      snapshotKey: query.snapshotKey,
      revision: ++_revision,
      clauses: query.clauses,
      join: query.join,
      population: query.population,
      displayLabel: query.displayLabel,
    );
    final nextResult = MarketResult.evaluate(p, next);
    final pending = dirty ? draft : null;
    applied = next;
    draft = pending ?? next;
    result = nextResult;
    notifyListeners();
    return true;
  }

  void removeApplied(String id) {
    final current = applied;
    if (current == null) return;
    final oldDraft = dirty ? draft : null;
    final remaining = current.clauses.where((c) => c.id != id).toList();
    replaceQuery(
      MarketQuery(
        snapshotKey: current.snapshotKey,
        revision: current.revision,
        clauses: remaining,
        join: remaining.length < 2 ? MarketJoin.all : current.join,
        population: current.population,
      ),
    );
    apply();
    if (oldDraft != null) {
      draft = oldDraft;
      notifyListeners();
    }
  }

  void clear() {
    ++_applyTicket;
    ++_previewTicket;
    final b = bundle;
    if (b == null) return;
    applied = MarketQuery(
      snapshotKey: b.snapshotKey,
      revision: ++_revision,
      clauses: const [],
    );
    draft = applied;
    result = population == null
        ? null
        : MarketResult.evaluate(population!, applied!);
    notifyListeners();
  }

  /// Feed updates never move a chosen line or switch a selected quote.
  void acceptCatalog(MarketCatalog next) {
    if (!_disposed &&
        next.gameId == catalogIdentity?.member.gameId &&
        !catalogAvailable &&
        next.revision == (pendingCatalog ?? catalog)?.revision) {
      catalogAvailable = true;
      notifyListeners();
      return;
    }
    if (_disposed ||
        next.gameId != catalogIdentity?.member.gameId ||
        next.revision == (pendingCatalog ?? catalog)?.revision ||
        ((pendingCatalog ?? catalog)?.asOf.isAfter(next.asOf) ?? false)) {
      return;
    }
    {
      // An immutable ID cannot silently change its event or quoted price.
      for (final offer in next.offers) {
        final old = _offersSeen[offer.id];
        if (old != null && old != _offerPrint(offer)) return;
      }
      for (final quote in next.quotes) {
        final old = _quotesSeen[quote.id];
        if (old != null && old != _quotePrint(quote)) return;
      }
    }
    _offersSeen.addEntries(
      next.offers.map((o) => MapEntry(o.id, _offerPrint(o))),
    );
    _quotesSeen.addEntries(
      next.quotes.map((q) => MapEntry(q.id, _quotePrint(q))),
    );
    catalogAvailable = true;
    if (catalog == null || compactMemoryBudget) {
      // A phone never keeps a pending second catalog: a newer revision
      // takes the held one's place, leaving the lines as a pending one does.
      final first = catalog == null && !_released;
      catalog = next;
      pendingCatalog = null;
      _rememberLines(next, replace: first);
    } else {
      pendingCatalog = next;
      _rememberLines(next, replace: false);
    }
    notifyListeners();
  }

  void refreshCatalog() {
    if (pendingCatalog == null) return;
    catalog = pendingCatalog;
    pendingCatalog = null;
    _rememberLines(catalog!);
    notifyListeners();
  }

  /// The game's quick questions ask at the book's main lines the held
  /// catalog quotes. Like a chosen line they move only when the reader takes
  /// a newer catalog; a newer one gives lines only to a game that had none.
  void _rememberLines(MarketCatalog c, {bool replace = true}) =>
      GameLines.rememberBook(c.gameId, c.mainLines, replace: replace);

  MarketQuote? currentQuote(MarketClause clause) {
    final q = clause.quote;
    if (q == null || !catalogAvailable) return null;
    return (pendingCatalog ?? catalog)?.quotes
        .where((v) => v.id == q.id && v.offerId == q.offerId)
        .firstOrNull;
  }

  String quoteStatus(MarketClause clause, DateTime now) {
    if (clause.custom) return 'Custom question · no sportsbook price';
    final q = currentQuote(clause);
    if (q == null) {
      return 'Selected price unavailable · choose a replacement explicitly';
    }
    if (q.quotedAt.isAfter(now.add(const Duration(minutes: 2)))) {
      return 'Future-dated quote · price unavailable';
    }
    if (q.status != MarketQuoteStatus.active) {
      return 'Price ${q.status.name} · question preserved';
    }
    if (now.difference(q.quotedAt) > const Duration(minutes: 2)) {
      return 'Saved quote · ${readerStamp(q.quotedAt)}';
    }
    return 'Quoted ${readerStamp(q.quotedAt)}';
  }

  @override
  void dispose() {
    _previewDelay?.cancel();
    _disposed = true;
    _binding = true;
    loadPopulation.cancel();
    loadPopulation.dispose();
    super.dispose();
  }
}
