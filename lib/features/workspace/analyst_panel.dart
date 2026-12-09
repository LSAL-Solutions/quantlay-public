import 'dart:math' as math;

import '../picks/picks_tracker.dart';
import 'workspace_data.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/conversation_composer.dart';
import '../chat/thinking_indicator.dart';
import '../chat/message_actions.dart';
import '../chat/desk_cards.dart';
import '../chat/image_pick.dart';
import '../chat/elements/attachment.dart';
import '../chat/elements/chat_markdown.dart';
import '../chat/elements/composer_mentions.dart';
import '../chat/elements/memory_chips.dart';
import '../chat/elements/prompt_library.dart';
import '../chat/elements/voice_button.dart';
import '../chat/voice_input.dart';
import '../chat/elements/thread_search.dart';
import '../chat/elements/tool_timeline.dart';
import 'analyst_desk.dart';
import '../account/account_scope.dart';
import '../account/season_pass_sheet.dart';

import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart';

import 'package:flutter/services.dart';

import '../../layout/adaptation.dart';

import '../../theme.dart';
import '../explorer/explorer_bundle.dart';
import '../highlights/highlight_charts.dart';
import 'analyst_controller.dart';
import 'workspace_panels.dart';

/// The sheet owns one continuous thread. Its input and scroll position remain
/// mounted when the sheet is tucked away; reopening does not jump to the end.
class AnalystPanel extends StatefulWidget {
  const AnalystPanel({
    super.key,
    required this.analyst,
    required this.focus,
    required this.active,
    required this.fullHeight,
    required this.onResize,
    required this.onClose,
    required this.onHistory,
    required this.onShowChart,
    required this.onMarket,
    required this.onRestore,
    this.onPlayer,
    this.onBuild,
    this.docked = false,
  });
  final VoidCallback? onBuild;
  final WorkspaceAnalyst analyst;
  final FocusNode focus;
  final bool active, fullHeight, docked;
  final VoidCallback onResize, onClose, onHistory, onShowChart, onMarket;
  final ValueChanged<WorkspaceAnswer> onRestore;
  final ValueChanged<WorkspacePlayer>? onPlayer;
  @override
  State<AnalystPanel> createState() => AnalystPanelState();
}

class AnalystPanelState extends State<AnalystPanel> {
  final turns = <int, GlobalKey>{};
  final messages = ScrollController();
  Object? lastUpdate;
  String? snapshot;
  bool nearLatest = true, unseen = false;
  WorkspaceAnalyst get analyst => widget.analyst;
  @override
  void initState() {
    super.initState();
    snapshot = analyst.game?.snapshotKey;
    analyst.addListener(answerChanged);
    messages.addListener(scrolled);
    if (widget.active) opened();
  }

  /// The chat opened: its inbox is read now, and every 30 seconds while it
  /// stays open.
  void opened() => analyst.inbox?.watch(true);

  @override
  void didUpdateWidget(covariant AnalystPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The panel keeps its state under a GlobalKey: a new analyst takes the
    // listener, and the one handed back is let go.
    if (oldWidget.analyst != widget.analyst) {
      oldWidget.analyst.removeListener(answerChanged);
      oldWidget.analyst.inbox?.watch(false);
      widget.analyst.addListener(answerChanged);
    }
    if (widget.active != oldWidget.active ||
        oldWidget.analyst != widget.analyst) {
      if (widget.active) {
        opened();
      } else {
        analyst.inbox?.watch(false);
      }
    }
  }

  @override
  void dispose() {
    analyst.removeListener(answerChanged);
    analyst.inbox?.watch(false);
    messages.dispose();
    super.dispose();
  }

  /// What the Desk's cards may do: a button's words go to the composer, a
  /// tracked line into Saved picks, a task onto the reader's account.
  DeskCardHooks get hooks => DeskCardHooks(
    onSuggest: suggest,
    readings: analyst.readings,
    createTask: analyst.createTask,
  );

  /// Answers whose sources list is open beneath them.
  final linksOpen = <int>{};

  /// Find in this chat (Ctrl/Cmd+F, or the chat's menu on a phone).
  bool finding = false;
  String findQuery = '';
  int findAt = 0;

  void startFind() => setState(() {
    finding = true;
    findAt = 0;
  });

  void stopFind() => setState(() {
    finding = false;
    findQuery = '';
  });

  /// Every match of the find in the thread, in reading order: each turn's
  /// question, then its answer as it is drawn.
  List<({int id, bool question, int n})> matches(
    List<WorkspaceAnswer> answers,
  ) {
    final q = findQuery.trim();
    if (!finding || q.isEmpty) return const [];
    return [
      for (final a in answers) ...[
        for (var i = 0; i < matchRanges(a.request, q).length; i++)
          (id: a.id, question: true, n: i),
        for (
          var i = 0;
          i <
              (a.desk
                  ? ChatMarkdown.countMatches(a.conclusion, q)
                  : matchRanges(a.conclusion, q).length);
          i++
        )
          (id: a.id, question: false, n: i),
      ],
    ];
  }

  /// Moves the find to the match [step] away and brings its turn into view.
  void stepFind(List<({int id, bool question, int n})> all, int step) {
    if (all.isEmpty) return;
    setState(() => findAt = (findAt + step) % all.length);
    final target = turns[all[findAt].id]?.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        alignment: .2,
        duration: context.qlMotion,
      );
    }
  }

  void scrolled() {
    if (!messages.hasClients) return;
    final near = messages.position.extentAfter < 80;
    if (near != nearLatest || (near && unseen)) {
      setState(() {
        nearLatest = near;
        if (near) unseen = false;
      });
    }
  }

  void answerChanged() {
    final key = analyst.game?.snapshotKey;
    if (key != snapshot) {
      snapshot = key;
      nearLatest = true;
      unseen = false;
      turns.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && messages.hasClients) messages.jumpTo(0);
      });
    }
    final update = (
      key,
      analyst.answer?.id,
      analyst.loading,
      analyst.error,
      analyst.stopped,
    );
    if (lastUpdate == update) return;
    lastUpdate = update;
    final follow = widget.active && nearLatest;
    if (!follow) setState(() => unseen = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !messages.hasClients) return;
      if (follow && widget.active && nearLatest) {
        // Land at the answer, not at its footer actions. The composer remains
        // pinned while longer responses can be read in the canvas.
        if (analyst.answer != null && !analyst.loading) {
          revealAnswer(analyst.answer!);
        } else {
          latest();
        }
      } else {
        scrolled();
      }
    });
  }

  /// Explicitly selecting a saved answer is different from reopening chat:
  /// only the former moves the reader to a particular turn.
  void revealAnswer(WorkspaceAnswer answer) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = turns[answer.id]?.currentContext;
      if (mounted && widget.active && target != null) {
        Scrollable.ensureVisible(
          target,
          alignment: 0,
          duration: context.qlMotion,
        );
      }
    });
  }

  void latest() {
    if (!messages.hasClients) return;
    setState(() {
      nearLatest = true;
      unseen = false;
    });
    final end = messages.position.maxScrollExtent;
    if (context.qlMotion == Duration.zero) {
      messages.jumpTo(end);
    } else {
      messages.animateTo(
        end,
        duration: context.qlMotion,
        curve: Curves.easeOutCubic,
      );
    }
  }

  void submit(String request) {
    if (request.trim().isEmpty ||
        analyst.loading ||
        !analyst.draft.value.composing.isCollapsed) {
      return;
    }
    nearLatest = true;
    unseen = false;
    analyst.submit(request);
  }

  /// A suggestion goes into the draft without displacing what the person
  /// has written; it never sends and never starts anything.
  void suggest(String prompt) {
    analyst.insertSuggestion(prompt);
    widget.focus.requestFocus();
  }

  /// At most three starters, the third from the context the person brought;
  /// after the Desk answers, the questions it offered come first.
  List<String> starters(GameIdentity b) => [
    ...analyst.followUps.take(3),
    'Explain this matchup',
    'Show ${b.home} wins',
    if (analyst.selectedBuild != null)
      'Explain this build'
    else if (analyst.selectedPlayer != null)
      'Explain this player'
    else if (analyst.selectedAttack != null)
      'Explain this attack'
    else if (analyst.selectedMatchup != null)
      'Explain this matchup signature'
    else
      'Show ${b.away} wins',
  ];

  /// Ready questions for the chat's empty state (assistant-ui's prompt
  /// library): the game's own starters lead, then the players, the lines,
  /// the defenses and the news, each about the game on the page. A pick
  /// goes into the draft, as a suggestion does.
  List<PromptCategory> shelves(GameIdentity b) {
    final game = '${b.awayCode} at ${b.homeCode}';
    return [
      (
        title: 'This game',
        icon: Icons.sports_football_outlined,
        prompts: [
          ...starters(b),
          'How does $game most likely play out?',
          'What decides $game?',
          'Show me the scores the sims land on most',
        ],
      ),
      (
        title: 'Players',
        icon: Icons.person_outline,
        prompts: [
          'Which player props lean hardest in $game?',
          'Who gets the most targets for ${b.away}?',
          'How many rushing yards for ${b.home}’s lead back?',
          'Which receiver has the softest coverage tonight?',
        ],
      ),
      (
        title: 'Lines',
        icon: Icons.show_chart,
        prompts: [
          'How often does ${b.home} cover the spread?',
          'How often does $game go over the total?',
          'Which lines lean hardest one way?',
          'Track the total for me',
        ],
      ),
      (
        title: 'Defense & scheme',
        icon: Icons.shield_outlined,
        prompts: [
          'Take the matchup apart: ${b.away} offense against ${b.home} defense',
          'How does ${b.home}’s defense play the pass: man or zone?',
          'Where does ${b.away} run best against this front?',
          'Who calls the plays for ${b.home}, and what do they lean on?',
        ],
      ),
      (
        title: 'News',
        icon: Icons.article_outlined,
        prompts: [
          'What’s the latest injury news for $game?',
          'Who is questionable for ${b.away} and ${b.home}?',
          'Any weather to watch for $game?',
          'What are the beat writers saying about $game?',
        ],
      ),
    ];
  }

  /// The prompt library, M3's choice chips over the shelf's questions.
  Widget library(GameIdentity b) => PromptLibrary(
    key: ValueKey('chat-prompts:${b.snapshotKey}'),
    categories: shelves(b),
    onPick: suggest,
  );

  /// The notes the Desk keeps about the reader, with their remove marks.
  Widget memories() => ListenableBuilder(
    listenable: analyst.device,
    builder: (context, _) => analyst.device.notes.isEmpty
        ? const SizedBox.shrink()
        : MemoryChips(
            memories: deskMemories(analyst.device),
            onRemove: analyst.device.forget,
          ),
  );

  /// The Desk's answer, free-flowing (owner 2026-10-08: "remove whatever
  /// typed responses that are on the desk now … the chat will use free
  /// flowing chat"): the work behind it and the words as markdown. Cards,
  /// sources and refusals with alternatives return when typed answers come
  /// back through the harness.
  Widget deskAnswer(WorkspaceAnswer a, {int active = -1}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      if (a.steps.isNotEmpty)
        ToolTimeline(key: ValueKey('steps:${a.id}'), steps: a.steps),
      if (a.conclusion.isNotEmpty)
        ChatMarkdown(
          a.conclusion,
          style: context.qlText.bodyLarge,
          highlight: finding ? findQuery : null,
          activeMatch: active,
        ),
    ],
  );

  Future<void> copyAnswer(WorkspaceAnswer a) async {
    await Clipboard.setData(ClipboardData(text: a.plainText));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(const SnackBar(content: Text('Answer copied')));
  }

  void editQuestion(WorkspaceAnswer a) {
    analyst.edit(a);
    widget.focus.requestFocus();
  }

  void regenerate(WorkspaceAnswer a) {
    nearLatest = true;
    unseen = false;
    analyst.regenerate(a);
  }

  /// What the next question will be answered in: the game and saved
  /// forecast, the question in view and the context brought to the chat.
  Widget scopeLine() => Semantics(
    label: 'Asking about ${composerScope()}',
    child: ExcludeSemantics(
      child: Tooltip(
        message: composerScope(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            composerScope(),
            key: const ValueKey('composer-scope'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.qlText.labelSmall?.copyWith(
              color: context.qlScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    ),
  );

  String composerScope() {
    final b = analyst.game!;
    return [
      '${b.awayCode} at ${b.homeCode} · Saved ${b.dateLabel}',
      analyst.explorer.questionLabel,
      if (analyst.selectedPlayer != null)
        'Player: ${analyst.selectedPlayer!.name}',
      if (analyst.selectedBuild != null)
        'Build: ${analyst.selectedBuild!.name} · r${analyst.selectedBuild!.revision}',
      if (analyst.selectedMatchup != null) 'Matchup signature',
      if (analyst.selectedAttack != null)
        'Attack: ${analyst.selectedAttack!.team.name}',
    ].join(' · ');
  }

  /// Answers whose sources and calculations are open beneath them.
  final sourcesOpen = <int>{};

  /// The reader's question as assistant-ui's message pair draws it (owner
  /// 2026-09-30), in the site's own theme: a filled bubble at the right, at
  /// most 85% of the thread's width; [meta] (the scope it was asked in) sits
  /// quietly beneath it.
  Widget questionBubble(String text, {String? meta, int active = -1}) =>
      LayoutBuilder(
    builder: (context, box) => Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 4,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: box.maxWidth * .85),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: context.qlChat.userSurface,
              borderRadius: BorderRadius.circular(context.qlShapes.lg),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              // Find in this chat marks the question's matches too.
              child: Text.rich(
                highlightMatches(
                  text,
                  finding ? findQuery : '',
                  context.qlText.bodyMedium,
                  searchMatchStyle(context),
                  activeIndex: active,
                  activeStyle: searchMatchStyle(context, active: true),
                ),
              ),
            ),
          ),
        ),
        if (meta != null && meta.isNotEmpty)
          Text(
            meta,
            style: context.qlText.labelSmall?.copyWith(
              color: context.qlScheme.onSurfaceVariant,
            ),
          ),
      ],
    ),
  );

  /// One turn: the question, then 20 below it the answer, plain at the left,
  /// with its cards and one bar of actions beneath it.
  Widget turn(
    WorkspaceAnswer a, {
    ({int id, bool question, int n})? found,
  }) {
    final mine = found != null && found.id == a.id;
    final current = analyst.canApply(a);
    final pinned = analyst.pinned.contains(a);
    final sources = sourcesOpen.contains(a.id);
    return Column(
      key: turns.putIfAbsent(a.id, GlobalKey.new),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The scope this turn was answered in, pinned at the time; a page
        // change afterwards never rewrites it.
        questionBubble(
          a.request,
          active: mine && found.question ? found.n : -1,
          meta: [
            a.scopeLabel,
            if (a.revisionOf != null) 'edited question',
            if (a.regeneratedFrom != null) 'regenerated answer',
          ].join(' · '),
        ),
        const SizedBox(height: 20),
        MessageWithActions(
          actions: [
            (
              key: ValueKey('copy-answer:${a.id}'),
              icon: Icons.copy_outlined,
              label: 'Copy answer',
              onPressed: () => copyAnswer(a),
              selected: false,
            ),
            (
              key: ValueKey('regenerate-answer:${a.id}'),
              icon: Icons.refresh,
              label: 'Regenerate answer',
              onPressed: current && !analyst.loading ? () => regenerate(a) : null,
              selected: false,
            ),
            (
              key: ValueKey('edit-question:${a.id}'),
              icon: Icons.edit_outlined,
              label: 'Edit question',
              onPressed: current && !analyst.loading ? () => editQuestion(a) : null,
              selected: false,
            ),
            (
              key: ValueKey('pin-answer:${a.id}'),
              icon: pinned ? Icons.push_pin : Icons.push_pin_outlined,
              label: pinned ? 'Unpin answer' : 'Pin answer',
              onPressed: () => analyst.pin(a),
              selected: pinned,
            ),
            (
              key: ValueKey('answer-sources:${a.id}'),
              icon: Icons.receipt_long_outlined,
              label: sources ? 'Hide sources & calculations' : 'Sources & calculations',
              onPressed: () => setState(
                () => sources ? sourcesOpen.remove(a.id) : sourcesOpen.add(a.id),
              ),
              selected: sources,
            ),
            if (a.kind == AnswerKind.outcome)
              (
                key: ValueKey('answer-chart:${a.id}'),
                icon: Icons.show_chart,
                label: 'Show on main chart',
                onPressed: current
                    ? () {
                        analyst.show(a);
                        widget.onShowChart();
                      }
                    : null,
                selected: false,
              ),
            if (a.kind == AnswerKind.market)
              (
                key: ValueKey('answer-market:${a.id}'),
                icon: Icons.table_chart_outlined,
                label: 'View matching market',
                onPressed: current
                    ? () {
                        if (a.question != ExplorerQuestion.all) {
                          analyst.explorer.choose(a.question, userInitiated: true);
                        }
                        widget.onMarket();
                      }
                    : null,
                selected: false,
              ),
          ],
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 68),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                if (!current) ...[
                  Text(
                    'Saved answer from another context',
                    style: context.qlText.labelMedium,
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => widget.onRestore(a),
                      child: const Text('Open this saved context'),
                    ),
                  ),
                ],
                Semantics(
                  liveRegion: a == analyst.answer,
                  child: a.desk
                      ? deskAnswer(
                          a,
                          active: mine && !found.question ? found.n : -1,
                        )
                      : Text.rich(
                          highlightMatches(
                            a.conclusion,
                            finding ? findQuery : '',
                            context.qlText.bodyLarge,
                            searchMatchStyle(context),
                            activeIndex: mine && !found.question
                                ? found.n
                                : -1,
                            activeStyle: searchMatchStyle(context, active: true),
                          ),
                        ),
                ),
                if (a.analysis != null && a.attack == null && a.playerEvidence == null)
                  SizedBox(
                    height: a.analysis!.data.length > 3
                        ? 140 + a.analysis!.data.length * 32
                        : 205,
                    child: HighlightChart(analysis: a.analysis!),
                  ),
                if (current && a.player != null && widget.onPlayer != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => widget.onPlayer!(a.player!),
                      child: const Text('Open player analysis'),
                    ),
                  ),
                if (a.kind == AnswerKind.market)
                  WorkspaceMarket(
                    controller: analyst.explorer,
                    answer: a,
                    interactive: false,
                  ),
                if (sources)
                  SelectableText(
                    '${a.source}\n${a.playerEvidence?.resultKey ?? ''}\n${a.matchup?.provenance ?? ''}\n${a.analysis?.detail ?? 'Saved outcome and exact market context.'}\n\nGame: ${a.game.member.gameId}\nForecast: ${a.bundle?.member.digest ?? a.game.snapshotKey}\nResult: ${a.resultId}${a.analysis?.sourceDigest == null ? '' : '\nObservation SHA-256: ${a.analysis!.sourceDigest}'}',
                    key: ValueKey('answer-sources-text:${a.id}'),
                    style: context.qlText.bodySmall,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Phone: a fresh conversation as its empty state (owner 2026-10-17: the
  /// chat "is busy", simple as the reference): the mark and one question at
  /// the page's centre, the composer at the foot (see [pinned]). The game
  /// and the player go with the question on their own.
  Widget emptyState(GameIdentity b) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      key: const ValueKey('chat-empty-state'),
      padding: const EdgeInsets.symmetric(
        horizontal: QCompact.margin * 2,
        vertical: 16,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: math.max(0, box.maxHeight - 32)),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 448),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 16,
              children: [
                const QuantlayApertureMark(extent: 40),
                Semantics(
                  header: true,
                  child: Text(
                    'What do you want to know about ${b.awayCode} at ${b.homeCode}?',
                    textAlign: TextAlign.center,
                    style: context.qlType.headline,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget conversation() {
    final b = analyst.game!;
    final answers = analyst.thread;
    if (analyst.answer != null &&
        !answers.contains(analyst.answer) &&
        analyst.canApply(analyst.answer!)) {
      answers.add(analyst.answer!);
    }
    final all = matches(answers);
    final found = all.isEmpty ? null : all[findAt.clamp(0, all.length - 1)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (finding)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: ThreadSearchBar(
              key: const ValueKey('chat-find'),
              query: findQuery,
              matchCount: all.length,
              current: findAt.clamp(0, math.max(0, all.length - 1)),
              onChanged: (q) {
                setState(() {
                  findQuery = q;
                  findAt = 0;
                });
                // The first match comes into view as the words are typed.
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  final first = matches(answers).firstOrNull;
                  final target = first == null
                      ? null
                      : turns[first.id]?.currentContext;
                  if (target != null) {
                    Scrollable.ensureVisible(
                      target,
                      alignment: .2,
                      duration: context.qlMotion,
                    );
                  }
                });
              },
              onNext: () => stepFind(all, 1),
              onPrevious: () => stepFind(all, -1),
              onClose: stopFind,
            ),
          ),
        Expanded(child: Stack(
      key: const ValueKey('workspace-conversation'),
      children: [
        Positioned.fill(
          child: SingleChildScrollView(
              key: const PageStorageKey('workspace-conversation-scroll'),
              controller: messages,
              primary: false,
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 20,
                children: [
                  if (answers.isEmpty && !analyst.loading) ...[
                    // The game's starters lead the prompt library's first
                    // shelf; its chips scroll sideways on a phone.
                    library(b),
                    memories(),
                  ],
                  for (final a in answers) turn(a, found: found),
                  if (analyst.loading) ...[
                    questionBubble(analyst.lastRequest ?? ''),
                    // The Desk's words as they arrive. Before them, the
                    // thinking indicator says what it is doing (thinking,
                    // reading the game, counting the sims); the saved-answer
                    // path has no draft and keeps its one-line status.
                    // The work so far (assistant-ui's tool timeline) leads;
                    // while a step runs it names it, so the thinking
                    // indicator stands only when nothing runs.
                    ValueListenableBuilder<List<ToolStep>>(
                      valueListenable: analyst.liveSteps,
                      builder: (context, steps, _) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 8,
                        children: [
                          if (steps.isNotEmpty)
                            ToolTimeline(
                              key: const ValueKey('live-steps'),
                              steps: steps,
                            ),
                          ValueListenableBuilder<String>(
                            valueListenable: analyst.modelDraft,
                            builder: (context, draft, _) => draft.isNotEmpty
                                ? ChatMarkdown(
                                    draft,
                                    streaming: true,
                                    style: context.qlText.bodyLarge,
                                  )
                                : steps.any(
                                    (s) => s.status == ToolStepStatus.running,
                                  )
                                ? const SizedBox.shrink()
                                : ValueListenableBuilder(
                                    valueListenable: analyst.thinking,
                                    builder: (context, now, _) => now == null
                                        ? Text(
                                            'Reading this saved game…',
                                            style: context.qlText.bodyMedium,
                                          )
                                        : Align(
                                            alignment: Alignment.centerLeft,
                                            child: ThinkingIndicator(
                                              label: now.label,
                                              since: now.since,
                                            ),
                                          ),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (analyst.error != null || analyst.stopped) ...[
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        analyst.error ??
                            'Stopped. Your last result is still available.',
                        style: context.qlText.bodyMedium,
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: analyst.paywalled
                          ? FilledButton(
                              key: const ValueKey('chat-season-pass'),
                              onPressed: () {
                                final account = QuantlayAccountScope.maybeOf(
                                  context,
                                );
                                if (account != null) {
                                  showSeasonPass(context, account);
                                }
                              },
                              child: const Text('See the Season Pass'),
                            )
                          : TextButton(
                              onPressed: analyst.retry,
                              child: const Text('Retry answer'),
                            ),
                    ),
                  ],
                ],
              ),
            ),
        ),
        if (!nearLatest || unseen)
          Positioned(
            bottom: 8,
            right: 16,
            child: FilledButton.tonalIcon(
              style: QuantlayComponentThemes.tonal(context),
              key: const ValueKey('chat-latest'),
              onPressed: latest,
              icon: const Icon(Icons.arrow_downward, size: 18),
              label: const Text('Latest'),
            ),
          ),
      ],
    )),
      ],
    );
  }

  /// The composer's add button: an image for the question (one a
  /// question), or the reader's picks as before.
  Future<void> attach() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('attach-image'),
              leading: const Icon(Icons.add_photo_alternate_outlined),
              title: const Text('Add an image'),
              subtitle: Text(AttachmentTray.limitOf(1)),
              onTap: () => Navigator.pop(context, 'image'),
            ),
            ListTile(
              key: const ValueKey('attach-picks'),
              leading: const Icon(Icons.checklist),
              title: const Text('Add to your picks'),
              subtitle: const Text('A ticket’s legs or a prop’s side'),
              onTap: () => Navigator.pop(context, 'picks'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'picks':
        await showAddToPicks(context);
      case 'image':
        final picked = await pickImage();
        if (picked == null || !mounted) return;
        if (picked.tooLarge) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(
              content: Text('That image is too large: 8 MB at most.'),
            ),
          );
          return;
        }
        analyst.attachment.value = ChatAttachment(
          name: picked.name,
          mime: picked.mime,
          sizeBytes: picked.size,
          dataUri: picked.dataUri,
        );
    }
  }

  /// What goes with the next question, directly above the field: its
  /// image, the edit in progress and, wide, the scope line. The game and
  /// the player go with every question on their own (owner 2026-10-17:
  /// "any question is already going to have the game and or player in
  /// it"), so nothing names them here.
  Widget extras(GameIdentity? b) => ValueListenableBuilder<ChatAttachment?>(
    valueListenable: analyst.attachment,
    builder: (context, image, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        if (image != null)
          Align(
            alignment: Alignment.centerRight,
            child: AttachmentTile(
              key: const ValueKey('chat-attachment'),
              attachment: image,
              onRemove: () => analyst.attachment.value = null,
            ),
          ),
        if (analyst.editing != null)
          Align(
            alignment: Alignment.centerLeft,
            child: InputChip(
              key: const ValueKey('editing-question'),
              avatar: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('Editing your earlier question'),
              onDeleted: analyst.cancelEdit,
              deleteButtonTooltipMessage: 'Cancel edit',
            ),
          ),
        if (b != null && !QCompact.of(context)) scopeLine(),
      ],
    ),
  );

  /// The chat's one layout (owner 2026-09-30: "you have to scroll to see the
  /// input"): only [body] scrolls; the field stays at the foot, above the
  /// keyboard when it is open, with what goes with it directly above it.
  /// Where the screen is too short for all of it (a small phone with its
  /// keyboard up), those rows take what room is left and scroll within it,
  /// so the field is never pushed out of view.
  ///
  /// Phone: nothing stands between the conversation and the field (owner
  /// 2026-10-17: "just simple ask a question"); with the keyboard up a quiet
  /// "Return to send" sits under the field, and with it down the field
  /// stands clear of the home indicator.
  Widget pinned(GameIdentity? b, Widget body) => LayoutBuilder(
    builder: (context, box) {
      final phone = QCompact.of(context);
      final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
      final hint = phone && keyboard;
      final foot = phone && !keyboard;
      final inset = MediaQuery.viewPaddingOf(context).bottom;
      // The field (56 on its 4 and 12 insets), a strip of the thread, and
      // the hint when it shows. The phone's composer stands where the Ask
      // bar stood: the page's margins, 12 above the safe area.
      final room = math.max(
        0.0,
        box.maxHeight - 76 - 48 - (hint ? 20 : 0) - (foot ? inset : 0),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: body),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: room),
              child: SingleChildScrollView(reverse: true, child: extras(b)),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              phone ? QCompact.margin : 12,
              6,
              phone ? QCompact.margin : 12,
              hint ? 4 : 12,
            ),
            child: _ChatComposer(
              key: const ValueKey('sheet-composer'),
              analyst: analyst,
              focus: widget.focus,
              onSubmit: submit,
              onAttach: attach,
            ),
          ),
          if (hint)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                'Return to send',
                key: const ValueKey('composer-return-hint'),
                textAlign: TextAlign.center,
                style: context.qlType.caption.copyWith(
                  color: context.qlScheme.onSurfaceVariant,
                ),
              ),
            ),
          // The safe area's own band, under the composer.
          if (foot) SizedBox(height: inset),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.keyF, control: true): startFind,
      const SingleActivator(LogicalKeyboardKey.keyF, meta: true): startFind,
    },
    child: ListenableBuilder(
    listenable: analyst,
    builder: (context, _) {
      // The game the chat answers for: any game on the page with the Desk, a complete saved forecast without it.
      final b = analyst.canAsk ? analyst.game : null;
      if (b == null) {
        return pinned(
          null,
          SingleChildScrollView(
            padding: context.qlSpacing.cardPadding,
            child: Text(
              analyst.game == null
                  ? 'Chat opens once this game has a forecast; your draft stays here.'
                  : 'Chat opens once this game has a complete saved forecast; your draft stays here.',
              key: const ValueKey('chat-partial-context'),
              style: context.qlType.body,
            ),
          ),
        );
      }
      final fresh =
          QCompact.of(context) &&
          analyst.thread.isEmpty &&
          analyst.answer == null &&
          !analyst.loading &&
          analyst.error == null &&
          !analyst.stopped &&
          analyst.editing == null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.docked)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Chat', style: context.qlText.titleMedium),
                        Text(
                          '${b.awayCode} @ ${b.homeCode}',
                          style: context.qlText.labelMedium,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('new-conversation'),
                    tooltip: 'New conversation',
                    onPressed: analyst.thread.isEmpty && analyst.answer == null
                        ? null
                        : analyst.newConversation,
                    icon: const Icon(Icons.add_comment_outlined),
                  ),
                  IconButton(
                    tooltip: 'Saved answers and history',
                    onPressed: widget.onHistory,
                    icon: const Icon(Icons.history),
                  ),
                  if (!QuantlayPresentation.of(context).focusedDetail)
                    IconButton(
                      tooltip: widget.fullHeight
                          ? 'Reduce chat height'
                          : 'Expand chat',
                      onPressed: widget.onResize,
                      icon: Icon(
                        widget.fullHeight
                            ? Icons.close_fullscreen
                            : Icons.open_in_full,
                      ),
                    ),
                  IconButton(
                    tooltip: 'Close chat',
                    onPressed: widget.onClose,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
          // Compact: no scope line here. The sheet's title names the game;
          // each turn still pins the scope it was answered in.
          if (fresh)
            Expanded(child: pinned(b, emptyState(b)))
          else ...[
          const Divider(),
          Expanded(child: pinned(b, conversation())),
          ],
        ],
      );
    },
  ));
}

Future<void> showWorkspaceHistory(
  BuildContext context,
  WorkspaceAnalyst analyst,
  ValueChanged<WorkspaceAnswer> onRecall, {
  VoidCallback? onBuilds,
  int buildCount = 0,
}) => showDialog<void>(
  context: context,
  builder: (context) => Dialog(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640, maxHeight: 650),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: ListenableBuilder(
          listenable: analyst,
          builder: (context, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Saved answers and history',
                      style: context.qlText.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close answer history',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              // What this build can honestly say about where turns live.
              Text(
                analyst.retentionStatus,
                key: const ValueKey('retention-status'),
                style: context.qlText.bodySmall?.copyWith(
                  color: context.qlScheme.onSurfaceVariant,
                ),
              ),
              if (onBuilds != null)
                ListTile(
                  leading: const Icon(Icons.layers_outlined),
                  title: Text('Your builds · $buildCount'),
                  subtitle: const Text(
                    'Saved definitions and evaluation references · on this device',
                  ),
                  trailing: const Icon(Icons.arrow_forward),
                  onTap: () {
                    Navigator.pop(context);
                    onBuilds();
                  },
                ),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      if (analyst.history.isEmpty)
                        const Text('Your questions will appear here.'),
                      for (final a in analyst.history.reversed)
                        ListTile(
                          key: ValueKey('answer-history:${a.id}'),
                          isThreeLine: true,
                          title: Text(a.request),
                          subtitle: Text(
                            '${a.game.title}\n${a.game.dateLabel} · ${a.game.timeLabel} · Conversation ${a.conversation}',
                          ),
                          leading: Icon(
                            analyst.pinned.contains(a)
                                ? Icons.push_pin
                                : Icons.history,
                          ),
                          onTap: () {
                            Navigator.pop(context);
                            onRecall(a);
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  ),
);

class _ChatComposer extends StatelessWidget {
  const _ChatComposer({
    super.key,
    required this.analyst,
    required this.focus,
    required this.onSubmit,
    required this.onAttach,
  });
  final WorkspaceAnalyst analyst;
  final FocusNode focus;
  final ValueChanged<String> onSubmit;
  final VoidCallback onAttach;
  @override
  Widget build(BuildContext context) => MentionOverlay(
    // Typing @ offers players, clubs, games and coaches (assistant-ui's
    // composer mentions); a pick stands in the field as a chip.
    controller: analyst.draft,
    focusNode: focus,
    source: analyst.mentions.find,
    child: ConversationComposer(
      controller: analyst.draft,
      focus: focus,
      onSubmit: onSubmit,
      loading: analyst.loading,
      canSubmit: analyst.canAsk,
      onStop: analyst.stop,
      // Phone: return sends (assistant-ui's mobile composer), and the mic
      // puts spoken words in the field when the site can hear them.
      returnSends: QCompact.of(context),
      voice: QCompact.of(context) && VoiceInput.available
          ? VoiceButton(
              key: const ValueKey('chat-voice'),
              onText: (text) {
                analyst.insertSuggestion(text);
                focus.requestFocus();
              },
            )
          : null,
      // The add button: an image for the question, or a ticket's legs or a
      // prop's side into the picks.
      onAttach: onAttach,
    ),
  );
}
