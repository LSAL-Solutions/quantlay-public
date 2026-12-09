import '../../widgets/surface.dart';

import 'package:flutter/material.dart';

import '../../theme.dart';
import '../markets/market_contract.dart';
import 'conditioned_view.dart';
import 'what_if_controller.dart';
import 'run_proposal.dart';

class DraftCard extends StatefulWidget {
  const DraftCard({
    super.key,
    required this.controller,
    required this.turn,
    required this.onAttach,
  });
  final WhatIfController controller;
  final ViewTurn turn;
  final VoidCallback onAttach;
  @override
  State<DraftCard> createState() => _DraftCardState();
}

class _DraftCardState extends State<DraftCard> {
  bool adding = false, changingInputs = false, handoff = false;
  final note = TextEditingController();
  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller, m = widget.turn.matchup!, team = c.view.team!;
    final editable = c.draftEditable(widget.turn),
        data = c.datasets.where((d) => d.matchupId == m.id).toList();
    return QSurface(
      role: QSurfaceRole.sheet,
      padding: context.qlSpacing.cardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(m.label(team), style: context.qlText.titleLarge),
              Chip(
                label: Text(m.hypothetical ? 'Hypothetical' : 'Saved forecast'),
              ),
            ],
          ),
          if (!editable) ...[
            Text(m.conditionsLabel(team)),
            const Text(
              'Earlier draft · later results keep their own conditions.',
            ),
          ] else ...[
            Text(
              m.conditions.isEmpty
                  ? 'All saved paths. Add a condition to narrow the question.'
                  : 'Match all of these conditions',
              style: context.qlText.bodyMedium,
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final condition in m.conditions)
                  InputChip(
                    label: Text(condition.label(m, team)),
                    onDeleted: () => c.removeCondition(condition.id),
                  ),
              ],
            ),
            if (adding)
              ConditionEditor(
                team: team,
                opponent: m.opponent,
                onAdd: (v) {
                  c.condition(v);
                  setState(() => adding = false);
                },
                onCancel: () => setState(() => adding = false),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => setState(() => adding = !adding),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add condition'),
                ),
                TextButton(
                  onPressed: () =>
                      setState(() => changingInputs = !changingInputs),
                  child: const Text('Change inputs'),
                ),
                TextButton.icon(
                  onPressed: widget.onAttach,
                  icon: const Icon(Icons.attach_file, size: 18),
                  label: const Text('Bring data'),
                ),
              ],
            ),
            if (changingInputs)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  TextField(
                    controller: note,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 1200,
                    decoration: const InputDecoration(
                      labelText: 'Proposed input change',
                      hintText: 'e.g. A different lineup or weather assumption',
                      counterText: '',
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () {
                        if (note.text.trim().isNotEmpty) {
                          c.assumption(note.text);
                          note.clear();
                          setState(() => changingInputs = false);
                        }
                      },
                      child: const Text('Keep as input note'),
                    ),
                  ),
                ],
              ),
            for (final a in m.assumptions)
              Material(
                type: MaterialType.transparency,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(a),
                  subtitle: const Text('Proposed input · not applied'),
                  trailing: IconButton(
                    tooltip: 'Remove input note',
                    onPressed: () => c.removeAssumption(a),
                    icon: const Icon(Icons.close),
                  ),
                ),
              ),
            for (final d in data)
              Material(
                type: MaterialType.transparency,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.dataset_outlined),
                  title: Text(d.fileName),
                  subtitle: Text(
                    '${d.rowCount} rows · mapping awaits harness validation',
                  ),
                  trailing: IconButton(
                    tooltip: 'Remove data proposal',
                    onPressed: () => c.removeData(d.id),
                    icon: const Icon(Icons.close),
                  ),
                ),
              ),
            if (m.hypothetical || c.requiresRun)
              const Text(
                'No saved paths include these inputs. The draft keeps them as proposals.',
              ),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                if (!m.hypothetical)
                  FilledButton.icon(
                    onPressed: c.loading
                        ? null
                        : () => c.openSaved(baselineOnly: c.requiresRun),
                    icon: const Icon(Icons.show_chart),
                    label: Text(
                      c.requiresRun
                          ? 'Open unchanged baseline'
                          : 'View saved paths',
                    ),
                  ),
                OutlinedButton(
                  onPressed: () => setState(() => handoff = !handoff),
                  child: const Text('Prepare run request'),
                ),
              ],
            ),
            if (handoff) RunProposal(controller: c),
          ],
        ],
      ),
    );
  }
}

class ConditionEditor extends StatefulWidget {
  const ConditionEditor({
    super.key,
    required this.team,
    required this.opponent,
    required this.onAdd,
    required this.onCancel,
  });
  final String team, opponent;
  final ValueChanged<ViewCondition> onAdd;
  final VoidCallback onCancel;
  @override
  State<ConditionEditor> createState() => _ConditionEditorState();
}

class _ConditionEditorState extends State<ConditionEditor> {
  ViewMeasure measure = ViewMeasure.total;
  ViewSide side = ViewSide.team;
  MarketPeriod period = MarketPeriod.fullGame;
  MarketComparator comparator = MarketComparator.over;
  final line = TextEditingController(text: '47.5');
  String? error;
  @override
  void dispose() {
    line.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      DropdownButtonFormField<ViewMeasure>(
        initialValue: measure,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Outcome'),
        items: const [
          DropdownMenuItem(value: ViewMeasure.win, child: Text('Team wins')),
          DropdownMenuItem(
            value: ViewMeasure.margin,
            child: Text('Team winning margin'),
          ),
          DropdownMenuItem(
            value: ViewMeasure.total,
            child: Text('Combined points'),
          ),
          DropdownMenuItem(
            value: ViewMeasure.teamPoints,
            child: Text('Team points'),
          ),
        ],
        onChanged: (v) => setState(() => measure = v!),
      ),
      if (measure != ViewMeasure.total)
        DropdownButtonFormField<ViewSide>(
          initialValue: side,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Team'),
          items: [
            DropdownMenuItem(value: ViewSide.team, child: Text(widget.team)),
            DropdownMenuItem(
              value: ViewSide.opponent,
              child: Text(widget.opponent),
            ),
          ],
          onChanged: (v) => setState(() => side = v!),
        ),
      DropdownButtonFormField<MarketPeriod>(
        initialValue: period,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Period'),
        items: [
          for (final v in MarketPeriod.values)
            DropdownMenuItem(value: v, child: Text(periodLabel(v))),
        ],
        onChanged: (v) => setState(() => period = v!),
      ),
      if (measure != ViewMeasure.win) ...[
        DropdownButtonFormField<MarketComparator>(
          initialValue: comparator,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Comparison'),
          items: const [
            DropdownMenuItem(
              value: MarketComparator.over,
              child: Text('Greater than'),
            ),
            DropdownMenuItem(
              value: MarketComparator.under,
              child: Text('Less than'),
            ),
            DropdownMenuItem(
              value: MarketComparator.atLeast,
              child: Text('At least'),
            ),
            DropdownMenuItem(
              value: MarketComparator.atMost,
              child: Text('At most'),
            ),
          ],
          onChanged: (v) => setState(() => comparator = v!),
        ),
        TextField(
          controller: line,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          decoration: InputDecoration(labelText: 'Points', errorText: error),
        ),
      ],
      Wrap(
        spacing: 8,
        children: [
          FilledButton(
            onPressed: () {
              final n = double.tryParse(line.text);
              if (measure != ViewMeasure.win && (n == null || !n.isFinite)) {
                setState(() => error = 'Enter a finite number.');
                return;
              }
              widget.onAdd(
                ViewCondition(
                  id: 'condition-${DateTime.now().microsecondsSinceEpoch}',
                  measure: measure,
                  side: side,
                  period: period,
                  comparator: comparator,
                  line: measure == ViewMeasure.win ? null : n,
                ),
              );
            },
            child: const Text('Add to question'),
          ),
          TextButton(onPressed: widget.onCancel, child: const Text('Cancel')),
        ],
      ),
    ],
  );
}
