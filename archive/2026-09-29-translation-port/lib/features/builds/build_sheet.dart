import '../loading/loading_surface.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme.dart';
import '../../widgets/action.dart';
import '../explorer/explorer_bundle.dart';
import '../markets/market_contract.dart';
import '../markets/market_controller.dart';
import '../markets/market_filter_controls.dart';
import 'research_build.dart';
import 'build_controller.dart';
import 'build_readout.dart';

class ResearchBuildSheet extends StatefulWidget {
  const ResearchBuildSheet({
    super.key,
    required this.controller,
    required this.current,
    required this.market,
    required this.onClose,
    required this.onAsk,
    required this.onReadout,
    this.fullScreen = false,
  });
  final ResearchBuildController controller;
  final ExplorerBundle current;
  final MarketFilterController market;
  final VoidCallback onClose;
  final ValueChanged<ResearchBuild> onAsk;
  final void Function(String id, String? compareId) onReadout;
  final bool fullScreen;
  @override
  State<ResearchBuildSheet> createState() => _ResearchBuildSheetState();
}

class _ResearchBuildSheetState extends State<ResearchBuildSheet> {
  late final scroll = ScrollController(
    initialScrollOffset: widget.controller.scrollOffset,
  );
  final name = TextEditingController();
  final nameFocus = FocusNode(debugLabel: 'Build name');
  String? editingId;
  bool pickerBusy = false;
  ResearchBuildController get c => widget.controller;
  @override
  void initState() {
    super.initState();
    scroll.addListener(storeScroll);
  }

  void storeScroll() {
    if (scroll.hasClients) c.scrollOffset = scroll.offset;
  }

  @override
  void dispose() {
    scroll.removeListener(storeScroll);
    scroll.dispose();
    name.dispose();
    nameFocus.dispose();
    super.dispose();
  }

  void receipt(BuildReceipt receipt) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.fromLTRB(16, 0, 16, widget.fullScreen ? 16 : 96),
        content: Text(receipt.message),
        action: receipt.changed
            ? SnackBarAction(
                label: 'Undo',
                onPressed: () {
                  if (!c.undo(receipt)) {
                    message(
                      'The build changed again. Undo is no longer available.',
                    );
                  }
                },
              )
            : null,
      ),
    );
  }

  void message(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
  void change(
    BuildOperation operation, {
    BuildClause? row,
    BuildClauseRole? role,
    String? title,
    bool? archived,
  }) {
    final b = c.active;
    if (b == null) return;
    try {
      final r = c.mutate(
        BuildMutation(
          buildId: b.id,
          owner: c.owner,
          expectedRevision: b.revision,
          idempotencyKey: c.newId('edit'),
          operation: operation,
          clause: row,
          clauseId: row?.id,
          role: role,
          name: title,
          archived: archived,
        ),
      );
      if (operation != BuildOperation.rename) receipt(r);
    } on BuildConflict catch (e) {
      message(e.message);
    }
  }

  Future<void> pick({
    BuildClause? replacing,
    BuildClauseRole role = BuildClauseRole.outcome,
  }) async {
    if (pickerBusy) return;
    if (c.active == null) c.create(name: widget.current.title);
    final b = c.active!;
    setState(() => pickerBusy = true);
    MarketFilterController? picker;
    try {
      final snapshot =
          replacing?.snapshot ?? BuildSnapshot.fromBundle(widget.current);
      final bundle = await c.repository.load(
        snapshot.gameId,
        expectedDigest: snapshot.digest,
      );
      if (!mounted || c.owner != b.owner || c.find(b.id) == null) return;
      picker = MarketFilterController()..bind(bundle);
      picker.population = await c.loadPopulation(snapshot);
      if (!mounted || c.owner != b.owner) return;
      if (bundle.snapshotKey == widget.market.bundle?.snapshotKey &&
          widget.market.catalog != null) {
        picker.acceptCatalog(widget.market.catalog!);
      }
      picker.replaceDraft(replacing == null ? [] : [replacing.market]);
      final editor = picker;
      final selected = await Navigator.push<List<MarketClause>>(
        context,
        quantlayRoute<List<MarketClause>>(
          context,
          pattern: QuantlayTransition.detail,
          builder: (context) => Scaffold(
            appBar: AppBar(
              title: Text(
                replacing == null ? 'Add to ${b.name}' : 'Edit outcome',
              ),
            ),
            body: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: MarketPicker(
                      controller: editor,
                      buildPicker: true,
                      single: replacing != null,
                      initialClause: replacing?.market,
                      onCancel: () => Navigator.pop(context),
                      onApply: () =>
                          Navigator.pop(context, editor.draftClauses),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      if (!mounted || selected == null || selected.isEmpty) return;
      if (c.find(b.id)?.revision != b.revision || c.owner != b.owner) {
        message(
          'This build changed while the picker was open. Review it before adding the outcome.',
        );
        return;
      }
      if (replacing != null && selected.length != 1) {
        message('Choose one replacement outcome.');
        return;
      }
      for (final selection in selected) {
        final now = c.find(b.id)!;
        final row = BuildClause.fromMarket(
          replacing?.id ?? c.newId('outcome'),
          snapshot,
          selection,
          role: replacing?.role ?? role,
        );
        receipt(
          c.mutate(
            BuildMutation(
              buildId: b.id,
              owner: b.owner,
              expectedRevision: now.revision,
              idempotencyKey: c.newId('pick'),
              operation: replacing == null
                  ? BuildOperation.add
                  : BuildOperation.replace,
              clause: row,
              clauseId: replacing?.id,
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        message(
          'The saved outcome picker is unavailable. Your build has been kept.',
        );
      }
    } finally {
      picker?.dispose();
      if (mounted) setState(() => pickerBusy = false);
    }
  }

  Future<void> compare(ResearchBuild b) async {
    final choices = c.visible.where((v) => v.id != b.id).toList();
    final selected = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Compare with'),
        children: [
          for (final other in choices)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, other.id),
              child: Text(other.name),
            ),
          if (choices.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('Create or duplicate another build first.'),
            ),
        ],
      ),
    );
    if (selected == null || !mounted) return;
    final a = c.find(b.id), other = c.find(selected);
    if (a == null || other == null) return;
    await c.evaluate(a.id, a.revision);
    if (c.find(other.id)?.revision == other.revision) {
      await c.evaluate(other.id, other.revision);
    }
    if (mounted) widget.onReadout(b.id, selected);
  }

  void library() => showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      child: SizedBox(
        width: 500,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .8,
          ),
          child: ListenableBuilder(
            listenable: c,
            builder: (context, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Saved builds · On this device',
                          style: context.qlText.titleMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close saved builds',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: Builder(
                    builder: (_) {
                      // Rows are built as they scroll in, never all at once.
                      final builds = c.builds;
                      return ListView.builder(
                        shrinkWrap: true,
                        itemCount: builds.length,
                        itemBuilder: (_, i) {
                          final b = builds[i];
                          return ListTile(
                            title: Text(b.name),
                            subtitle: Text(
                              'Revision ${b.revision}${b.archived ? ' · Archived' : ''}',
                            ),
                            onTap: () {
                              c.select(b.id);
                              Navigator.pop(context);
                            },
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final b = c.active;
      if (editingId != b?.id || (!nameFocus.hasFocus && name.text != b?.name)) {
        editingId = b?.id;
        name.text = b?.name ?? '';
      }
      final evaluation = b == null ? null : c.results[b.id];
      final saved = b?.savedEvaluation;
      final evaluating = b != null && c.evaluating[b.id] == b.revision;
      return Semantics(
        explicitChildNodes: true,
        namesRoute: widget.fullScreen,
        scopesRoute: widget.fullScreen,
        label: 'Your builds',
        child: Material(
          color: context.qlScheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: widget.fullScreen
                ? BorderRadius.zero
                : const BorderRadius.horizontal(right: Radius.circular(16)),
            side: BorderSide(color: context.qlScheme.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
            },
            child: FocusTraversalGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 12, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Your builds',
                            style: context.qlText.headlineSmall,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close builds',
                          onPressed: widget.onClose,
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                        key: const ValueKey('builds-scroll'),
                        controller: scroll,
                        padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 720),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: 22,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: DropdownButtonFormField<String>(
                                        key: ValueKey(
                                          'build-picker-${c.activeId}',
                                        ),
                                        initialValue: c.activeId,
                                        isExpanded: true,
                                        decoration: InputDecoration(
                                          labelText:
                                              'Builds · ${c.builds.length}',
                                        ),
                                        items: [
                                          for (final build in c.builds)
                                            DropdownMenuItem(
                                              value: build.id,
                                              child: Text(
                                                build.name,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                        ],
                                        onChanged: (id) {
                                          if (id != null) c.select(id);
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    TextButton.icon(
                                      onPressed: () => receipt(c.create()),
                                      icon: const Icon(Icons.add),
                                      label: const Text('New'),
                                    ),
                                  ],
                                ),
                                if (b == null) ...[
                                  Text(
                                    'Bring your research together.',
                                    style: context.qlText.headlineMedium,
                                  ),
                                  const Text(
                                    'Add outcomes from a game or player, then count the worlds where they happen together.',
                                  ),
                                  FilledButton.icon(
                                    onPressed: pickerBusy ? null : pick,
                                    icon: const Icon(Icons.add),
                                    label: const Text('Add an outcome'),
                                  ),
                                ] else ...[
                                  TextField(
                                    key: const ValueKey('build-name'),
                                    focusNode: nameFocus,
                                    controller: name,
                                    maxLength: 100,
                                    decoration: const InputDecoration(
                                      labelText: 'Build name',
                                      counterText: '',
                                    ),
                                    onChanged: (v) {
                                      if (v.trim().isNotEmpty &&
                                          v.trim() != c.active?.name) {
                                        change(BuildOperation.rename, title: v);
                                      }
                                    },
                                  ),
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${b.clauses.isEmpty ? widget.current.title : b.clauses.map((v) => v.snapshot.title).toSet().join(' · ')}\nRevision ${b.revision} · On this device',
                                          style: context.qlText.labelSmall,
                                        ),
                                      ),
                                      PopupMenuButton<String>(
                                        tooltip: 'Build actions',
                                        onSelected: (value) {
                                          if (value == 'duplicate') {
                                            receipt(
                                              c.duplicate(b.id, b.revision),
                                            );
                                          }
                                          if (value == 'compare') compare(b);
                                          if (value == 'archive') {
                                            change(
                                              BuildOperation.archive,
                                              archived: !b.archived,
                                            );
                                          }
                                          if (value == 'saved') library();
                                        },
                                        itemBuilder: (_) => [
                                          const PopupMenuItem(
                                            value: 'duplicate',
                                            child: Text('Duplicate'),
                                          ),
                                          const PopupMenuItem(
                                            value: 'compare',
                                            child: Text('Compare two builds'),
                                          ),
                                          PopupMenuItem(
                                            value: 'archive',
                                            child: Text(
                                              b.archived
                                                  ? 'Restore build'
                                                  : 'Archive build',
                                            ),
                                          ),
                                          const PopupMenuItem(
                                            value: 'saved',
                                            child: Text('Saved builds'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  section(
                                    'OUTCOMES · ALL TOGETHER',
                                    b.outcomes,
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: pickerBusy ? null : pick,
                                    icon: const Icon(Icons.add),
                                    label: const Text('Add outcome'),
                                  ),
                                  const Divider(height: 1),
                                  section('GIVEN · IN THESE WORLDS', b.given),
                                  if (b.given.isEmpty)
                                    Text(
                                      'Optional. A condition changes which worlds are counted.',
                                      style: context.qlText.bodySmall,
                                    ),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: TextButton.icon(
                                      onPressed: pickerBusy
                                          ? null
                                          : () => pick(
                                              role: BuildClauseRole.given,
                                            ),
                                      icon: const Icon(Icons.add),
                                      label: const Text('Add condition'),
                                    ),
                                  ),
                                  if (b.evidence.isNotEmpty)
                                    ExpansionTile(
                                      tilePadding: EdgeInsets.zero,
                                      title: const Text('Supporting evidence'),
                                      children: [
                                        for (final evidence in b.evidence)
                                          ListTile(
                                            title: Text('${evidence['label']}'),
                                            subtitle: Text(
                                              '${evidence['source']}',
                                            ),
                                          ),
                                        const Text(
                                          'Evidence supports the research. It is not counted as an outcome.',
                                        ),
                                      ],
                                    ),
                                  const Divider(height: 1),
                                  Semantics(
                                    liveRegion: true,
                                    child: Text(
                                      evaluating
                                          ? 'Evaluating…'
                                          : b.changed
                                          ? 'Changed since evaluation'
                                          : saved != null
                                          ? 'Evaluated · revision ${saved['revision']}'
                                          : 'Ready to evaluate',
                                      style: context.qlText.labelMedium,
                                    ),
                                  ),
                                  if (saved != null) ...[
                                    if (b.changed)
                                      const Text(
                                        'Previous result — recalculate to include your changes.',
                                      ),
                                    Text(
                                      b.given.isEmpty
                                          ? 'Chance all outcomes happen'
                                          : 'Chance of the outcomes, given these conditions',
                                      style: context.qlText.bodyMedium,
                                    ),
                                    Text(
                                      saved['chance'] is num
                                          ? '${((saved['chance'] as num) * 100).toStringAsFixed(1)}%'
                                          : 'Unavailable',
                                      style: context.qlText.displaySmall
                                          ?.copyWith(
                                            color: context.qlColors.simulation,
                                          ),
                                    ),
                                    Text(
                                      saved['reason'] as String? ??
                                          '${grouped(saved['count'] as int? ?? 0)} of ${grouped(saved['denominator'] as int? ?? 0)} eligible worlds match.',
                                    ),
                                    if (saved['basis'] != null)
                                      Text(
                                        '${saved['basis']}',
                                        style: context.qlText.labelSmall,
                                      ),
                                    for (final note
                                        in saved['notes'] as List? ?? [])
                                      Text(
                                        '$note',
                                        style: context.qlText.bodySmall,
                                      ),
                                    if (evaluation != null && !b.changed) ...[
                                      BuildProgressionChart(
                                        evaluation: evaluation,
                                      ),
                                      TextButton.icon(
                                        onPressed: () =>
                                            widget.onReadout(b.id, null),
                                        icon: const Icon(Icons.arrow_outward),
                                        label: const Text(
                                          'Readout, charts & paths',
                                        ),
                                      ),
                                    ],
                                  ] else
                                    const Text(
                                      'Evaluate when your outcomes are ready.',
                                    ),
                                  if (pickerBusy)
                                    const LoadingSurface(
                                      label: 'Saved view',
                                      height: 128,
                                    ),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      FilledButton(
                                        onPressed:
                                            evaluating || b.outcomes.isEmpty
                                            ? null
                                            : () =>
                                                  c.evaluate(b.id, b.revision),
                                        child: Text(
                                          saved == null
                                              ? 'Evaluate'
                                              : 'Recalculate',
                                        ),
                                      ),
                                      QAction(
                                        role: QActionRole.ask,
                                        onPressed: () => widget.onAsk(b),
                                        icon: Icons.chat_bubble_outline,
                                        label: 'Ask Quantlay',
                                      ),
                                    ],
                                  ),
                                ],
                                if (c.persistenceError != null) ...[
                                  Text(
                                    c.persistenceError!,
                                    style: context.qlText.bodySmall,
                                  ),
                                  TextButton(
                                    onPressed: c.retrySave,
                                    child: const Text('Retry saving'),
                                  ),
                                ],
                                Text(
                                  'Drafts stay on this device. No cross-device sync is connected.',
                                  style: context.qlText.labelSmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
  Widget section(String title, List<BuildClause> rows) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      Text(title, style: context.qlText.labelSmall),
      for (final (i, row) in rows.indexed)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            if (i > 0)
              Text(
                'AND',
                style: context.qlText.labelSmall?.copyWith(
                  color: context.qlColors.simulation,
                ),
              ),
            Text(row.definition.label, style: context.qlText.titleMedium),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton(
                  onPressed: () => change(
                    BuildOperation.setRole,
                    row: row,
                    role: row.role == BuildClauseRole.outcome
                        ? BuildClauseRole.given
                        : BuildClauseRole.outcome,
                  ),
                  child: Text(
                    row.role == BuildClauseRole.outcome
                        ? 'Use as condition'
                        : 'Use as outcome',
                  ),
                ),
                IconButton(
                  tooltip: 'Edit ${row.definition.label}',
                  onPressed: pickerBusy ? null : () => pick(replacing: row),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                ),
                IconButton(
                  tooltip: 'Remove ${row.definition.label}',
                  onPressed: () => change(BuildOperation.remove, row: row),
                  icon: const Icon(Icons.close, size: 18),
                ),
              ],
            ),
            const Divider(height: 1),
          ],
        ),
      if (rows.isEmpty && title.startsWith('OUTCOMES'))
        const Text('No outcomes yet.'),
    ],
  );
}
