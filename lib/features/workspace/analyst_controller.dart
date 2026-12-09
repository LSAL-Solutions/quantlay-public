import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../markets/market_contract.dart';
import '../builds/research_build.dart';
import '../players/player_evidence.dart';
import '../matchup_signature/matchup_signature.dart';

import 'package:flutter/widgets.dart';

import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_controller.dart';
import '../explorer/finding_threshold_ladder.dart' show bookPrice;
import '../explorer/odds.dart';
import '../homepage/home_analysis.dart';
import '../../platform/stateblock_view.dart';
import '../chat/chat_events.dart';
import '../chat/chat_repository.dart';
import '../chat/desk_api.dart';
import '../chat/desk_device.dart';
import '../chat/desk_inbox.dart';
import '../chat/desk_mentions.dart';
import '../chat/elements/attachment.dart';
import '../chat/elements/composer_mentions.dart';
import '../chat/elements/sources.dart';
import '../chat/elements/tool_timeline.dart';
import '../reading/game_reading_repository.dart';
import 'workspace_data.dart';
import 'attack_evidence.dart';
import '../../widgets/ask_badge.dart';

enum AnswerKind { finding, outcome, market, team, player, unavailable }

/// The vocabulary contains result references, not model-authored chart arrays.
@immutable
class AnswerSelection {
  const AnswerSelection(this.kind, this.resultRef, {this.show = false});
  final AnswerKind kind;
  final String resultRef;
  final bool show;
}

/// What a turn is asked in: the game on the page and the context the person brought. The game is its card's
/// identity, a complete saved forecast or the backend's reading of the game; the Desk answers either, and the saved
/// answers ([resolveSavedQuestion], [WorkspaceAnalyst.materialize]) read only a complete saved forecast ([bundle]).
@immutable
class AnalystContext {
  const AnalystContext(
    this.game,
    this.question,
    this.player, {
    this.attack,
    this.matchup,
    this.playerEvidence,
    this.researchBuild,
    this.researchQuery,
    this.researchCount,
    this.researchDenominator,
  });
  final MarketQuery? researchQuery;
  final int? researchCount, researchDenominator;
  final ResearchBuild? researchBuild;
  final GameIdentity game;
  final ExplorerQuestion question;
  final WorkspacePlayer? player;
  final AttackEvidence? attack;
  final MatchupEvidence? matchup;
  final PlayerEvidence? playerEvidence;

  /// The complete saved forecast, when the game has one.
  ExplorerBundle? get bundle => savedForecastOf(game);
}

/// A game's complete saved forecast, when its identity is one.
ExplorerBundle? savedForecastOf(GameIdentity game) => switch (game) {
  final ExplorerBundle b => b,
  _ => null,
};

typedef AnswerResolver = Future<AnswerSelection> Function(
  String question,
  AnalystContext context,
);

Future<AnswerSelection> resolveSavedQuestion(
  String input,
  AnalystContext context,
) async {
  final b = context.bundle;
  if (b == null) {
    return const AnswerSelection(AnswerKind.unavailable, 'unsupported');
  }
  final s = input.trim().toLowerCase().replaceAll(RegExp(r'[?.!]+$'), '');
  if (s == 'explain this build' && context.researchBuild != null) {
    return const AnswerSelection(AnswerKind.finding, 'research-build');
  }
  if (s == 'explain this matchup signature' &&
      context.matchup?.snapshotKey == b.snapshotKey) {
    return const AnswerSelection(AnswerKind.finding, 'matchup');
  }
  if (s == 'explain this attack' &&
      context.attack != null &&
      context.attack!.snapshotKey == b.snapshotKey) {
    return const AnswerSelection(AnswerKind.team, 'attack');
  }
  // Only the questions the game asks: the spread and the total at its own
  // lines, and neither without one.
  for (final q in ExplorerQuestion.values.where(
    (q) => q != ExplorerQuestion.all && b.asks(q),
  )) {
    final label = b.questionLabel(q).toLowerCase();
    final name = q == ExplorerQuestion.homeWin
        ? b.home
        : q == ExplorerQuestion.awayWin
        ? b.away
        : null;
    final options = {
      label,
      'show $label',
      'show the games $label',
      'how often does ${name?.toLowerCase()} win',
      'what is the chance ${name?.toLowerCase()} wins',
    };
    if (options.contains(s)) {
      return AnswerSelection(
        AnswerKind.outcome,
        'outcome:${q.name}',
        show: s.startsWith('show '),
      );
    }
  }
  if ({
    'explain this matchup',
    'explain the matchup',
    'what does this game look like',
  }.contains(s)) {
    return const AnswerSelection(AnswerKind.finding, 'brief');
  }
  if ({
    'compare with the market',
    'compare with the book',
    'how does that compare with the book',
    'how does that compare with the market',
  }.contains(s)) {
    return const AnswerSelection(AnswerKind.market, 'market');
  }
  for (final side in ['home', 'away']) {
    final name = (side == 'home' ? b.home : b.away).toLowerCase();
    if ({
      'where does $name run',
      'explore $name’s attack',
      'explore $name\'s attack',
    }.contains(s)) {
      return AnswerSelection(AnswerKind.team, 'team:$side');
    }
  }
  if ({
    'which players account for this',
    'compare recorded roles',
    'explain this player',
    'what is this player’s role',
    'what is this player\'s role',
  }.contains(s)) {
    return const AnswerSelection(AnswerKind.player, 'player');
  }
  return const AnswerSelection(AnswerKind.unavailable, 'unsupported');
}

/// Immutable answer context survives game switches and pins. A future model
/// adapter may select from this vocabulary; numerical content still comes here.
class WorkspaceAnswer {
  WorkspaceAnswer({
    required this.id,
    required this.request,
    required this.kind,
    required this.game,
    required this.question,
    required this.conclusion,
    required this.source,
    this.analysis,
    this.quote,
    this.player,
    this.attack,
    this.matchup,
    this.playerEvidence,
    this.showRequested = false,
    this.researchBuild,
    this.conversation = 1,
    this.revisionOf,
    this.regeneratedFrom,
    this.viewPath,
    this.researchQuery,
    this.researchCount,
    this.researchDenominator,
    this.cards = const [],
    this.followUps = const [],
    this.steps = const [],
    this.sources = const [],
    this.guardrail,
    this.desk = false,
    this.wire,
  });

  /// The Desk's work behind this answer (assistant-ui's tool timeline), the
  /// sources it read (numbered as it cites them), and, when it would not
  /// answer, why and what it can answer instead.
  final List<ToolStep> steps;
  final List<SourceRef> sources;
  final DeskGuardrail? guardrail;

  /// The Desk wrote this answer (markdown); a saved answer is plain words.
  final bool desk;

  /// The question as it went to the Desk, mentions as tokens
  /// (`@[label](kind:id)`); [request] is how the reader wrote it.
  final String? wire;
  final MarketQuery? researchQuery;
  final int? researchCount, researchDenominator;
  final ResearchBuild? researchBuild;
  final int id;

  /// What the Desk drew beside its words (generative-UI trees, one per tool
  /// result) and the questions it offered next. Empty for a saved answer.
  final List<UiTree> cards;
  final List<String> followUps;

  /// Where this turn's reference manifest lives in the StateBlock virtual
  /// backend, when an owner has registered one. It is a path to references,
  /// never a body, and only an owner may supply it.
  final String? viewPath;

  /// The conversation this turn belongs to; a new conversation starts a
  /// fresh scope without destroying earlier turns.
  final int conversation;

  /// The turn whose question this one edits, and the turn whose pinned
  /// scope this one narrates again. Both keep the original intact.
  final int? revisionOf, regeneratedFrom;
  final String request, conclusion, source;
  final AnswerKind kind;

  /// The game the turn was answered for (see [AnalystContext.game]).
  final GameIdentity game;

  /// The complete saved forecast the turn read, when the game had one.
  ExplorerBundle? get bundle => savedForecastOf(game);
  final ExplorerQuestion question;
  final HomeAnalysis? analysis;
  final ExplorerPrice? quote;
  final WorkspacePlayer? player;
  final bool showRequested;
  final AttackEvidence? attack;
  final MatchupEvidence? matchup;
  final PlayerEvidence? playerEvidence;
  String get _baseResultId =>
      (researchBuild == null
          ? null
          : 'build:${researchBuild!.id}:${researchBuild!.revision}') ??
      playerEvidence?.resultKey ??
      analysis?.id ??
      '${kind.name}:${game.snapshotKey}:${question.name}';

  String get resultId => researchQuery == null
      ? _baseResultId
      : '$_baseResultId:among:${sha256.convert(utf8.encode(researchQuery!.contentKey)).toString().substring(0, 16)}';

  /// The scope this turn was answered in, pinned at the time: game and
  /// saved forecast, the question, and any player, build, matchup or attack
  /// context. Changing the page later never rewrites it.
  String get scopeLabel => [
    '${game.awayCode} at ${game.homeCode} · Saved ${game.dateLabel}',
    if (researchQuery != null)
      researchQuery!.label
    else if (question != ExplorerQuestion.all)
      questionLabelOf(question),
    if (player != null) 'Player: ${player!.name}',
    if (researchBuild != null)
      'Build: ${researchBuild!.name} · r${researchBuild!.revision}',
    if (matchup != null) 'Matchup signature',
    if (attack != null) 'Attack: ${attack!.team.name}',
  ].join(' · ');

  /// The answer as plain text, for copying: the question, the conclusion
  /// and where it came from. Result data export is a separate action.
  String get plainText =>
      'Q: $request\n\n$conclusion\n\n$source · $scopeLabel\nResult: $resultId';
}

/// Why the Desk would not take a question, and what it can answer instead.
typedef DeskGuardrail = ({
  String title,
  String explanation,
  String? policy,
  List<String> alternatives,
});

/// A short name for an explorer question, for pinned scopes and chips.
String questionLabelOf(ExplorerQuestion q) => switch (q.name) {
  'all' => 'All paths',
  _ =>
    q.name
        .replaceAllMapped(RegExp(r'([A-Z])'), (m) => ' ${m[1]!.toLowerCase()}')
        .replaceFirstMapped(RegExp(r'^[a-z]'), (m) => m[0]!.toUpperCase()),
};

class WorkspaceAnalyst extends ChangeNotifier {
  WorkspaceAnalyst(
    this.explorer, {
    HomepageRepository? repository,
    AnswerResolver? resolver,
    this.views,
    ChatRepository? chat,
    bool configureChat = true,
    DeskDevice? device,
    DeskApi? api,
    this._readings,
  }) : device = device ?? DeskDevice(),
       api = api ?? (configureChat ? DeskApi.fromConfig() : null),
       repository =
           repository ?? HomepageRepository(assets: explorer.repository.assets),
       resolver = resolver ?? resolveSavedQuestion,
       chat = chat ?? (configureChat ? ChatRepository.fromConfig() : null) {
    explorer.addListener(sync);
    sync();
    // The Ask pill wears the inbox's unread count (owner 2026-10-01): read
    // from the start, slowly while the chat is closed.
    if (inbox case final box?) {
      box.addListener(_badge);
      box.watch(false);
    }
  }

  void _badge() => AskBadge.count.value = inbox?.unreadCount ?? 0;
  final ExplorerController explorer;
  final HomepageRepository repository;
  final AnswerResolver resolver;

  /// The Desk, when a chat gateway is configured (`QUANTLAY_CHAT_URL`) and
  /// answers its health check: every question then goes to the model, which
  /// reads the published worlds through its tools. Without one, questions
  /// resolve to the saved answers as before.
  final ChatRepository? chat;

  /// The Desk's words as they stream, for the turn in flight.
  final modelDraft = ValueNotifier<String>('');

  /// What the chat keeps on this device: the notes the Desk remembers, the
  /// inbox's read marks and the last 30 conversations.
  final DeskDevice device;

  /// The inbox and the reader's tasks; null without a gateway.
  final DeskApi? api;

  /// The work the Desk has done on the turn in flight.
  final liveSteps = ValueNotifier<List<ToolStep>>(const []);

  /// The image going with the next question (the gateway takes one).
  final attachment = ValueNotifier<ChatAttachment?>(null);

  /// The background inbox. Its work (research, the reader's tasks) ran on
  /// the typed Desk; the free-flowing Desk on the harness has none yet
  /// (owner 2026-10-08), so there is no inbox until it returns there.
  final DeskInbox? inbox = null;

  /// The page's readings, for saving a tracked line as a pick; the bundle's when none is given (tests, previews).
  final GameReadingRepository? _readings;
  late final GameReadingRepository readings =
      _readings ?? GameReadingRepository(assets: explorer.repository.assets);

  /// What the composer's @ finds.
  late final mentions = DeskMentions(
    assets: explorer.repository.assets,
    readings: readings,
    gameOnPage: () => explorer.cardIdentity?.member.gameId,
  );

  /// Sets up a task the Desk proposed (a `TaskProposal` part's Accept).
  Future<TaskOutcome> createTask(Map<String, Object?> props) async {
    final desk = api, c = chat;
    if (desk == null || c == null) {
      return const TaskRefused('Tasks need the Desk to be connected.');
    }
    Map<String, Object?> map(Object? v) =>
        v is Map ? Map<String, Object?>.from(v) : const {};
    return desk.createTask(
      c.ownerRef,
      title: '${props['title'] ?? props['instruction'] ?? ''}',
      instruction: '${props['instruction'] ?? ''}',
      trigger: map(props['trigger']),
      scope: map(props['scope']),
    );
  }

  /// What the Desk is doing while no words are on the screen (assistant-ui's
  /// thinking indicator, owner 2026-09-30): "Thinking" while it reasons, the
  /// tool it runs, and when the turn started; null once words stream.
  final thinking = ValueNotifier<({String label, DateTime since})?>(null);

  /// A tool call in the reader's words, for the thinking indicator and the
  /// tool timeline.
  static String toolLabel(String name) => switch (name) {
    'game_reading' => 'Reading the game',
    'explain_matchup' => 'Taking the matchup apart',
    'matchup_evidence' => 'Reading the defenses',
    'reading_detail' => 'Looking closer',
    'population_query' => 'Counting the sims',
    'population_threshold' => 'Reading the lines',
    'population_heatmap' => 'Mapping the sims',
    'web_search' => 'Searching the news',
    'web_fetch' => 'Reading an article',
    'track_line' => 'Drafting a tracker',
    'create_task' => 'Drafting a task',
    'reader_memory' => 'Noting that',
    'history_similar' => 'Finding earlier games',
    'sim_run' || 'sim_compare' => 'Running the what-if',
    'present' => 'Laying it out',
    _ => 'Working',
  };

  /// The questions the Desk offered after its last answer, insert-only.
  List<String> followUps = const [];
  StreamSubscription<ChatEvent>? _turn;

  /// The StateBlock virtual backend, when an application has an accepted
  /// transport for it. Durable conversation records belong to the native
  /// owner and are reached through it by reference; that boundary admits
  /// metadata and reference manifests only — never bodies, and never writes.
  /// Display history stays here, in the UI store, as the adapter requires.
  final StateBlockViewRouter? views;

  /// Whether a turn's durable record can be looked up at all.
  bool get viewsAdmitted => views?.admitted ?? false;

  /// What this build can honestly say about retention.
  String get retentionStatus => viewsAdmitted
      ? 'Durable records belong to the owner and are reached by reference through the StateBlock virtual backend.'
      : 'This conversation is held for this visit only. The StateBlock virtual backend has no accepted transport in this build, so nothing is written and nothing is read back.';

  /// The reference manifest for a turn the owner has registered. Reading one
  /// asks the owner, which reauthorizes the scope; a refusal comes back as
  /// its reason code and never as an invented result.
  Future<ReferenceManifest?> manifestFor(WorkspaceAnswer answer) async {
    final router = views, path = answer.viewPath;
    if (router == null || path == null || !router.admitted) return null;
    return router.read(path);
  }

  /// The composer's words: mentions stand in it as chips.
  final draft = MentionComposerController();
  WorkspaceFacts? facts;
  ResearchBuild? selectedBuild;
  void selectBuild(ResearchBuild build) {
    selectedBuild = build;
    selectedPlayer = null;
    selectedPlayerEvidence = null;
    selectedAttack = null;
    selectedMatchup = null;
    if (draft.text.trim().isEmpty) draft.text = 'Explain this build';
    notifyListeners();
  }

  WorkspacePlayer? selectedPlayer;
  AttackEvidence? selectedAttack;
  MatchupEvidence? selectedMatchup;
  PlayerEvidence? selectedPlayerEvidence;
  WorkspaceAnswer? answer;
  final history = <WorkspaceAnswer>[], pinned = <WorkspaceAnswer>[];
  bool loading = false, stopped = false, disposed = false;

  /// The free questions are used: the Season Pass makes them unlimited (the
  /// session server's PAYWALL answer). The panel offers the pass.
  bool paywalled = false;
  String? error, lastRequest;

  /// The conversation the transcript shows. Earlier conversations stay in
  /// [history] and can be recalled; nothing is destroyed by starting anew.
  int conversation = 1;

  /// The turn whose question is being edited, while it is.
  WorkspaceAnswer? editing;

  /// The turns of the current conversation that belong to the current game.
  List<WorkspaceAnswer> get thread => [
    for (final a in history)
      if (a.conversation == conversation && canApply(a)) a,
  ];

  /// Start a fresh conversation. The draft is kept: the person may have
  /// begun writing the question that belongs in it.
  void newConversation() {
    if (thread.isEmpty && answer == null && !loading) return;
    _ticket++;
    conversation++;
    answer = null;
    editing = null;
    loading = false;
    stopped = false;
    error = null;
    notifyListeners();
  }

  /// Open an explicit edit of an earlier question. Submitting creates a new
  /// turn that names the original; the original and its result stay.
  void edit(WorkspaceAnswer a) {
    editing = a;
    draft.value = TextEditingValue(
      text: a.request,
      selection: TextSelection.collapsed(offset: a.request.length),
    );
    notifyListeners();
  }

  void cancelEdit() {
    if (editing == null) return;
    if (draft.text.trim() == editing!.request.trim()) draft.clear();
    editing = null;
    notifyListeners();
  }

  /// Put a suggestion into the draft without losing what is there: an
  /// empty draft takes it, a draft that already holds it is left alone, and
  /// anything else has it added on its own line. The caret ends after it.
  void insertSuggestion(String prompt) {
    final current = draft.text;
    if (current.contains(prompt)) return;
    final next = current.trim().isEmpty
        ? prompt
        : '${current.trimRight()}\n$prompt';
    draft.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
  }

  /// Narrate a turn's pinned scope again: a new turn from the same request
  /// and the same context, never the page's current selection, and never a
  /// rerun of anything the original executed.
  Future<void> regenerate(WorkspaceAnswer a) async {
    if (!canApply(a) || loading) return;
    await _ask(
      a.request,
      AnalystContext(
        a.game,
        a.question,
        a.player,
        attack: a.attack,
        matchup: a.matchup,
        playerEvidence: a.playerEvidence,
        researchBuild: a.researchBuild,
        researchQuery: a.researchQuery,
        researchCount: a.researchCount,
        researchDenominator: a.researchDenominator,
      ),
      a.quote,
      regeneratedFrom: a.id,
      consumeDraft: false,
      wire: a.wire,
    );
  }

  String? _snapshot;
  int _ticket = 0, _answerId = 0;
  bool _factsLoading = false;
  Future<WorkspaceFacts?>? _facts;

  /// The game whose facts call has come back, and whether it threw. Until
  /// the call for the game on the page comes back, facts that are null are
  /// on their way; a call that threw is failed, not an absence.
  String? _factsAnswered;
  bool _factsFailed = false;
  bool get factsLoading => facts == null && _factsAnswered != _snapshot;
  bool get factsFailed =>
      facts == null && _factsAnswered == _snapshot && _factsFailed;
  void sync() {
    final key = explorer.cardIdentity?.snapshotKey;
    if (key != _snapshot) {
      _snapshot = key;
      _ticket++;
      loading = false;
      stopped = false;
      answer = null;
      selectedPlayer = null;
      selectedPlayerEvidence = null;
      selectedAttack = null;
      selectedMatchup = null;
      facts = null;
      _factsAnswered = null;
      error = null;
      draft.clear();
      refreshFacts();
    }
    if (!disposed) notifyListeners();
  }

  Future<void> refreshFacts() async {
    final b = explorer.cardIdentity;
    if (disposed || b == null) return;
    final key = b.snapshotKey;
    // One request for this snapshot; a different selected game can proceed
    // while the old request finishes, and cannot receive its result.
    if (_factsLoading && _factsSnapshot == key) return;
    _factsSnapshot = key;
    _factsLoading = true;
    final work = WorkspaceFacts.load(repository, b);
    _facts = work;
    try {
      final value = await work;
      if (!disposed && _snapshot == key && identical(_facts, work)) {
        facts = value;
        _factsAnswered = key;
        _factsFailed = false;
        notifyListeners();
      }
    } catch (_) {
      if (!disposed && _snapshot == key && identical(_facts, work)) {
        facts = null;
        _factsAnswered = key;
        _factsFailed = true;
        notifyListeners();
      }
    } finally {
      if (identical(_facts, work)) _factsLoading = false;
    }
  }
  String? _factsSnapshot;

  bool selectPlayerEvidence(PlayerEvidence evidence) {
    if (evidence.snapshotKey != explorer.bundle?.snapshotKey ||
        evidence.facts.sourceDigest != facts?.sourceDigest) {
      return false;
    }
    if (![...?facts?.home.players, ...?facts?.away.players].any(
          (p) =>
              p.id == evidence.player.id &&
              p.teamCode == evidence.player.teamCode,
        ) &&
        evidence.result?.population.identities[evidence.player.id]?['team'] !=
            evidence.player.teamCode) {
      return false;
    }
    _ticket++;
    loading = false;
    selectedPlayer = evidence.player;
    selectedPlayerEvidence = evidence;
    selectedAttack = null;
    selectedMatchup = null;
    if (draft.text.trim().isEmpty) draft.text = 'Explain this player';
    notifyListeners();
    return true;
  }

  void selectPlayer(WorkspacePlayer player) {
    if (!(facts?.home.players.any((p) => p.id == player.id) ?? false) &&
        !(facts?.away.players.any((p) => p.id == player.id) ?? false)) {
      return;
    }
    selectedMatchup = null;
    selectedPlayerEvidence = null;
    selectedPlayer = player;
    selectedAttack = null;
    if (draft.text.trim().isEmpty) draft.text = 'Explain this player';
    notifyListeners();
  }

  bool selectAttack(AttackEvidence evidence) {
    final f = facts;
    if (f == null ||
        evidence.snapshotKey != explorer.bundle?.snapshotKey ||
        evidence.facts.sourceDigest != f.sourceDigest ||
        evidence.facts.passingSource['sha256'] != f.passingSource['sha256']) {
      return false;
    }
    final team = [
      f.home,
      f.away,
    ].where((t) => t.code == evidence.team.code).firstOrNull;
    if (team == null) return false;
    selectedMatchup = null;
    selectedAttack = AttackEvidence(
      facts: f,
      team: team,
      chapter: evidence.chapter,
      selection: evidence.selection,
      tone: evidence.tone,
    );
    selectedPlayer = null;
    selectedPlayerEvidence = null;
    if (draft.text.trim().isEmpty) draft.text = 'Explain this attack';
    notifyListeners();
    return true;
  }

  bool selectMatchup(MatchupEvidence evidence) {
    if (evidence.signature.sample ||
        evidence.snapshotKey != explorer.bundle?.snapshotKey) {
      return false;
    }
    selectedMatchup = evidence;
    selectedAttack = null;
    selectedPlayer = null;
    selectedPlayerEvidence = null;
    if (draft.text.trim().isEmpty) {
      draft.text = 'Explain this matchup signature';
    }
    notifyListeners();
    return true;
  }

  void stop() {
    _ticket++;
    _turn?.cancel();
    _turn = null;
    modelDraft.value = '';
    thinking.value = null;
    loading = false;
    stopped = true;
    notifyListeners();
  }

  void retry() {
    if (lastRequest != null) submit(lastRequest!);
  }

  /// The game the chat is about: its card's identity, a complete saved forecast or the backend's reading of it.
  GameIdentity? get game => explorer.cardIdentity;

  /// Whether a question can go now. The Desk answers any game on the page (owner 2026-10-15: chat works on the
  /// backend's games, which have no saved population); without the Desk only a complete saved forecast answers.
  bool get canAsk => explorer.bundle != null || (chat != null && game != null);

  Future<void> submit(String request) async {
    final b = game, saved = explorer.bundle;
    if (b == null || !canAsk || request.trim().isEmpty || loading) return;
    // The words as the Desk reads them: each mention as its token.
    final wire = draft.text.trim() == request.trim()
        ? draft.plainTextWithTokens().trim()
        : request.trim();
    final followup =
        request.toLowerCase().contains('that compare') &&
        answer?.game.snapshotKey == b.snapshotKey;
    final question = followup ? answer!.question : explorer.question;
    final context = AnalystContext(
      b,
      question,
      selectedPlayer,
      attack: selectedAttack,
      matchup: selectedMatchup,
      playerEvidence: selectedPlayerEvidence,
      researchBuild: selectedBuild,
      researchQuery: followup ? answer!.researchQuery : explorer.researchQuery,
      researchCount: followup ? answer!.researchCount : explorer.fullCount,
      researchDenominator: followup
          ? answer!.researchDenominator
          : explorer.market.hasApplied
          ? explorer.market.result!.denominator
          : saved?.populationCount,
    );
    // The reader's example first, then the book's price as the curve reads
    // it, pinned to the turn: a saved forecast's curve only.
    final quote = question == ExplorerQuestion.all || saved == null
        ? null
        : explorer.priceFor(question) ?? bookPrice(explorer, question);
    final revisionOf = editing?.id;
    editing = null;
    await _ask(request, context, quote, revisionOf: revisionOf, wire: wire);
  }

  Future<void> _ask(
    String request,
    AnalystContext context,
    ExplorerPrice? quote, {
    int? revisionOf,
    int? regeneratedFrom,
    bool consumeDraft = true,
    String? wire,
  }) async {
    final ticket = ++_ticket;
    lastRequest = request.trim();
    // Consume only the submitted draft. A reply may arrive after the user has
    // closed chat or started writing their next question.
    if (consumeDraft && draft.text.trim() == request.trim()) draft.clear();
    loading = true;
    stopped = false;
    error = null;
    notifyListeners();
    final desk = chat;
    if (desk != null && await desk.available) {
      if (disposed || ticket != _ticket) return;
      await _askModel(
        desk,
        request,
        context,
        ticket,
        revisionOf: revisionOf,
        regeneratedFrom: regeneratedFrom,
        wire: wire,
      );
      return;
    }
    // Without the Desk, only a complete saved forecast answers.
    final b = context.bundle;
    if (b == null) {
      if (disposed || ticket != _ticket) return;
      loading = false;
      error = 'The Desk could not be reached. Try again in a moment.';
      notifyListeners();
      return;
    }
    try {
      final selected = await resolver(request, context);
      final f = await _facts?.catchError((Object _) => null);
      if (disposed ||
          ticket != _ticket ||
          explorer.bundle?.snapshotKey != b.snapshotKey) {
        return;
      }
      final value = materialize(
        selected,
        request,
        context,
        f,
        quote,
        revisionOf: revisionOf,
        regeneratedFrom: regeneratedFrom,
      );
      answer = value;
      history.add(value);
      _keepConversation(b);
      loading = false;
      // A fresh request that asked to be shown moves the page; narrating a
      // pinned scope again does not touch the page at all.
      if (value.showRequested &&
          value.kind == AnswerKind.outcome &&
          regeneratedFrom == null) {
        explorer.choose(value.question, userInitiated: true);
      }
      notifyListeners();
    } catch (_) {
      if (!disposed && ticket == _ticket) {
        loading = false;
        error = 'This answer could not be loaded. Your last result is still available.';
        notifyListeners();
      }
    }
  }

  /// What the page shows, for the Desk: the game, the forecast it was saved
  /// from, the question and any context the person brought.
  String scopeLine(AnalystContext context) {
    final b = context.game;
    return [
      '${b.awayCode} at ${b.homeCode}, saved ${b.dateLabel} ${b.timeLabel}',
      if (context.question != ExplorerQuestion.all)
        'question ${questionLabelOf(context.question)}',
      if (context.player != null) 'player ${context.player!.name}',
      if (context.researchBuild != null)
        'build ${context.researchBuild!.name}',
      if (context.researchQuery != null) context.researchQuery!.label,
    ].join('; ');
  }

  /// One turn with the Desk: the words stream into [modelDraft], the work
  /// into [liveSteps], and the finished answer joins the thread as a
  /// finding. The Desk is the harness's `quantlay-desk` in free-flowing
  /// chat (owner 2026-10-08, "remove whatever typed responses that are on
  /// the desk now … the chat will use free flowing chat"): its words are
  /// the answer; no cards, receipts or guardrail notices until typed
  /// answers return through the harness. The reader's notes and image go
  /// with it.
  Future<void> _askModel(
    ChatRepository desk,
    String request,
    AnalystContext context,
    int ticket, {
    int? revisionOf,
    int? regeneratedFrom,
    String? wire,
  }) async {
    final b = context.game;
    final words = StringBuffer();
    final steps = <ToolStep>[];
    var chips = const <String>[];
    String? failure;
    modelDraft.value = '';
    liveSteps.value = const [];
    paywalled = false;
    final started = DateTime.now();
    thinking.value = (label: 'Thinking', since: started);
    // The image goes with this question only.
    final image = attachment.value;
    attachment.value = null;
    await _turn?.cancel();
    final finished = Completer<void>();
    void finish() {
      if (!finished.isCompleted) finished.complete();
    }

    void settle(String id, bool failed) {
      final i = steps.indexWhere((s) => s.id == id);
      if (i < 0) return;
      final s = steps[i];
      steps[i] = (
        id: s.id,
        label: s.label,
        status: failed ? ToolStepStatus.error : ToolStepStatus.done,
        startedAt: s.startedAt,
        endedAt: DateTime.now(),
      );
      liveSteps.value = List.unmodifiable(steps);
    }

    _turn = desk
        .ask(
          text: wire ?? request,
          gameId: b.member.gameId,
          scope: scopeLine(context),
          imageDataUri: image?.dataUri,
          notes: device.notes.isEmpty ? null : device.notes,
        )
        .listen(
          (event) {
            if (disposed || ticket != _ticket) return;
            switch (event) {
              case ChatText(:final delta):
                words.write(delta);
                modelDraft.value = words.toString();
                if (words.isNotEmpty) thinking.value = null;
              case ChatToolCall(:final id, :final name, :final label):
                // The team's own words for the step when the gateway sends
                // them, as the thinking line already shows; the tool's
                // label without.
                final said = label ?? toolLabel(name);
                thinking.value = (label: said, since: started);
                steps.add((
                  id: id,
                  label: said,
                  status: ToolStepStatus.running,
                  startedAt: DateTime.now(),
                  endedAt: null,
                ));
                liveSteps.value = List.unmodifiable(steps);
              case ChatOther(type: 'status', :final json):
                if (words.isEmpty) {
                  thinking.value = (
                    label: '${json['label'] ?? 'Thinking'}',
                    since: started,
                  );
                }
              // Words the Desk wrote before a tool call leave the screen.
              case ChatOther(type: 'retract'):
                words.clear();
                modelDraft.value = '';
                thinking.value = (label: 'Thinking', since: started);
              case ChatToolResult(:final id):
                settle(id, event.isError);
              case ChatDone(:final text, followUps: final offered):
                if (text.isNotEmpty) {
                  words
                    ..clear()
                    ..write(text);
                }
                chips = offered;
              case ChatError(refusal: 'PAYWALL'):
                paywalled = true;
                words.clear();
                failure =
                    'That’s your free questions for now. The Season Pass makes Ask the Desk unlimited.';
              case ChatError(:final message, :final text):
                failure = message;
                // Only the gateway's own clean text survives an error; the
                // words streamed before it were not the answer.
                words.clear();
                if (text != null && text.isNotEmpty) words.write(text);
              case ChatInterrupt():
                failure =
                    'The Desk paused for a decision this build cannot take yet.';
              case ChatThread() || ChatUi() || ChatGuardrail() || ChatOther():
                break;
            }
          },
          onError: (Object _) {
            failure ??= 'The Desk could not be reached.';
            finish();
          },
          onDone: finish,
          cancelOnError: true,
        );
    await finished.future;
    if (disposed || ticket != _ticket) return;
    modelDraft.value = '';
    thinking.value = null;
    liveSteps.value = const [];
    // The background inbox moves after an answer.
    inbox?.afterAnswer();
    if (game?.snapshotKey != b.snapshotKey) return;
    final text = words.toString().trim();
    if (text.isEmpty) {
      loading = false;
      error = failure ?? 'The Desk gave no answer. Your last result is still available.';
      notifyListeners();
      return;
    }
    // A step the stream left running ended with the turn.
    for (final s in [...steps]) {
      if (s.status == ToolStepStatus.running) settle(s.id, false);
    }
    final value = WorkspaceAnswer(
      id: ++_answerId,
      request: request,
      wire: wire,
      kind: AnswerKind.finding,
      game: b,
      question: context.question,
      conclusion: text,
      source: 'The Desk',
      player: context.player,
      attack: context.attack,
      matchup: context.matchup,
      playerEvidence: context.playerEvidence,
      researchBuild: context.researchBuild,
      researchQuery: context.researchQuery,
      researchCount: context.researchCount,
      researchDenominator: context.researchDenominator,
      conversation: conversation,
      revisionOf: revisionOf,
      regeneratedFrom: regeneratedFrom,
      followUps: chips,
      steps: List.unmodifiable(steps),
      desk: true,
    );
    answer = value;
    history.add(value);
    followUps = chips;
    loading = false;
    error = failure;
    _keepConversation(b);
    notifyListeners();
  }

  /// Which kept conversation each conversation on each game is.
  final _chatIds = <String, String>{};

  /// Keeps the conversation this game's turns belong to on the device (the
  /// owner's rule: chat history stays on the device; the last 30 are kept).
  void _keepConversation(GameIdentity b) {
    final gameId = b.member.gameId;
    final turns = [
      for (final a in history)
        if (a.conversation == conversation && a.game.member.gameId == gameId)
          (
            question: a.request,
            answer: a.guardrail != null && a.conclusion.isEmpty
                ? a.guardrail!.explanation
                : a.conclusion,
          ),
    ];
    if (turns.isEmpty) return;
    final id = _chatIds.putIfAbsent(
      '$conversation|$gameId',
      () => '$gameId:${DateTime.now().millisecondsSinceEpoch}',
    );
    device.keep(
      SavedChat(
        id: id,
        gameId: gameId,
        gameLabel: '${b.awayCode} at ${b.homeCode}',
        title: turns.first.question,
        updatedAt: DateTime.now(),
        turns: turns,
        digest: b.member.digest,
        threadId: chat?.threadFor(gameId),
      ),
    );
  }

  /// Opens a conversation kept on this device: its game comes to the page,
  /// its turns become the thread and the Desk's next answer continues it.
  Future<bool> restoreConversation(SavedChat saved) async {
    if (game?.member.gameId != saved.gameId) {
      try {
        await explorer.load(saved.gameId);
      } catch (_) {
        return false;
      }
    }
    final b = game;
    if (disposed || b == null || b.member.gameId != saved.gameId) return false;
    _ticket++;
    conversation++;
    loading = false;
    stopped = false;
    error = null;
    editing = null;
    WorkspaceAnswer? last;
    for (final t in saved.turns) {
      last = WorkspaceAnswer(
        id: ++_answerId,
        request: t.question,
        kind: AnswerKind.finding,
        game: b,
        question: ExplorerQuestion.all,
        conclusion: t.answer,
        source: 'The Desk · kept on this device',
        conversation: conversation,
        desk: true,
      );
      history.add(last);
    }
    answer = last;
    _chatIds['$conversation|${saved.gameId}'] = saved.id;
    if (saved.threadId case final thread?) chat?.adopt(saved.gameId, thread);
    notifyListeners();
    return true;
  }

  WorkspaceAnswer materialize(
    AnswerSelection s,
    String request,
    AnalystContext context,
    WorkspaceFacts? f,
    ExplorerPrice? quote, {
    int? revisionOf,
    int? regeneratedFrom,
  }) {
    final b =
        context.bundle ??
        (throw const FormatException('A saved answer needs a complete saved forecast.'));
    if (f != null && f.bundle.snapshotKey != b.snapshotKey) {
      throw const FormatException('Answer context mismatch.');
    }
    var q = context.question;
    HomeAnalysis? analysis;
    var kind = s.kind;
    String conclusion,
        source = 'Quantlay · saved ${b.dateLabel} · ${b.timeLabel}';
    switch (s.kind) {
      case AnswerKind.outcome:
        q =
            ExplorerQuestion.values
                .where(
                  (v) =>
                      s.resultRef == 'outcome:${v.name}' &&
                      v != ExplorerQuestion.all &&
                      b.asks(v),
                )
                .firstOrNull ??
            (throw const FormatException('Unknown result.'));
        final count = b.countFor(q);
        conclusion =
            '${grouped(count)} of ${grouped(b.populationCount)} simulated games match ${b.questionLabel(q)} — ${(count / b.populationCount * 100).toStringAsFixed(1)}%.';
        analysis = HomeAnalysis(
          id: 'outcome:${b.snapshotKey}:${q.name}',
          kind: AnalysisKind.question,
          bundle: b,
          category: 'Simulated probability',
          title: b.questionLabel(q),
          excerpt: conclusion,
          source: source,
          detail:
              'Exact complete retained population; ${b.paths.length} paths are a visual sample. Includes overtime. Selecting the outcome filters saved games without changing the forecast.',
          action: 'Show on main chart',
          question: q,
          metric: b.metricFor(q),
        );
      case AnswerKind.team:
        if (!{'team:home', 'team:away', 'attack'}.contains(s.resultRef)) {
          throw const FormatException('Unknown team result.');
        }
        if (s.resultRef == 'attack') {
          if (context.attack == null ||
              context.attack!.snapshotKey != b.snapshotKey) {
            throw const FormatException('Attack context mismatch.');
          }
          analysis = context.attack!.analysis;
        } else {
          analysis = f?.attack(s.resultRef == 'team:home' ? f.home : f.away);
        }
        conclusion =
            analysis?.excerpt ??
            'The observed team sample is unavailable for this saved game.';
        source = analysis?.source ?? source;
      case AnswerKind.player:
        if (s.resultRef != 'player') {
          throw const FormatException('Unknown player result.');
        }
        final player = context.player ?? f?.home.players.firstOrNull;
        analysis = (player != null && f != null) ? f.player(player) : null;
        conclusion =
            context.playerEvidence?.summary ??
            (analysis == null
                ? 'No verified player workload is available.'
                : '${analysis.excerpt} This describes workload, not how much the player caused the forecast.');
        source = analysis?.source ?? source;
      case AnswerKind.market:
        if (s.resultRef != 'market') {
          throw const FormatException('Unknown market result.');
        }
        if (q == ExplorerQuestion.all || !b.asks(q)) {
          conclusion = 'Choose a Win, Spread or Total outcome to compare the same event.';
        } else {
          final p = b.countFor(q) / b.populationCount;
          if (quote != null && !quote.matches(b, q)) {
            throw const FormatException('Quote context mismatch.');
          }
          // Without a price the answer says nothing about one: the curve's
          // overlay words why.
          conclusion = quote == null
              ? 'Quantlay estimates ${(p * 100).toStringAsFixed(1)}% for ${b.questionLabel(q)}.'
              : '${quote.hypothetical ? 'The hypothetical price' : 'The price'} implies ${(quote.impliedChance * 100).toStringAsFixed(1)}%; Quantlay estimates ${(p * 100).toStringAsFixed(1)}% for the same outcome.';
          source = quote == null
              ? source
              : '$source · ${quote.hypothetical ? 'Hypothetical example' : '${quote.source} · ${quote.quotedAt!.toIso8601String()}'} · before margin adjustment';
        }
      case AnswerKind.finding:
        if (s.resultRef == 'research-build' && context.researchBuild != null) {
          final build = context.researchBuild!,
              evaluation = build.savedEvaluation;
          final current =
              evaluation != null && evaluation['revision'] == build.revision;
          conclusion =
              '${build.name} · revision ${build.revision}. '
              '${build.outcomes.isEmpty ? 'No outcomes yet.' : 'All together: ${build.outcomes.map((c) => c.definition.label).join(' and ')}.'} '
              '${build.given.isEmpty ? '' : 'Given: ${build.given.map((c) => c.definition.label).join(' and ')}. '}'
              '${!current
                  ? 'Evaluate this revision in Builds for a result.'
                  : evaluation['chance'] is num
                  ? '${((evaluation['chance'] as num) * 100).toStringAsFixed(1)}% of eligible retained worlds match (${evaluation['count']} of ${evaluation['denominator']}).'
                  : evaluation['reason'] ?? 'Chance is unavailable on this basis.'}';
          source =
              'Saved build ${build.id} · revision ${build.revision} · same-world intersection, not a product of marginal chances';
          break;
        }
        if (s.resultRef == 'matchup') {
          final e = context.matchup;
          if (e == null || e.snapshotKey != b.snapshotKey) {
            throw const FormatException('Matchup context mismatch.');
          }
          conclusion = '${e.headline}. ${e.summary} ${e.signature.claimLimit}';
          source =
              'Saved matchup inputs · ${e.direction.label} · ${b.dateLabel}';
          break;
        }
        if (s.resultRef != 'brief') {
          throw const FormatException('Unknown finding.');
        }
        final mass = b.distributions[ExplorerMetric.total]!;
        conclusion =
            'The middle 80% of saved combined scores runs from ${populationPercentile(mass, .1)} to ${populationPercentile(mass, .9)} points. Inspect the paths to see how those outcomes unfold.';
        analysis = HomeAnalysis.basics(b).last;
      case AnswerKind.unavailable:
        if (s.resultRef != 'unsupported') {
          throw const FormatException('Unknown capability.');
        }
        conclusion = 'This saved world can answer outcome and historical workload questions. A changed wind, lineup or conditional forecast needs a supported analysis that is not connected here.';
    }
    if ((kind == AnswerKind.team || kind == AnswerKind.player) &&
        analysis == null) {
      kind = AnswerKind.unavailable;
    }
    if (context.researchQuery != null &&
        context.researchQuery!.snapshotKey != b.snapshotKey) {
      throw const FormatException('Research context mismatch.');
    }
    if (s.kind == AnswerKind.finding &&
        s.resultRef == 'brief' &&
        context.researchQuery != null &&
        context.researchCount != null &&
        context.researchDenominator != null) {
      conclusion =
          'Current question: ${context.researchQuery!.label}. '
          '${grouped(context.researchCount!)} of ${grouped(context.researchDenominator!)} '
          'eligible saved games match. $conclusion';
    }
    return WorkspaceAnswer(
      id: ++_answerId,
      request: request,
      researchQuery: context.researchQuery,
      researchCount: context.researchCount,
      researchDenominator: context.researchDenominator,
      researchBuild: s.resultRef == 'research-build'
          ? context.researchBuild
          : null,
      kind: kind,
      game: b,
      question: q,
      conclusion: conclusion,
      source: source,
      analysis: analysis,
      quote: quote,
      player: context.player,
      playerEvidence: context.playerEvidence,
      attack: s.resultRef == 'attack' ? context.attack : null,
      matchup: s.resultRef == 'matchup' ? context.matchup : null,
      showRequested: s.show,
      conversation: conversation,
      revisionOf: revisionOf,
      regeneratedFrom: regeneratedFrom,
    );
  }

  void pin(WorkspaceAnswer value) {
    if (pinned.any((a) => a.id == value.id)) {
      pinned.removeWhere((a) => a.id == value.id);
    } else {
      pinned.add(value);
    }
    notifyListeners();
  }

  void recall(WorkspaceAnswer value) {
    answer = value;
    if (canApply(value)) {
      selectedPlayerEvidence = value.playerEvidence;
      selectedPlayer = value.player;
      selectedAttack = value.attack;
      selectedMatchup = value.matchup;
    }
    notifyListeners();
  }

  bool canApply(WorkspaceAnswer value) =>
      game?.snapshotKey == value.game.snapshotKey;
  void show(WorkspaceAnswer value) {
    if (canApply(value) && value.kind == AnswerKind.outcome) {
      explorer.choose(value.question, userInitiated: true);
    }
  }

  @override
  void dispose() {
    _turn?.cancel();
    modelDraft.dispose();
    thinking.dispose();
    liveSteps.dispose();
    attachment.dispose();
    inbox?.removeListener(_badge);
    inbox?.dispose();
    disposed = true;
    _ticket++;
    explorer.removeListener(sync);
    draft.dispose();
    super.dispose();
  }
}
