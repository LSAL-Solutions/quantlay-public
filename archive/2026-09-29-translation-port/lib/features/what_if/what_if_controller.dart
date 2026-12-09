import 'dart:convert';

import 'package:flutter/material.dart';

import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_controller.dart';
import '../explorer/explorer_repository.dart';
import '../markets/market_contract.dart';
import 'conditioned_view.dart';
import 'user_dataset.dart';
import 'view_store.dart';

/// A guided local conversation with explicit seams for the future harness.
/// No language-model inference, external upload or simulator execution occurs.
class WhatIfController extends ChangeNotifier {
  WhatIfController({
    ExplorerRepository? repository,
    ConditionedViewStore? store,
  }) : repository = repository ?? ExplorerRepository(),
       store = store ?? LocalConditionedViewStore() {
    view = ConditionedView(id: newId('view'));
    try {
      saved = this.store.read();
    } catch (_) {
      storageError =
          'Saved views could not be read. They have been left untouched.';
    }
  }
  final ExplorerRepository repository;
  final ConditionedViewStore store;
  final composer = TextEditingController();
  late ConditionedView view;
  List<SavedConditionedView> saved = [];
  final turns = <ViewTurn>[];
  final results = <ViewResultRef>[];
  String? focusedResultId;
  void focusResult(String id) {
    focusedResultId = id;
    emit();
  }

  /// Bumped when a result asks the page to bring the composer forward.
  int composerFocusRequests = 0;

  /// From a result into the draft: a reference the person can finish, never
  /// a sent message and never a run. A non-empty draft keeps its words.
  void askAboutResult(String id) {
    final r = results.where((r) => r.id == id).firstOrNull;
    if (r == null) return;
    final reference =
        'About "${r.name}" (${r.matchup.conditionsLabel(r.team)}): ';
    compose(reference);
  }

  /// Keep any unfinished words when another reader hands a question here.
  void compose(String text) {
    final current = composer.text;
    if (!current.contains(text)) {
      final next = current.trim().isEmpty
          ? text
          : '${current.trimRight()}\n$text';
      composer.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
    }
    composerFocusRequests++;
    emit();
  }

  final datasets = <DataProposal>[];
  final resultControllers = <String, ExplorerController>{};
  final resultErrors = <String, String>{};
  final pendingResults = <String>{};
  final expandedDetails = <String>{};
  List<ExplorerMember> catalog = [];
  final teamNames = <String, String>{};
  ExplorerBundle? baseline;
  String? baselineError;
  bool baselineLoading = false;
  int _baselineTicket = 0;
  WhatIfPreset? pendingPreset;

  /// A reference is loaded independently of results. Opening the workspace
  /// never creates a run, a result, or a change to the selected inputs.
  Future<void> loadBaseline() async {
    final ticket = ++_baselineTicket;
    final active = view.active;
    final member = active?.snapshot != null
        ? catalog.where((m) => m.gameId == active!.snapshot!.gameId).firstOrNull
        : active != null
        ? null
        : view.team != null
        ? teamMatchups.firstOrNull
        : catalog.where((m) => m.gameId == leadGameId).firstOrNull ??
              catalog.firstOrNull;
    baseline = null;
    baselineError = null;
    baselineLoading = member != null;
    emit();
    if (member == null) return;
    try {
      final next = await repository.load(
        member.gameId,
        expectedDigest: active?.snapshot?.digest ?? member.digest,
      );
      if (disposed || ticket != _baselineTicket) return;
      if (active?.snapshot != null && !active!.snapshot!.matches(next)) {
        throw const FormatException('Baseline identity differs.');
      }
      baseline = next;
    } catch (_) {
      if (disposed || ticket != _baselineTicket) return;
      baselineError = 'This saved baseline is unavailable. Retry to load its original version.';
    }
    if (disposed || ticket != _baselineTicket) return;
    baselineLoading = false;
    emit();
  }

  List<String> inputProposals(WhatIfInputSlot slot) => [
    for (final note in view.active?.assumptions ?? <String>[])
      if (note.startsWith(slot.prefix)) note.substring(slot.prefix.length),
  ];
  void setInputProposal(WhatIfInputSlot slot, String text) {
    final active = view.active;
    if (active == null) return;
    updateMatchup(
      active.copy(
        assumptions: [
          for (final note in active.assumptions)
            if (!note.startsWith(slot.prefix)) note,
          if (text.trim().isNotEmpty) '${slot.prefix}${text.trim()}',
        ],
      ),
    );
  }

  int get inputChangeCount =>
      (view.active?.assumptions.length ?? 0) +
      datasets.where((d) => d.matchupId == view.activeId).length;
  bool get draftSaved {
    final entry = saved.where((s) => s.view.id == view.id).firstOrNull;
    return entry != null &&
        jsonEncode(entry.view.toJson()) == jsonEncode(view.toJson()) &&
        jsonEncode(entry.results.map((r) => r.toJson()).toList()) ==
            jsonEncode(results.map((r) => r.toJson()).toList()) &&
        jsonEncode(entry.datasets.map((d) => d.toJson()).toList()) ==
            jsonEncode(datasets.map((d) => d.toJson()).toList());
  }

  void usePreset(WhatIfPreset preset) {
    if (view.active == null) {
      pendingPreset = preset;
      if (view.team == null) {
        start();
      } else {
        message(
          'Choose a matchup for ${preset.label.toLowerCase()}.',
          kind: ViewTurnKind.matchup,
        );
      }
      return;
    }
    setInputProposal(preset.slot, preset.note);
    notice = '${preset.label} added as a proposal. No run has been queued.';
    emit();
  }

  void _applyPendingPreset() {
    final preset = pendingPreset;
    pendingPreset = null;
    if (preset != null) usePreset(preset);
  }

  String? error, storageError, notice;
  bool loading = false, initialized = false, disposed = false;
  int _id = 0, _ticket = 0;
  String newId(String kind) =>
      '$kind-${DateTime.now().microsecondsSinceEpoch}-${++_id}';
  void emit() {
    if (!disposed) notifyListeners();
  }

  String name(String code) => teamNames[code] ?? code;
  Future<void>? _initializing;
  Future<void> init() {
    if (initialized) return Future.value();
    return _initializing ??= _initialize().whenComplete(
      () => _initializing = null,
    );
  }

  Future<void> _initialize() async {
    loading = true;
    error = null;
    emit();
    try {
      catalog = await repository.catalog();
      for (final m in catalog) {
        teamNames[m.homeCode] = m.home;
        teamNames[m.awayCode] = m.away;
      }
      initialized = true;
    } catch (_) {
      error = 'Saved matchups are unavailable. Try again to choose a team.';
    }
    loading = false;
    emit();
    if (initialized) await loadBaseline();
  }

  void message(
    String text, {
    bool user = false,
    ViewTurnKind kind = ViewTurnKind.text,
    ViewMatchup? matchup,
    List<String> resultIds = const [],
  }) {
    turns.add(
      ViewTurn(
        id: newId('turn'),
        text: text,
        user: user,
        kind: kind,
        matchup: matchup,
        resultIds: resultIds,
      ),
    );
    emit();
  }

  void start() => message(
    'Which team would you like to build around?',
    kind: ViewTurnKind.team,
  );
  void chooseTeam(String team) {
    if (!teamNames.containsKey(team)) return;
    if (view.team != null && view.team != team) {
      message(
        'Start a new view to build around a different team. Your existing results keep their original team.',
      );
      return;
    }
    view = view.copy(
      team: team,
      name: view.name == 'Untitled view'
          ? '${name(team)} · my view'
          : view.name,
    );
    loadBaseline();
    message(name(team), user: true);
    message(
      'Choose a published matchup, or draft another opponent and week.',
      kind: ViewTurnKind.matchup,
    );
  }

  List<ExplorerMember> get teamMatchups => catalog
      .where((m) => m.homeCode == view.team || m.awayCode == view.team)
      .toList();
  void _recordMatchupChoice(ViewMatchup matchup) {
    final i = turns.lastIndexWhere((t) => t.kind == ViewTurnKind.matchup);
    if (i >= 0 && turns[i].matchup == null) {
      final t = turns[i];
      turns[i] = ViewTurn(
        id: t.id,
        text: t.text,
        kind: t.kind,
        matchup: matchup,
      );
    }
  }

  void chooseMatchup(ExplorerMember member) {
    if (!teamMatchups.contains(member)) return;
    final prior = view.active;
    final existing = view.matchups
        .where((m) => m.snapshot?.gameId == member.gameId)
        .firstOrNull;
    final matchup =
        existing ??
        ViewMatchup(
          id: newId('context'),
          opponent: member.homeCode == view.team
              ? member.awayCode
              : member.homeCode,
          week: member.week,
          season: member.season,
          snapshot: ViewSnapshot.fromMember(member),
          conditions: prior?.conditions ?? [],
        );
    view = view.copy(
      matchups: existing == null ? [...view.matchups, matchup] : null,
      activeId: matchup.id,
    );
    _recordMatchupChoice(matchup);
    loadBaseline();
    _applyPendingPreset();
    message(matchup.label(view.team!), user: true);
    showDraft();
  }

  void hypothetical(String opponent, int week, int season) {
    if (view.team == null ||
        opponent == view.team ||
        !teamNames.containsKey(opponent) ||
        week < 1 ||
        week > 22 ||
        season < 2020 ||
        season > 2100) {
      return;
    }
    final published = teamMatchups
        .where(
          (m) =>
              (m.homeCode == opponent || m.awayCode == opponent) &&
              m.week == week &&
              m.season == season,
        )
        .firstOrNull;
    if (published != null) {
      chooseMatchup(published);
      return;
    }
    final next = ViewMatchup(
      id: newId('context'),
      opponent: opponent,
      week: week,
      season: season,
      conditions: view.active?.conditions ?? [],
    );
    view = view.copy(matchups: [...view.matchups, next], activeId: next.id);
    _recordMatchupChoice(next);
    loadBaseline();
    _applyPendingPreset();
    message('Draft ${view.team} vs $opponent · W$week · $season', user: true);
    showDraft();
  }

  void activate(String id) {
    if (!view.matchups.any((m) => m.id == id)) return;
    view = view.copy(activeId: id);
    loadBaseline();
    showDraft();
  }

  void showDraft() => message(
    view.active!.hypothetical
        ? 'This is a hypothetical context. Add your question now; a new run can be requested when the harness is connected.'
        : 'Shape a question using the saved games, or propose an input change for a future run.',
    kind: ViewTurnKind.draft,
    matchup: view.active,
  );
  void updateMatchup(ViewMatchup next) {
    view = view.copy(
      matchups: [
        for (final old in view.matchups) old.id == next.id ? next : old,
      ],
    );
    // Only the latest draft tool is editable. Older responses remain receipts.
    final i = turns.lastIndexWhere((t) => t.kind == ViewTurnKind.draft);
    if (i >= 0 && turns[i].matchup?.id == next.id) {
      final old = turns[i];
      turns[i] = ViewTurn(
        id: old.id,
        text: old.text,
        kind: old.kind,
        matchup: next,
      );
    }
    notice = null;
    emit();
  }

  void condition(ViewCondition value) {
    final m = view.active;
    if (m == null) return;
    updateMatchup(
      m.copy(
        conditions: [...m.conditions.where((c) => c.id != value.id), value],
      ),
    );
  }

  void removeCondition(String id) {
    final m = view.active;
    if (m != null) {
      updateMatchup(
        m.copy(conditions: m.conditions.where((c) => c.id != id).toList()),
      );
    }
  }

  void assumption(String text) {
    final m = view.active;
    if (m != null && text.trim().isNotEmpty) {
      updateMatchup(m.copy(assumptions: [...m.assumptions, text.trim()]));
    }
  }

  void removeAssumption(String text) {
    final m = view.active;
    if (m != null) {
      updateMatchup(
        m.copy(assumptions: m.assumptions.where((a) => a != text).toList()),
      );
    }
  }

  bool draftEditable(ViewTurn t) =>
      t.kind == ViewTurnKind.draft &&
      t.id == turns.lastWhere((v) => v.kind == ViewTurnKind.draft).id &&
      t.matchup?.id == view.activeId;
  bool get requiresRun =>
      view.active?.assumptions.isNotEmpty == true ||
      datasets.any((d) => d.matchupId == view.activeId);
  void submit(String raw) {
    final text = raw.trim();
    if (text.isEmpty || loading) return;
    composer.clear();
    message(text, user: true);
    final normalized = text
        .toLowerCase()
        .replaceAll(RegExp(r'[?.!]$'), '')
        .trim();
    if (view.team == null) {
      final matches = teamNames.entries
          .where(
            (e) =>
                normalized == e.key.toLowerCase() ||
                normalized == e.value.toLowerCase() ||
                normalized == 'start with ${e.key.toLowerCase()}',
          )
          .toList();
      if (matches.length == 1) {
        chooseTeam(matches.single.key);
      } else {
        message(
          'Choose your team below. Free-form interpretation will be available with the connected assistant.',
          kind: ViewTurnKind.team,
        );
      }
      return;
    }
    if (view.active == null) {
      message(
        'Choose the opponent and week for this question.',
        kind: ViewTurnKind.matchup,
      );
      return;
    }
    final total = RegExp(r'^(?:total )?(over|under) (\d+(?:\.\d+)?)$')
        .firstMatch(normalized);
    if (total != null) {
      condition(
        ViewCondition(
          id: newId('condition'),
          measure: ViewMeasure.total,
          comparator: total[1] == 'over'
              ? MarketComparator.over
              : MarketComparator.under,
          line: double.parse(total[2]!),
        ),
      );
      showDraft();
    } else if (normalized == '${view.team!.toLowerCase()} wins' ||
        normalized == 'my team wins') {
      condition(
        ViewCondition(id: newId('condition'), measure: ViewMeasure.win),
      );
      showDraft();
    } else if (normalized == 'show distribution' && results.isNotEmpty) {
      present(results.last.id, ViewChart.histogram);
      message(
        'The latest result now includes its score distribution. Its saved games and conditions are unchanged.',
      );
    } else {
      message(
        'I’ve kept your request here. Use the controls to define exact conditions, or add it as an input-change note for the harness. Free-form interpretation is not connected yet.',
      );
      showDraft();
    }
  }

  Future<void> openSaved({bool baselineOnly = false}) async {
    final draft = view.active, team = view.team;
    if (draft?.snapshot == null || team == null || loading) return;
    if (requiresRun && !baselineOnly) {
      error = 'This draft changes inputs. Open the unchanged baseline explicitly, or prepare a run request.';
      emit();
      return;
    }
    final captured = draft!.copy(assumptions: []);
    final result = ViewResultRef(
      id: newId('result'),
      name: '${name(team)} · view ${results.length + 1}',
      team: team,
      matchup: captured,
      createdAt: DateTime.now(),
      chart: captured.chart,
    );
    final ticket = ++_ticket;
    loading = true;
    error = null;
    emit();
    final controller = await _resolve(result);
    if (disposed || ticket != _ticket) {
      controller?.dispose();
      return;
    }
    loading = false;
    if (controller != null) {
      results.add(result);
      focusedResultId = result.id;
      resultControllers[result.id] = controller;
      _observe(result.id, controller);
      message(
        baselineOnly
            ? 'Unchanged saved baseline · proposed inputs have not been applied.'
            : 'Your question, applied to this published forecast. No new simulation was run.',
        kind: ViewTurnKind.result,
        resultIds: [result.id],
      );
    } else {
      error = resultErrors[result.id];
    }
    emit();
  }

  Future<ExplorerController?> _resolve(ViewResultRef result) async {
    final controller = ExplorerController(repository: repository);
    try {
      await controller.load(
        result.matchup.snapshot!.gameId,
        expectedDigest: result.matchup.snapshot!.digest,
      );
      if (controller.bundle == null ||
          !result.matchup.snapshot!.matches(controller.bundle!)) {
        throw const FormatException('Saved publication identity differs.');
      }
      await controller.market.load();
      if (controller.market.population == null) {
        throw const FormatException('Full saved population unavailable.');
      }
      controller.market.replaceDraft(
        result.matchup.conditions
            .map(
              (c) => MarketClause(
                id: c.id,
                definition: c.definition(result.matchup, result.team),
              ),
            )
            .toList(),
      );
      if (!await controller.market.applyAsync()) {
        throw FormatException(
          controller.market.draftError ?? 'Condition unavailable.',
        );
      }
      if (result.pinnedPath != null) {
        controller.select(result.pinnedPath!);
        controller.pin();
      }
      if (result.selectedPath != null) {
        controller.select(result.selectedPath!);
      } else {
        controller.clearSelection();
      }
      if (result.checkpoint != null) controller.checkpoint(result.checkpoint!);
      return controller;
    } catch (_) {
      controller.dispose();
      resultErrors[result.id] = 'This exact saved result is unavailable. It has not been replaced with another forecast or a sample estimate.';
      return null;
    }
  }

  void _observe(String id, ExplorerController c) => c.addListener(() {
    final index = results.indexWhere((r) => r.id == id);
    if (index < 0 || disposed) return;
    results[index] = results[index].withPresentation(
      pathState: true,
      selectedPath: c.selectedOrdinal,
      pinnedPath: c.pinnedOrdinal,
      checkpoint: c.selectedCheckpoint,
    );
    emit();
  });
  Future<void> restoreResult(String id) async {
    if (pendingResults.contains(id) || resultControllers.containsKey(id)) {
      return;
    }
    final ref = results.where((r) => r.id == id).firstOrNull;
    if (ref == null) return;
    final ticket = _ticket;
    pendingResults.add(id);
    resultErrors.remove(id);
    emit();
    final c = await _resolve(ref);
    if (disposed || ticket != _ticket) {
      c?.dispose();
      return;
    }
    pendingResults.remove(id);
    if (c != null) {
      resultControllers[id] = c;
      _observe(id, c);
    }
    emit();
  }

  void stop() {
    ++_ticket;
    loading = false;
    notice =
        'Stopped opening the saved result. Previous results are unchanged.';
    emit();
  }

  void present(String id, ViewChart chart) {
    final i = results.indexWhere((r) => r.id == id);
    if (i < 0) return;
    results[i] = results[i].withPresentation(chart: chart);
    emit();
  }

  void pinResult(String id) {
    final i = results.indexWhere((r) => r.id == id);
    if (i >= 0) {
      results[i] = results[i].withPresentation(pinned: !results[i].pinned);
      emit();
    }
  }

  void compare(String first, String second) {
    if (first == second ||
        !results.any((r) => r.id == first) ||
        !results.any((r) => r.id == second)) {
      return;
    }
    message(
      'Compare named views · combined final points, including OT. Each view keeps its own population.',
      kind: ViewTurnKind.comparison,
      resultIds: [first, second],
    );
  }

  void addData(DataProposal proposal) {
    if (proposal.matchupId != view.activeId) return;
    datasets.add(proposal);
    message(
      '${proposal.fileName} · ${proposal.rowCount} rows mapped as a proposal. Awaiting harness validation; the saved forecast is unchanged.',
    );
    showDraft();
  }

  void removeData(String id) {
    datasets.removeWhere((d) => d.id == id);
    emit();
  }

  String handoff() => const JsonEncoder.withIndent('  ').convert({
    'object': 'QuantlayConditionedRunProposalV1',
    'status': 'draft_not_submitted',
    'viewId': view.id,
    'focalTeam': view.team,
    'requestedPopulationCount': baseline?.populationCount,
    'context': view.active?.toJson(),
    'dataProposals': datasets
        .where((d) => d.matchupId == view.activeId)
        .map((d) => d.toJson())
        .toList(),
    'requiredAdmission': [
      'resolve identities and clocks',
      'validate units and missingness',
      'map to registered tensor coordinates',
      'verify supported operators and provenance',
      'review world diff',
      'execute separately from saved baseline',
    ],
    'execution': null,
  });
  bool save(String name, {required bool followTeam}) {
    if (name.trim().isEmpty || view.team == null) return false;
    if (storageError != null) {
      notice = storageError;
      emit();
      return false;
    }
    final next = view.copy(name: name.trim(), followTeam: followTeam);
    final entry = SavedConditionedView(
      view: next,
      updatedAt: DateTime.now(),
      turns: turns,
      results: results,
      datasets: datasets,
    );
    final list = [entry, ...saved.where((s) => s.view.id != view.id)];
    if (!store.write(list)) {
      notice = 'Local storage is unavailable. This view remains open, but has not been saved.';
      emit();
      return false;
    }
    view = next;
    saved = list;
    notice = 'Saved on this device. Data mappings and the first five preview rows are included; original files are not stored.';
    emit();
    return true;
  }

  void reopen(SavedConditionedView entry) {
    _clear();
    view = entry.view;
    turns.addAll(entry.turns);
    results.addAll(entry.results);
    datasets.addAll(entry.datasets);
    loadBaseline();
    notice =
        'Reopened ${view.name}. Results resolve their original publication.';
    emit();
    for (final r in results) {
      restoreResult(r.id);
    }
  }

  void fresh() {
    _clear();
    view = ConditionedView(id: newId('view'));
    loadBaseline();
    emit();
  }

  void _clear() {
    ++_ticket;
    ++_baselineTicket;
    baseline = null;
    baselineError = null;
    baselineLoading = false;
    pendingPreset = null;
    for (final c in resultControllers.values) {
      c.dispose();
    }
    resultControllers.clear();
    resultErrors.clear();
    pendingResults.clear();
    expandedDetails.clear();
    turns.clear();
    results.clear();
    datasets.clear();
    composer.clear();
    loading = false;
    error = notice = null;
  }

  @override
  void dispose() {
    disposed = true;
    _clear();
    composer.dispose();
    super.dispose();
  }
}
