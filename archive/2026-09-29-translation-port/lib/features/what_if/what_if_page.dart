import '../../layout/compact_layout.dart';
import '../navigation/section_router.dart';
import '../loading/loading_surface.dart';
import '../explorer/inner_games_bar.dart';
import '../../layout/page_format.dart';
import '../../layout/spacing.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/quantlay_header.dart';
import '../../widgets/conversation_composer.dart';
import '../../widgets/conversation_dock.dart';
import '../../widgets/side_sheet.dart';
import '../live/live_feed_widgets.dart';
import '../explorer/explorer_bundle.dart';
import '../conversation/tool_surface.dart';
import 'conditioned_view.dart';
import 'what_if_controller.dart';
import 'draft_card.dart';
import 'byod_panel.dart';
import 'result_response.dart';
import 'what_if_workspace.dart';
import '../state/what_if_words.dart';
import 'run_proposal.dart';
import 'input_proposal_editor.dart';

class WhatIfPage extends StatefulWidget {
  const WhatIfPage({
    super.key,
    required this.controller,
    this.onDestination,
    this.initialChat = false,
  });
  final bool initialChat;
  final WhatIfController controller;
  final ValueChanged<int>? onDestination;
  @override
  State<WhatIfPage> createState() => _WhatIfPageState();
}

class _WhatIfPageState extends State<WhatIfPage> {
  final compactWorkspace = GlobalKey();
  WhatIfController get c => widget.controller;
  final scroll = ScrollController(),
      focus = FocusNode(debugLabel: 'What-if composer');
  bool chatOpen = false, disposing = false;
  LocalHistoryEntry? chatEntry;
  final byodAnchor = GlobalKey(), saveAnchor = GlobalKey();
  final turnAnchors = <String, GlobalKey>{};
  String? lastTurnId;
  int focusRequests = 0;
  bool showSave = false, follow = false;
  String? attachContext;
  WhatIfInputSlot? pendingInput;
  final name = TextEditingController();
  @override
  void initState() {
    super.initState();
    c.addListener(changed);
    c.init();
    if (widget.initialChat || c.composerFocusRequests > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        focusRequests = c.composerFocusRequests;
        openChat();
        focus.requestFocus();
      });
    }
  }

  void reveal(GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || key.currentContext == null) return;
      Scrollable.ensureVisible(
        key.currentContext!,
        alignment: .12,
        duration: context.qlMotion,
        curve: Curves.easeOutCubic,
      );
    });
  }

  void openChat() {
    if (chatOpen) return;
    chatEntry = LocalHistoryEntry(
      onRemove: () {
        chatEntry = null;
        if (mounted && !disposing) {
          focus.unfocus();
          setState(() => chatOpen = false);
        }
      },
    );
    ModalRoute.of(context)?.addLocalHistoryEntry(chatEntry!);
    setState(() => chatOpen = true);
  }

  void closeChat() {
    focus.unfocus();
    chatEntry?.remove();
    if (mounted && chatOpen) setState(() => chatOpen = false);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (chatOpen && !TickerMode.valuesOf(context).enabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) closeChat();
      });
    }
  }

  void changed() {
    if (!mounted) return;
    setState(() {});
    if (pendingInput != null && c.view.active != null) {
      final slot = pendingInput!;
      pendingInput = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) editInput(slot);
      });
    }
    final id = c.turns.lastOrNull?.id;
    if (id != null && id != lastTurnId) {
      lastTurnId = id;
      if (!chatOpen) reveal(turnAnchors.putIfAbsent(id, () => GlobalKey()));
    }
    if (c.composerFocusRequests != focusRequests) {
      focusRequests = c.composerFocusRequests;
      openChat();
      focus.requestFocus();
    }
  }

  Future<void> copyTurn(ViewTurn turn) async {
    await Clipboard.setData(ClipboardData(text: turn.text));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(const SnackBar(content: Text('Copied')));
  }

  @override
  void didUpdateWidget(covariant WhatIfPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A new controller takes the listener; the one handed back is let go.
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(changed);
      widget.controller.addListener(changed);
    }
  }

  @override
  void dispose() {
    disposing = true;
    chatEntry?.remove();
    c.removeListener(changed);
    scroll.dispose();
    focus.dispose();
    name.dispose();
    super.dispose();
  }

  void attach() {
    closeChat();
    if (c.view.active == null) {
      c.message(
        'Choose the team and matchup before attaching data, so every proposal has a named context.',
        kind: c.view.team == null ? ViewTurnKind.team : ViewTurnKind.matchup,
      );
    } else {
      setState(() => attachContext = c.view.activeId);
      reveal(byodAnchor);
    }
  }

  void submit(String text) {
    // Never send while an input method is still composing.
    if (!c.composer.value.composing.isCollapsed) return;
    c.submit(text);
  }

  void saveEditor() {
    closeChat();
    name.text = c.view.name;
    follow = c.view.followTeam;
    setState(() => showSave = !showSave);
    if (showSave) reveal(saveAnchor);
  }

  /// The saved views open in the site's one side sheet, the briefs' own;
  /// picking one closes the sheet and reopens that view.
  void toggleSaved() {
    closeChat();
    showQuantlaySideSheet<void>(
      context,
      kicker: 'What if',
      label: 'Your saved views',
      builder: (sheet) => ListenableBuilder(
        listenable: c,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: context.qlSpacing.vertical(QSpace.snug),
          children: [
            if (c.saved.isEmpty)
              const Text('Named views will be saved on this device.'),
            for (final entry in c.saved)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(entry.view.name),
                subtitle: Text(
                  '${entry.view.matchups.length} contexts · ${entry.results.length} results${entry.view.followTeam ? ' · following ${entry.view.team}' : ''}',
                ),
                trailing: const Icon(Icons.arrow_forward),
                onTap: () {
                  Navigator.of(sheet).pop();
                  c.reopen(entry);
                  if (mounted) setState(() => attachContext = null);
                },
              ),
          ],
        ),
      ),
    );
  }

  void startContext() {
    // The question is asked in the chat window, where the answer is typed
    // or chosen; nothing opens inline beneath the workspace.
    openChat();
    if (c.view.team == null) {
      c.start();
    } else {
      c.message(
        'Choose the matchup for this draft.',
        kind: ViewTurnKind.matchup,
      );
    }
    focus.requestFocus();
  }

  Future<void> editInput(WhatIfInputSlot slot) async {
    if (c.view.active == null) {
      pendingInput = slot;
      startContext();
      return;
    }
    if (slot == WhatIfInputSlot.claims) {
      openChat();
      focus.requestFocus();
      return;
    }
    final contextId = c.view.activeId;
    final value = await showDialog<String>(
      context: context,
      builder: (context) => InputProposalEditor(
        slot: slot,
        initialValue: c.inputProposals(slot).join('\n'),
      ),
    );
    if (mounted && value != null && c.view.activeId == contextId) {
      c.setInputProposal(slot, value);
    }
  }

  void prepareRun() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(child: RunProposal(controller: c)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    ),
  );

  void newView() {
    pendingInput = null;
    c.fresh();
    setState(() {
      attachContext = null;
      showSave = false;
    });
  }

  Widget reading(Widget child) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 740),
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final currentTool = c.turns
        .where(
          (t) =>
              t.kind == ViewTurnKind.team ||
              t.kind == ViewTurnKind.matchup ||
              t.kind == ViewTurnKind.draft,
        )
        .lastOrNull;
    return Scaffold(
      key: const ValueKey('what-if-page'),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            if (!PersistentShellScope.contains(context))
              QPageFrame(
                child: QuantlayHeader(
                  expanded: false,
                  selected: 2,
                  animate: false,
                  feed: const LatestStrip(carousel: true),
                  onSelect: (v) {
                    closeChat();
                    if (v == 2) {
                      if (scroll.hasClients) {
                        scroll.animateTo(
                          0,
                          duration: context.qlMotion,
                          curve: Curves.easeOutCubic,
                        );
                      }
                    } else if (widget.onDestination != null) {
                      widget.onDestination!(v);
                    } else {
                      Navigator.maybePop(context);
                    }
                  },
                ),
              ),
            if (!PersistentShellScope.contains(context))
              InnerGamesBar(repository: c.repository),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: QCompactScrollViewport(
                        child: SingleChildScrollView(
                          controller: scroll,
                          padding: EdgeInsets.fromLTRB(
                            0,
                            QCompact.of(context)
                                ? 0
                                : context.qlSpacing.vertical(QSpace.base),
                            0,
                            // Compact: the page ends on the shell dock's own
                            // reserve; the desktop dock's room is for a bar
                            // phones never draw.
                            QCompact.of(context)
                                ? QCompactScrollViewport.tail(context)
                                : ConversationDock.footerSpace(context) + 24,
                          ),
                          child: QPageFrame(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: QCompact.of(context)
                                  ? QCompact.blockGap
                                  : context.qlSpacing.vertical(QSpace.roomy),
                              children: [
                                // Compact: the workspace header reshaped as the
                                // opening card, with its own version badge,
                                // heading, caption and action.
                                if (QCompact.of(context))
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      const QCompactPageHeader(
                                        title: 'What if',
                                        eyebrow: 'Pro / Max',
                                        eyebrowControl: _WhatIfKicker(
                                          compact: true,
                                        ),
                                      ),
                                      QCompactHero(
                                        kicker: WhatIfWords.version(
                                          saved: c.draftSaved,
                                        ),
                                        headline: WhatIfWords.heading,
                                        // What the page is for sits above
                                        // its title, in the kicker.
                                        body: '',
                                        // The change count is the model
                                        // rail's, as on the desktop; the card
                                        // does not repeat it.
                                        // The workspace's own primary action: start a draft, then save it.
                                        action: c.view.team == null
                                            ? WhatIfWords.startWithTeam
                                            : c.view.active == null
                                            ? WhatIfWords.chooseMatchup
                                            : WhatIfWords.saveView,
                                        // Saving wears the save shape.
                                        role:
                                            c.view.team == null ||
                                                c.view.active == null
                                            ? QActionRole.primary
                                            : QActionRole.save,
                                        onPressed:
                                            c.view.team == null ||
                                                c.view.active == null
                                            ? (c.initialized
                                                  ? startContext
                                                  : () {})
                                            : saveEditor,
                                      ),
                                    ],
                                  )
                                else
                                  const QPageMasthead(
                                    key: ValueKey('what-if-masthead'),
                                    title: 'What if',
                                    eyebrow: 'Pro / Max',
                                    eyebrowControl: _WhatIfKicker(),
                                  ),
                                WhatIfWorkspace(
                                  key: compactWorkspace,
                                  controller: c,
                                  onStart: startContext,
                                  onSaved: toggleSaved,
                                  onSave: saveEditor,
                                  onNew: newView,
                                  onEdit: editInput,
                                  onPrepare: prepareRun,
                                ),
                                if (c.view.active != null)
                                  reading(
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: TextButton(
                                        onPressed: () => c.message(
                                          'Add another opponent and week. Each context stays separate.',
                                          kind: ViewTurnKind.matchup,
                                        ),
                                        child: const Text('Add matchup →'),
                                      ),
                                    ),
                                  ),
                                if (c.view.matchups.length > 1)
                                  reading(
                                    QWrap(
                                      gap: QSpace.tight,
                                      lineGap: QSpace.tight,
                                      children: [
                                        for (final m in c.view.matchups)
                                          ChoiceChip(
                                            label: Text(
                                              '${m.opponent} · W${m.week} · ${m.season}',
                                            ),
                                            selected: c.view.activeId == m.id,
                                            onSelected: (_) {
                                              setState(
                                                () => attachContext = null,
                                              );
                                              c.activate(m.id);
                                            },
                                          ),
                                      ],
                                    ),
                                  ),
                                if (showSave)
                                  reading(
                                    Container(
                                      key: saveAnchor,
                                      padding: context.qlSpacing.cardPadding,
                                      decoration: BoxDecoration(
                                        color: context
                                            .qlScheme
                                            .surfaceContainerLow,
                                        borderRadius: BorderRadius.circular(
                                          QuantlaySurfaces.cardRadius,
                                        ),
                                      ),
                                      child: QColumn(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        gap: QSpace.snug,
                                        children: [
                                          TextField(
                                            controller: name,
                                            decoration: const InputDecoration(
                                              labelText: 'View name',
                                            ),
                                            maxLength: 100,
                                          ),
                                          Material(
                                            type: MaterialType.transparency,
                                            child: CheckboxListTile(
                                              contentPadding: EdgeInsets.zero,
                                              controlAffinity:
                                                  ListTileControlAffinity
                                                      .leading,
                                              title: const Text(
                                                'Follow this team',
                                              ),
                                              subtitle: const Text(
                                                'Keep these conditions for future matchups.',
                                              ),
                                              value: follow,
                                              onChanged: (v) =>
                                                  setState(() => follow = v!),
                                            ),
                                          ),
                                          const Text(
                                            'Saved locally, including data mappings and preview rows. Original data files stay unsaved.',
                                          ),
                                          QWrap(
                                            gap: QSpace.tight,
                                            children: [
                                              QAction(
                                                role: QActionRole.save,
                                                onPressed: () {
                                                  if (c.save(
                                                    name.text,
                                                    followTeam: follow,
                                                  )) {
                                                    setState(
                                                      () => showSave = false,
                                                    );
                                                  }
                                                },
                                                label: 'Save on this device',
                                              ),
                                              TextButton(
                                                onPressed: () => setState(
                                                  () => showSave = false,
                                                ),
                                                child: const Text('Cancel'),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                // The team question is asked and answered
                                // in the chat window; it never renders
                                // inline beneath the workspace.
                                for (final turn in c.turns.where(
                                  (t) =>
                                      (t.id == currentTool?.id &&
                                          t.kind != ViewTurnKind.team) ||
                                      t.kind == ViewTurnKind.result ||
                                      t.kind == ViewTurnKind.comparison,
                                ))
                                  KeyedSubtree(
                                    key: turnAnchors.putIfAbsent(
                                      turn.id,
                                      () => GlobalKey(),
                                    ),
                                    child: _turn(turn),
                                  ),
                                if (attachContext != null &&
                                    attachContext == c.view.activeId)
                                  reading(
                                    ByodPanel(
                                      key: byodAnchor,
                                      matchupId: attachContext!,
                                      onSave: (proposal) {
                                        c.addData(proposal);
                                        setState(() => attachContext = null);
                                      },
                                      onClose: () => setState(
                                        () => attachContext = null,
                                      ),
                                    ),
                                  ),
                                if (c.loading)
                                  reading(
                                    LoadingSurface(
                                      label: c.initialized
                                          ? 'Saved result'
                                          : 'Saved matchups',
                                      height: 156,
                                      layout: c.initialized
                                          ? SkeletonLayout.rows
                                          : SkeletonLayout.cards,
                                      animate: false,
                                      onRetry: c.initialized
                                          ? () {
                                              c.stop();
                                              c.openSaved();
                                            }
                                          : c.init,
                                    ),
                                  ),
                                if (c.error != null)
                                  reading(
                                    Semantics(
                                      liveRegion: true,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            c.error!,
                                            style: context.qlType.body
                                                .copyWith(
                                                  color:
                                                      context.qlScheme.error,
                                                ),
                                          ),
                                          if (!c.initialized)
                                            TextButton(
                                              onPressed: c.init,
                                              child: const Text('Retry'),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                if (c.notice != null ||
                                    c.storageError != null)
                                  reading(
                                    Semantics(
                                      liveRegion: true,
                                      child: Text(
                                        c.notice ?? c.storageError!,
                                        style: context.qlText.bodySmall,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ),
                  Positioned.fill(child: chatDock()),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget chatDock() {
    final last = c.turns.where((turn) => !turn.user).lastOrNull;
    final matchup = c.view.active;
    final scope = matchup != null
        ? '${c.view.team} vs ${matchup.opponent} · W${matchup.week}'
        : c.view.team ?? 'What if';
    void viewResult() {
      closeChat();
      if (last != null) {
        reveal(turnAnchors.putIfAbsent(last.id, () => GlobalKey()));
      }
    }

    void builds() {
      closeChat();
      if (c.view.team != null) {
        saveEditor();
      } else {
        c.start();
      }
    }

    void saved() => toggleSaved();

    return ConversationDock(
      open: chatOpen,
      scope: scope,
      onOpen: openChat,
      onClose: closeChat,
      inputFocus: focus,
      busy: c.loading,
      hasAnswer: last != null || c.error != null,
      trace: last?.text,
      onBuilds: builds,
      onSaved: saved,
      onNew: c.loading ? null : newView,
      builder: (context, full, resize) => Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: QColumn(
                crossAxisAlignment: CrossAxisAlignment.start,
                gap: QSpace.snug,
                children: [
                  if (last != null) ...[
                    for (final turn in c.turns)
                      QColumn(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        gap: QSpace.hair,
                        children: [
                          if (turn.user)
                            Text('YOU', style: context.qlType.kicker),
                          Text(turn.text, style: context.qlType.body),
                        ],
                      ),
                    if (last.kind != ViewTurnKind.text)
                      TextButton.icon(
                        onPressed: viewResult,
                        icon: const Icon(Icons.open_in_full, size: 18),
                        label: const Text('View in page'),
                      ),
                  ] else
                    QWrap(
                      gap: QSpace.tight,
                      lineGap: QSpace.tight,
                      children: [
                        ActionChip(
                          label: const Text(WhatIfWords.startWithTeam),
                          onPressed: startContext,
                        ),
                        ActionChip(
                          label: const Text('Open a saved view'),
                          onPressed: saved,
                        ),
                      ],
                    ),
                  if (c.loading)
                    LoadingLine(
                      label: 'The saved result',
                      style: context.qlType.body,
                    ),
                  if (c.error != null)
                    Text(
                      c.error!,
                      style: context.qlType.body.copyWith(
                        color: context.qlScheme.error,
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: ConversationComposer(
              controller: c.composer,
              focus: focus,
              onSubmit: submit,
              onAttach: attach,
              loading: c.loading,
              onStop: c.initialized ? c.stop : null,
              label: 'Build your What-if view',
              hint: last == null ? 'Start with your team…' : 'Ask a follow-up…',
              inputKey: const ValueKey('what-if-composer'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _turn(ViewTurn turn) {
    if (turn.user) {
      return reading(
        Align(
          alignment: Alignment.centerRight,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 600),
            padding: context.qlSpacing.controlPadding,
            decoration: BoxDecoration(
              color: context.qlChat.surface,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(context.qlShapes.lgInc),
                topRight: Radius.circular(context.qlShapes.lgInc),
                bottomLeft: Radius.circular(context.qlShapes.lgInc),
                bottomRight: Radius.circular(context.qlShapes.xs),
              ),
            ),
            child: Text(turn.text),
          ),
        ),
      );
    }
    final wide =
        turn.kind == ViewTurnKind.result ||
        turn.kind == ViewTurnKind.comparison;
    final content = QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.base,
      children: [
        if (turn.text.isNotEmpty) ...[
          reading(Text(turn.text, style: context.qlText.bodyLarge)),
          // One quiet action in the flow: the turn as plain text.
          reading(
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: ValueKey('copy-turn-${turn.id}'),
                onPressed: () => copyTurn(turn),
                icon: const Icon(Icons.copy_outlined, size: 18),
                label: const Text('Copy'),
              ),
            ),
          ),
        ],
        if (turn.kind == ViewTurnKind.team)
          reading(
            _TeamPicker(
              key: ValueKey(turn.id),
              controller: c,
              turnId: turn.id,
              enabled: c.view.team == null,
            ),
          ),
        if (turn.kind == ViewTurnKind.matchup && c.view.team != null)
          reading(
            turn.matchup == null
                ? _MatchupPicker(controller: c, turnId: turn.id)
                : Text(
                    '${turn.matchup!.label(c.view.team!)} · context selected',
                    style: context.qlText.titleMedium,
                  ),
          ),
        if (turn.kind == ViewTurnKind.draft)
          reading(
            DraftCard(
              key: ValueKey(turn.id),
              controller: c,
              turn: turn,
              onAttach: attach,
            ),
          ),
        if (turn.kind == ViewTurnKind.result)
          for (final id in turn.resultIds)
            ResultResponse(
              owner: c,
              result: c.results.firstWhere((r) => r.id == id),
            ),
        if (turn.kind == ViewTurnKind.comparison)
          ViewComparison(owner: c, ids: turn.resultIds),
      ],
    );
    return wide ? content : reading(content);
  }
}

class _TeamPicker extends StatefulWidget {
  const _TeamPicker({
    super.key,
    required this.controller,
    required this.turnId,
    required this.enabled,
  });
  final WhatIfController controller;
  final String turnId;
  final bool enabled;
  @override
  State<_TeamPicker> createState() => _TeamPickerState();
}

class _TeamPickerState extends State<_TeamPicker> {
  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    if (!widget.enabled) {
      return Text(
        '${c.name(c.view.team!)} · focal team',
        style: context.qlText.titleMedium,
      );
    }
    // No search box: the reader types a team into the chat, where the
    // composer recognises a city or an abbreviation, or taps one here.
    final codes = c.teamNames.keys.toList()..sort();
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.snug,
      children: [
        Text(
          'Type a city or team abbreviation, or choose one.',
          style: context.qlType.caption,
        ),
        QWrap(
          gap: QSpace.tight,
          lineGap: QSpace.tight,
          children: [
            for (final code in codes)
              ActionChip(
                key: ValueKey('team-${widget.turnId}-$code'),
                label: Text(code),
                tooltip: c.name(code),
                onPressed: () => c.chooseTeam(code),
              ),
          ],
        ),
      ],
    );
  }
}

class _MatchupPicker extends StatefulWidget {
  const _MatchupPicker({required this.controller, required this.turnId});
  final WhatIfController controller;
  final String turnId;
  @override
  State<_MatchupPicker> createState() => _MatchupPickerState();
}

class _MatchupPickerState extends State<_MatchupPicker> {
  String? opponent;
  bool drafting = false;
  final week = TextEditingController(text: '2'),
      season = TextEditingController(text: '2026');
  String? error;
  @override
  void dispose() {
    week.dispose();
    season.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.snug,
      children: [
        if (c.teamMatchups.isNotEmpty)
          ToolSurface(
            kind: 'options',
            payload: {
              'id': 'matchup-${widget.turnId}',
              'selectionMode': 'single',
              'options': [
                for (final m in c.teamMatchups)
                  {
                    'id': m.gameId,
                    'label': m.title,
                    'description':
                        'W${m.week} · ${m.season} · published ${snapshotDate(m.issueAt)}',
                  },
              ],
            },
            onAction: (v) {
              final matches = c.teamMatchups.where((m) => m.gameId == v);
              if (matches.isNotEmpty) c.chooseMatchup(matches.first);
            },
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() => drafting = !drafting),
            child: const Text('Draft another matchup →'),
          ),
        ),
        if (drafting) ...[
          DropdownButtonFormField<String>(
            initialValue: opponent,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Opponent'),
            items: [
              for (final code in (c.teamNames.keys.toList()..sort()).where(
                (v) => v != c.view.team,
              ))
                DropdownMenuItem(value: code, child: Text(c.name(code))),
            ],
            onChanged: (v) => setState(() => opponent = v),
          ),
          TextField(
            controller: week,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Week (1–22)'),
          ),
          TextField(
            controller: season,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Season'),
          ),
          if (error != null)
            Text(
              error!,
              style: context.qlType.body.copyWith(
                color: context.qlScheme.error,
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              onPressed: () {
                final w = int.tryParse(week.text),
                    y = int.tryParse(season.text);
                if (opponent == null ||
                    w == null ||
                    w < 1 ||
                    w > 22 ||
                    y == null ||
                    y < 2020 ||
                    y > 2100) {
                  setState(
                    () => error = 'Choose an opponent, week 1–22 and a season from 2020–2100.',
                  );
                  return;
                }
                c.hypothetical(opponent!, w, y);
                setState(() => drafting = false);
              },
              child: const Text('Use this context'),
            ),
          ),
        ],
      ],
    );
  }
}

/// The page's kicker: the plan it belongs to as a badge, then which room
/// this is in 28 characters at most, so on a phone the words sit beside the
/// badge on one line and never push the title down.
class _WhatIfKicker extends StatelessWidget {
  const _WhatIfKicker({this.compact = false});
  final bool compact;
  @override
  Widget build(BuildContext context) => Padding(
    // A plain kicker keeps the header's own gap; only a control takes it.
    padding: EdgeInsets.only(top: compact ? QCompact.headerGap : 0),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: context.qlSpacing.horizontal(QSpace.tight),
      runSpacing: 4,
      children: [
        const QBadge('PRO / MAX'),
        Text(
          'INHERIT · CHANGE · COMPARE',
          style: compact ? QCompact.kicker(context) : context.qlType.kicker,
        ),
      ],
    ),
  );
}
