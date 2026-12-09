import '../../widgets/reveal_expansion.dart';
import '../loading/loading_surface.dart';
import 'recorded_threshold.dart';
import '../../layout/adaptation.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme.dart';
import '../../widgets/tactile_finish.dart';
import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_controller.dart';
import '../explorer/odds.dart';
import 'market_contract.dart';
import 'market_controller.dart';
import 'mobile_question_panel.dart';
import '../state/market_words.dart';

class MarketFilterControls extends StatefulWidget {
  const MarketFilterControls({
    super.key,
    required this.explorer,
    required this.onResults,
    this.onContentChanged,
    this.onBuild,
    this.answerAnchor,
    this.pill = false,
    this.frame,
  });
  final VoidCallback? onBuild;
  final Widget Function(Widget)? answerAnchor;
  /// Desktop: the three verbs as one segmented pill instead of three boxes.
  final bool pill;
  /// Desktop: places the verbs and the editor (null when closed and clean)
  /// inside the panel they operate on, instead of stacking them here.
  final Widget Function(BuildContext context, Widget actions, Widget? editor)? frame;
  final ExplorerController explorer;
  final VoidCallback onResults;
  final VoidCallback? onContentChanged;
  @override
  State<MarketFilterControls> createState() => MarketFilterControlsState();
}

class MarketFilterControlsState extends State<MarketFilterControls> {
  bool editing = false, modalEditing = false;
  BuildContext? pickerContext;
  String? snapshotKey;
  final opener = FocusNode(debugLabel: 'Market filters');
  @override
  void dispose() {
    opener.dispose();
    super.dispose();
  }

  void changed(VoidCallback update) {
    setState(update);
    widget.onContentChanged?.call();
  }

  void closeEditor() {
    if (modalEditing && pickerContext?.mounted == true) {
      Navigator.of(pickerContext!).pop(false);
    } else {
      changed(() => editing = false);
    }
  }

  Future<void> edit() async {
    final c = widget.explorer, m = c.market;
    m.openDraft();
    if (!m.hasApplied && !m.dirty) {
      if (MarketDefinition.forQuestion(c.bundle!, c.question) case final d?) {
        m.putDraft(MarketClause(id: m.newRowId, definition: d));
      }
    }
    final focused = QuantlayPresentation.of(context).focusedDetail;
    changed(() {
      editing = true;
      modalEditing = focused;
    });
    if (!focused) return;
    final applied = QuantlayPresentation.of(context).compact
        ? await showModalBottomSheet<bool>(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            showDragHandle: true,
            builder: (routeContext) {
              pickerContext = routeContext;
              return FractionallySizedBox(
                heightFactor: .9,
                child: CallbackShortcuts(
                  bindings: {
                    const SingleActivator(LogicalKeyboardKey.escape): () =>
                        Navigator.pop(routeContext, false),
                  },
                  child: Focus(
                    autofocus: true,
                    child: SafeArea(
                      top: false,
                      child: SingleChildScrollView(
                        key: const ValueKey('focused-market-picker'),
                        padding: EdgeInsets.fromLTRB(
                          16,
                          0,
                          16,
                          16 + MediaQuery.viewInsetsOf(routeContext).bottom,
                        ),
                        child: MarketPicker(
                          controller: m,
                          onCancel: () => Navigator.pop(routeContext, false),
                          onApply: () async {
                            if (await m.applyAsync() && routeContext.mounted) {
                              Navigator.pop(routeContext, true);
                            }
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          )
        : await Navigator.of(context).push<bool>(
            quantlayRoute<bool>(
              context,
              builder: (routeContext) {
                pickerContext = routeContext;
                return CallbackShortcuts(
                  bindings: {
                    const SingleActivator(LogicalKeyboardKey.escape): () =>
                        Navigator.pop(routeContext, false),
                  },
                  child: Focus(
                    autofocus: true,
                    child: Scaffold(
                      appBar: AppBar(
                        automaticallyImplyLeading: false,
                        title: const Text('Market filters'),
                        actions: [
                          IconButton(
                            tooltip: 'Close filters',
                            onPressed: () => Navigator.pop(routeContext, false),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                      body: SafeArea(
                        top: false,
                        child: SingleChildScrollView(
                          key: const ValueKey('focused-market-picker'),
                          padding: const EdgeInsets.all(16),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 720),
                              child: MarketPicker(
                                controller: m,
                                onCancel: () =>
                                    Navigator.pop(routeContext, false),
                                onApply: () async {
                                  if (await m.applyAsync() &&
                                      routeContext.mounted) {
                                    Navigator.pop(routeContext, true);
                                  }
                                },
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          );
    pickerContext = null;
    if (!mounted) return;
    changed(() {
      editing = false;
      modalEditing = false;
    });
    opener.requestFocus();
    if (applied == true) widget.onResults();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.explorer, m = c.market;
    if (snapshotKey != c.bundle?.snapshotKey) {
      snapshotKey = c.bundle?.snapshotKey;
      editing = false;
    }
    final clauses = m.applied?.clauses ?? const <MarketClause>[];
    if (QuantlayPresentation.of(context).compact) {
      return MobileQuestionPanel(
        controller: c,
        onView: widget.onResults,
        onBuild: widget.onBuild,
        onFilters: edit,
        filterFocus: opener,
        answerAnchor: widget.answerAnchor,
      );
    }
    final viewLabel = c.hasFilter
        ? MarketWords.viewMatches
        : MarketWords.viewAllGames;
    final canBuild = c.hasFilter && c.fullCount > 0 && widget.onBuild != null;
    final filtersLabel = MarketWords.filters(clauses.length);
    final Widget actions = widget.pill
        // One pill, three verbs: the strong segment is the open editor.
        ? Focus(
            focusNode: opener,
            skipTraversal: true,
            child: TactileSegmentedButton<int>(
              key: const ValueKey('finding-actions'),
              showSelectedIcon: false,
              emptySelectionAllowed: true,
              selected: {if (editing) 2},
              segments: [
                ButtonSegment(
                  value: 0,
                  label: Text(viewLabel, key: const ValueKey('finding-view-matches')),
                ),
                ButtonSegment(
                  value: 1,
                  enabled: canBuild,
                  label: const Text('Add to build'),
                ),
                ButtonSegment(value: 2, label: Text(filtersLabel)),
              ],
              onSelectionChanged: (s) {
                if (s.isEmpty) {
                  closeEditor();
                  return;
                }
                switch (s.single) {
                  case 0:
                    widget.onResults();
                  case 1:
                    widget.onBuild?.call();
                  case 2:
                    editing ? closeEditor() : edit();
                }
              },
            ),
          )
        : Wrap(
            key: const ValueKey('finding-actions'),
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton(
                key: const ValueKey('finding-view-matches'),
                onPressed: widget.onResults,
                child: Text(viewLabel),
              ),
              OutlinedButton(
                onPressed: canBuild ? widget.onBuild : null,
                child: const Text('Add to build'),
              ),
              OutlinedButton(
                focusNode: opener,
                onPressed: editing ? closeEditor : edit,
                child: Text(filtersLabel),
              ),
            ],
          );
    final editorParts = <Widget>[
      if (m.dirty && !editing)
        Text('Unapplied draft', style: context.qlText.labelSmall),
      if (editing && !modalEditing)
        MarketPicker(
          key: ValueKey(snapshotKey),
          controller: m,
          onContentChanged: widget.onContentChanged,
          onCancel: () => changed(() => editing = false),
          onApply: () async {
            if (!await m.applyAsync() || !mounted) return;
            changed(() => editing = false);
            widget.onResults();
          },
        ),
    ];
    final editor = editorParts.isEmpty
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: editorParts,
          );
    if (widget.frame != null) return widget.frame!(context, actions, editor);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [actions, ?editor],
    );
  }
}

class MarketPicker extends StatefulWidget {
  const MarketPicker({
    super.key,
    required this.controller,
    required this.onApply,
    required this.onCancel,
    this.onContentChanged,
    this.buildPicker = false,
    this.single = false,
    this.initialClause,
  });
  final bool buildPicker, single;
  final MarketClause? initialClause;
  final MarketFilterController controller;
  final VoidCallback onApply, onCancel;
  final VoidCallback? onContentChanged;
  @override
  State<MarketPicker> createState() => _MarketPickerState();
}

class _MarketPickerState extends State<MarketPicker> {
  void changed(VoidCallback update) {
    setState(update);
    widget.onContentChanged?.call();
  }

  bool custom = false;
  MarketPeriod period = MarketPeriod.fullGame;
  MarketFamily family = MarketFamily.total;
  MarketComparator comparator = MarketComparator.over;
  String entity = 'G', species = 'TOTAL';
  String? editingId;
  late final line = TextEditingController(
    text: marketNumber(widget.controller.bundle!.sourceLine),
  );
  @override
  void dispose() {
    line.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final c = widget.initialClause;
    if (c != null) {
      final d = c.definition;
      custom = c.custom;
      editingId = c.id;
      family = d.family;
      period = d.period;
      entity = d.entity;
      species = d.species;
      comparator = d.comparator;
      line.text = d.line == null ? '' : marketNumber(d.line!);
    } else if (widget.buildPicker) {
      custom = true;
    }
    // Its sportsbook offers are a list of the book's own contracts: on a
    // phone, opening it is what reads their prices.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.controller.wantPrices();
    });
  }

  void resetFamily(MarketFamily next) {
    family = next;
    entity = family == MarketFamily.total ? 'G' : 'H';
    species = switch (family) {
      MarketFamily.total => 'TOTAL',
      MarketFamily.teamTotal => 'TEAM_TOTAL',
      MarketFamily.winner => 'MONEYLINE',
      MarketFamily.spread => 'SPREAD',
      MarketFamily.player => 'RECEIVING_YARDS',
      MarketFamily.touchdown => 'ANYTIME_TD',
    };
    comparator = family == MarketFamily.winner
        ? MarketComparator.wins
        : family == MarketFamily.touchdown
        ? MarketComparator.atLeast
        : MarketComparator.over;
    line.text = family == MarketFamily.total
        ? marketNumber(widget.controller.bundle!.sourceLine)
        : family == MarketFamily.touchdown
        ? '1'
        : '';
    if (family == MarketFamily.player || family == MarketFamily.touchdown) {
      period = MarketPeriod.fullGame;
      entity = playerChoices.firstOrNull ?? '';
      species =
          widget.controller.population?.measures.values
              .where(
                (m) =>
                    m.entity == entity &&
                    (family == MarketFamily.touchdown
                        ? m.species == 'ANYTIME_TD'
                        : m.species != 'ANYTIME_TD'),
              )
              .firstOrNull
              ?.species ??
          species;
    }
  }

  List<String> get playerChoices =>
      (widget.controller.population?.measures.values
                .where(
                  (m) =>
                      !{'G', 'H', 'A'}.contains(m.entity) &&
                      (family == MarketFamily.touchdown
                          ? m.species == 'ANYTIME_TD'
                          : m.species != 'ANYTIME_TD'),
                )
                .map((m) => m.entity)
                .toSet()
                .toList() ??
            [])
        ..sort((a, b) => subject(a).compareTo(subject(b)));
  String subject(String id) {
    final m = widget.controller, b = m.bundle!;
    return switch (id) {
      'G' => 'Game',
      'H' => b.homeCode,
      'A' => b.awayCode,
      _ => (m.population?.identities[id] as Map?)?['name'] as String? ?? id,
    };
  }

  MarketDefinition get definition => MarketDefinition(
    gameId: widget.controller.bundle!.member.gameId,
    family: family,
    period: period,
    entity: entity,
    subject: subject(entity),
    species: species,
    comparator: comparator,
    line: comparator == MarketComparator.wins
        ? null
        : double.tryParse(line.text),
  );
  void editRow(MarketClause clause) => changed(() {
    final d = clause.definition;
    custom = clause.custom;
    editingId = clause.id;
    family = d.family;
    period = d.period;
    entity = d.entity;
    species = d.species;
    comparator = d.comparator;
    line.text = d.line == null ? '' : marketNumber(d.line!);
  });
  RecordedThresholdScale get thresholdScale => RecordedThresholdScale(
    widget.controller.population!,
    definition,
    offers: widget.controller.catalog?.offers ?? const [],
  );
  bool get canAddCondition =>
      editingId != null ||
      widget.controller.draft?.join != MarketJoin.without ||
      widget.controller.draftClauses.length < 2;
  void add(MarketDefinition d, {MarketOffer? offer, MarketQuote? quote}) {
    if (!canAddCondition) return;
    widget.controller.putDraft(
      MarketClause(
        id:
            editingId ??
            (widget.single
                ? widget.controller.draftClauses.firstOrNull?.id
                : null) ??
            widget.controller.newRowId,
        definition: d,
        offer: offer,
        quote: quote,
      ),
    );
    changed(() => editingId = null);
  }

  Widget choice<T>(
    String label,
    T value,
    List<T> values,
    String Function(T) name,
    ValueChanged<T> onChange,
  ) => DropdownButtonFormField<T>(
    key: ValueKey('$label:$value:${values.length}'),
    initialValue: values.contains(value) ? value : null,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final v in values)
        DropdownMenuItem(
          value: v,
          child: Text(name(v), overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: values.isEmpty
        ? null
        : (v) {
            if (v != null) changed(() => onChange(v));
          },
  );
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final m = widget.controller, b = m.bundle!, p = m.population;
      final preview = m.preview;
      return Container(
        key: const ValueKey('market-picker'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.qlScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(QuantlaySurfaces.cardRadius),
          border: Border.all(color: context.qlScheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.buildPicker
                        ? 'Choose an outcome'
                        : 'Edit matching games',
                    style: context.qlText.titleLarge,
                  ),
                ),
                IconButton(
                  onPressed: widget.onCancel,
                  tooltip: widget.buildPicker
                      ? 'Cancel outcome'
                      : 'Close filters · keep draft',
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Text(
              widget.buildPicker
                  ? 'Choose an exact event for the build. Your game filters stay in place.'
                  : 'Draft · the chart keeps your applied selection until you show matching games.',
              style: context.qlText.bodySmall,
            ),
            if (m.draft?.population != null)
              Text(
                'Among ${m.draft!.population!.label}',
                style: context.qlText.bodySmall,
              ),
            for (final (i, c) in m.draftClauses.indexed)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (i > 0)
                    Text(m.draft!.connector, style: context.qlText.labelSmall),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          c.definition.label,
                          style: context.qlText.bodyMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Edit condition ${i + 1}',
                        onPressed: () => editRow(c),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                      ),
                      IconButton(
                        tooltip: 'Remove condition ${i + 1}',
                        onPressed: () => m.removeDraft(c.id),
                        icon: const Icon(Icons.close, size: 18),
                      ),
                    ],
                  ),
                ],
              ),
            if (m.loading)
              LoadingSurface(
                label: 'Saved questions',
                height: 144,
                onRetry: m.load,
              ),
            if (m.error != null) ...[
              Text(m.error!),
              TextButton(
                onPressed: m.load,
                child: const Text('Retry population'),
              ),
            ],
            if (p != null) ...[
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('Sportsbook offers'),
                    selected: !custom,
                    onSelected: (_) => changed(() => custom = false),
                  ),
                  ChoiceChip(
                    label: const Text('Custom question'),
                    selected: custom,
                    onSelected: (_) => changed(() => custom = true),
                  ),
                  if (editingId != null && !widget.single)
                    TextButton(
                      onPressed: () => changed(() => editingId = null),
                      child: const Text('Add a separate condition'),
                    ),
                ],
              ),
              if (!custom && (m.catalog?.offers.isEmpty ?? true)) ...[
                Text(
                  'No verified sportsbook catalog is connected for this game.',
                  style: context.qlText.bodyMedium,
                ),
                Text(
                  'Saved reference lines have no verified book, price time or complete settlement terms. You can explore the retained games with a custom question.',
                  style: context.qlText.bodySmall,
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => changed(() => custom = true),
                    child: const Text('Build a custom question'),
                  ),
                ),
              ] else if (!custom)
                ...offered(context),
              if (custom) ...[
                Text(
                  'Custom question · no quoted price',
                  style: context.qlText.labelMedium,
                ),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth >= 480
                        ? (constraints.maxWidth - 12) / 2
                        : constraints.maxWidth;
                    final players =
                        family == MarketFamily.player ||
                        family == MarketFamily.touchdown;
                    final subjects = family == MarketFamily.total
                        ? ['G']
                        : players
                        ? playerChoices
                        : ['A', 'H'];
                    final measures = players
                        ? p.measures.values
                              .where(
                                (v) =>
                                    v.entity == entity &&
                                    (family == MarketFamily.touchdown
                                        ? v.species == 'ANYTIME_TD'
                                        : {
                                            'RECEIVING_YARDS',
                                            'RECEPTIONS',
                                            'RUSH_YARDS',
                                            'PASS_YARDS',
                                          }.contains(v.species)),
                              )
                              .map((v) => v.species)
                              .toList()
                        : [species];
                    return Wrap(
                      spacing: 12,
                      runSpacing: 14,
                      children: [
                        SizedBox(
                          width: width,
                          child: choice(
                            'Scope',
                            period,
                            players
                                ? [MarketPeriod.fullGame]
                                : MarketPeriod.values,
                            periodLabel,
                            (v) => period = v,
                          ),
                        ),
                        SizedBox(
                          width: width,
                          child: choice(
                            'Family',
                            family,
                            MarketFamily.values,
                            familyLabel,
                            resetFamily,
                          ),
                        ),
                        if (family != MarketFamily.total)
                          SizedBox(
                            width: width,
                            child: choice(
                              'Subject',
                              entity,
                              subjects,
                              subject,
                              (v) {
                                entity = v;
                                if (players &&
                                    !p.measures.containsKey(
                                      '$species:$entity',
                                    )) {
                                  species = p.measures.values
                                      .where(
                                        (x) =>
                                            x.entity == entity &&
                                            (family == MarketFamily.touchdown
                                                ? x.species == 'ANYTIME_TD'
                                                : x.species != 'ANYTIME_TD'),
                                      )
                                      .first
                                      .species;
                                }
                              },
                            ),
                          ),
                        if (players)
                          SizedBox(
                            width: width,
                            child: choice(
                              'Measure',
                              species,
                              measures,
                              measureLabel,
                              (v) => species = v,
                            ),
                          ),
                        if (family != MarketFamily.winner)
                          SizedBox(
                            width: width,
                            child: choice(
                              'Outcome',
                              comparator,
                              family == MarketFamily.touchdown
                                  ? [
                                      MarketComparator.atLeast,
                                      MarketComparator.equals,
                                    ]
                                  : MarketComparator.values
                                        .where(
                                          (v) => v != MarketComparator.wins,
                                        )
                                        .toList(),
                              comparatorLabel,
                              (v) => comparator = v,
                            ),
                          ),
                        if (family != MarketFamily.winner)
                          SizedBox(
                            width: width,
                            child: TextField(
                              controller: line,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  ),
                              decoration: InputDecoration(
                                labelText: 'Custom threshold',
                                errorText: line.text.isEmpty
                                    ? null
                                    : thresholdScale.error(
                                        double.tryParse(line.text),
                                      ),
                              ),
                              onChanged: (_) => changed(() {}),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                if (family != MarketFamily.winner)
                  RecordedThresholdControl(
                    scale: thresholdScale,
                    value: double.tryParse(line.text),
                    onChanged: (value) =>
                        changed(() => line.text = marketNumber(value)),
                  ),
                if (family == MarketFamily.touchdown)
                  Text(
                    'A final simulated scorer indicator (0 or 1). This does not establish a sportsbook’s scorer or participation rules.',
                    style: context.qlText.bodySmall,
                  ),
                if (p.unavailable(definition) case final String reason)
                  Text(reason, style: context.qlText.bodySmall),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed:
                        canAddCondition &&
                            p.unavailable(definition) == null &&
                            (family == MarketFamily.winner ||
                                thresholdScale.contains(definition.line))
                        ? () => add(definition)
                        : null,
                    icon: Icon(
                      editingId == null ? Icons.add : Icons.check,
                      size: 18,
                    ),
                    label: Text(
                      editingId == null ? 'Add condition' : 'Replace condition',
                    ),
                  ),
                ),
                if (p.references.any(
                  (r) => r['species'] == species && r['entity'] == entity,
                ))
                  QExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Saved reference lines'),
                    subtitle: const Text(
                      'Archived definitions · not current offers',
                    ),
                    children: [
                      for (final r in p.references.where(
                        (r) => r['species'] == species && r['entity'] == entity,
                      ))
                        ListTile(
                          title: Text(
                            '${r['side']} ${marketNumber(r['line'] as num)}',
                          ),
                          subtitle: Text(
                            'From the saved source · ${b.dateLabel} forecast; quote time unknown',
                          ),
                          trailing: TextButton(
                            onPressed: () => changed(
                              () => line.text = marketNumber(r['line'] as num),
                            ),
                            child: const Text('Use threshold'),
                          ),
                        ),
                    ],
                  ),
              ],
            ],
            if (!widget.buildPicker && p != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  preview == null
                      ? 'Calculating this draft from the saved games…'
                      : 'Draft preview · ${grouped(preview.count)} of ${grouped(preview.denominator)} eligible games match${preview.chance == null ? '' : ' · ${(preview.chance! * 100).toStringAsFixed(1)}%'}',
                  style: context.qlText.labelMedium,
                ),
              ),
            if (preview?.limitation != null)
              Text(preview!.limitation!, style: context.qlText.bodySmall),
            if (m.draftError != null)
              Text(m.draftError!, style: context.qlText.bodySmall),
            Wrap(
              spacing: 10,
              runSpacing: 6,
              children: [
                FilledButton(
                  onPressed:
                      m.canApply &&
                          (!widget.buildPicker || m.draftClauses.isNotEmpty)
                      ? widget.onApply
                      : null,
                  child: Text(
                    widget.buildPicker ? 'Use in build' : 'Show matching games',
                  ),
                ),
                TextButton(
                  onPressed: m.dirty ? m.discardDraft : null,
                  child: const Text('Discard draft'),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );

  List<Widget> offered(BuildContext context) {
    final m = widget.controller, catalog = m.catalog!;
    final periods = catalog.offers
        .map((o) => o.definition.period)
        .toSet()
        .toList();
    if (!periods.contains(period) && periods.isNotEmpty) period = periods.first;
    final inPeriod = catalog.offers
        .where((o) => o.definition.period == period)
        .toList();
    final families = inPeriod.map((o) => o.definition.family).toSet().toList();
    if (!families.contains(family) && families.isNotEmpty) {
      family = families.first;
    }
    final inFamily = inPeriod
        .where((o) => o.definition.family == family)
        .toList();
    final subjects = inFamily.map((o) => o.definition.entity).toSet().toList();
    if (!subjects.contains(entity) && subjects.isNotEmpty) {
      entity = subjects.first;
    }
    final inSubject = inFamily
        .where((o) => o.definition.entity == entity)
        .toList();
    final measures = inSubject
        .map((o) => o.definition.species)
        .toSet()
        .toList();
    if (!measures.contains(species) && measures.isNotEmpty) {
      species = measures.first;
    }
    final offers = inSubject
        .where((o) => o.definition.species == species)
        .toList();
    final groups = <String, List<MarketOffer>>{};
    for (final o in offers) {
      groups.putIfAbsent(o.definition.identity, () => []).add(o);
    }
    return [
      if (m.pendingCatalog != null)
        TextButton.icon(
          onPressed: m.refreshCatalog,
          icon: const Icon(Icons.refresh),
          label: const Text('New catalog available · refresh choices'),
        ),
      choice('Offered scope', period, periods, periodLabel, (v) => period = v),
      choice(
        'Offered family',
        family,
        families,
        familyLabel,
        (v) => family = v,
      ),
      if (subjects.length > 1 || !subjects.contains('G'))
        choice('Offered subject', entity, subjects, subject, (v) => entity = v),
      if (measures.length > 1)
        choice(
          'Offered measure',
          species,
          measures,
          measureLabel,
          (v) => species = v,
        ),
      if (groups.isEmpty)
        const Text(
          'Choose a scope, family and subject offered for this event.',
        ),
      for (final group in groups.values) ...[
        Text(group.first.definition.label, style: context.qlText.titleMedium),
        for (final offer in group)
          Builder(
            builder: (context) {
              final reason = m.population!.unavailable(offer.definition);
              final quotes =
                  catalog.quotes.where((q) => q.offerId == offer.id).toList()
                    ..sort((a, b) => b.quotedAt.compareTo(a.quotedAt));
              final quote = quotes.firstOrNull;
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${offer.source}${offer.mainLine ? ' · Main line' : ''}${quote == null ? '' : ' · ${americanLabel(quote.american)}'}',
                ),
                subtitle: Text(
                  reason ??
                      (quote == null
                          ? 'Price unavailable'
                          : '${quote.status.name} · ${readerStamp(quote.quotedAt)}'),
                ),
                trailing: TextButton(
                  onPressed:
                      canAddCondition &&
                          reason == null &&
                          (quote == null ||
                              quote.status == MarketQuoteStatus.active)
                      ? () => add(offer.definition, offer: offer, quote: quote)
                      : null,
                  child: Text(editingId == null ? 'Add' : 'Replace'),
                ),
              );
            },
          ),
      ],
    ];
  }
}
