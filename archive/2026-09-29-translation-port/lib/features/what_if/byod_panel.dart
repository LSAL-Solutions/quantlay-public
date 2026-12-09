import '../../widgets/surface.dart';

import 'package:flutter/material.dart';

import '../../platform/pick_dataset.dart';
import '../../theme.dart';
import '../conversation/tool_surface.dart';
import 'user_dataset.dart';

class ByodPanel extends StatefulWidget {
  const ByodPanel({
    super.key,
    required this.matchupId,
    required this.onSave,
    required this.onClose,
  });
  final String matchupId;
  final ValueChanged<DataProposal> onSave;
  final VoidCallback onClose;
  @override
  State<ByodPanel> createState() => _ByodPanelState();
}

class _ByodPanelState extends State<ByodPanel> {
  final raw = TextEditingController(),
      source = TextEditingController(),
      contextNote = TextEditingController(),
      unit = TextEditingController();
  UserDataset? data;
  final mapping = <String, DataConcept>{};
  String policy = 'reject_incomplete_rows';
  List<String> errors = [];
  bool reviewing = false;
  @override
  void dispose() {
    raw.dispose();
    source.dispose();
    contextNote.dispose();
    unit.dispose();
    super.dispose();
  }

  void parse(String name, String text) {
    try {
      final next = UserDataset.parse(name, text);
      setState(() {
        data = next;
        mapping.clear();
        errors = [];
        reviewing = false;
      });
    } on FormatException catch (e) {
      setState(() => errors = [e.message]);
    } catch (_) {
      setState(
        () =>
            errors = ['Could not read this file as CSV or a flat JSON array.'],
      );
    }
  }

  void review() {
    final next = DataProposal.validate(
      data!,
      mapping,
      source: source.text,
      context: contextNote.text,
      unit: unit.text,
    );
    setState(() {
      errors = next;
      reviewing = next.isEmpty;
    });
  }

  void save() {
    final d = data!;
    widget.onSave(
      DataProposal(
        id: 'data-${DateTime.now().microsecondsSinceEpoch}',
        fileName: d.name,
        digest: d.digest,
        rowCount: d.rows.length,
        columns: d.columns,
        mapping: Map.unmodifiable(mapping),
        source: source.text.trim(),
        context: contextNote.text.trim(),
        unit: unit.text.trim(),
        missingPolicy: policy,
        matchupId: widget.matchupId,
        preview: d.rows.take(5).toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => QSurface(
    role: QSurfaceRole.sheet,
    padding: context.qlSpacing.cardPadding,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Bring your own data',
                style: context.qlText.headlineSmall,
              ),
            ),
            IconButton(
              onPressed: widget.onClose,
              tooltip: 'Close data draft',
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        const Text(
          'Add context to a future run. Files stay in this browser; mapping prepares a proposal for the harness.',
        ),
        if (data == null) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () async {
                try {
                  final file = await pickDataset();
                  if (mounted && file != null) parse(file.$1, file.$2);
                } catch (_) {
                  if (mounted) {
                    setState(
                      () => errors = [
                        'Could not open the file. Use CSV or JSON up to 512 KB, or paste it below.',
                      ],
                    );
                  }
                }
              },
              icon: const Icon(Icons.attach_file),
              label: const Text('Choose CSV or JSON'),
            ),
          ),
          TextField(
            controller: raw,
            minLines: 3,
            maxLines: 6,
            maxLength: UserDataset.maxBytes,
            decoration: const InputDecoration(
              labelText: 'Or paste your data',
              hintText: 'Header row + data, or an array of flat JSON records',
              counterText: '',
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: () => parse('Pasted data', raw.text),
              child: const Text('Preview data'),
            ),
          ),
          Text(
            'Up to 2,000 rows · 40 columns · 512 KB',
            style: context.qlText.labelSmall,
          ),
        ] else ...[
          Text(
            '${data!.name} · ${data!.rows.length} rows · preview of the first ${data!.rows.take(5).length}',
            style: context.qlText.titleMedium,
          ),
          ToolSurface(
            key: ValueKey(data!.digest),
            kind: 'table',
            payload: {
              'id': 'data-preview-${data!.digest}',
              'columns': [
                for (final col in data!.columns.take(6))
                  {'key': col, 'label': col, 'priority': 'primary'},
              ],
              'data': data!.rows.take(5).toList(),
            },
          ),
          if (data!.columns.length > 6)
            const Text(
              'The preview shows six columns. Every field is available for mapping below.',
            ),
          if (!reviewing) ...[
            const Text(
              'Map meaning first. Tensor coordinates and supported updates are validated by the harness.',
            ),
            for (final column in data!.columns)
              DropdownButtonFormField<DataConcept>(
                initialValue: mapping[column] ?? DataConcept.ignore,
                isExpanded: true,
                decoration: InputDecoration(labelText: column),
                items: [
                  for (final v in DataConcept.values)
                    DropdownMenuItem(value: v, child: Text(v.label)),
                ],
                onChanged: (v) => setState(() => mapping[column] = v!),
              ),
            TextField(
              controller: unit,
              decoration: const InputDecoration(
                labelText: 'Unit (if not a mapped column)',
                hintText: 'e.g. yards, percent, m/s',
              ),
            ),
            TextField(
              controller: source,
              decoration: const InputDecoration(
                labelText: 'Source',
                hintText: 'Who recorded or supplied this data?',
              ),
            ),
            TextField(
              controller: contextNote,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Context and proposed use',
                hintText: 'What was measured, for whom, and why should it affect this matchup?',
              ),
            ),
            DropdownButtonFormField<String>(
              initialValue: policy,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Missing values'),
              items: const [
                DropdownMenuItem(
                  value: 'reject_incomplete_rows',
                  child: Text('Reject incomplete rows'),
                ),
                DropdownMenuItem(
                  value: 'exclude_with_receipt',
                  child: Text('Exclude rows with a receipt'),
                ),
                DropdownMenuItem(
                  value: 'preserve_unknown',
                  child: Text('Keep as unknown (no imputation)'),
                ),
              ],
              onChanged: (v) => setState(() => policy = v!),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                onPressed: review,
                child: const Text('Review mapping'),
              ),
            ),
          ] else ...[
            for (final e in mapping.entries.where(
              (e) => e.value != DataConcept.ignore,
            ))
              Text('${e.key} → ${e.value.label}'),
            Text('Source: ${source.text}\nContext: ${contextNote.text}'),
            Text(
              'Unmapped fields stay excluded. Identities, units, availability times, provenance and supported world updates still require harness validation.',
              style: context.qlText.bodyMedium,
            ),
            ToolSurface(
              kind: 'review',
              payload: {
                'id': 'mapping-review-${data!.digest}',
                'title': 'Keep this data proposal?',
                'description': 'This stores the mapping and five preview rows with your draft. It does not upload the file, update the world, or run a simulation.',
                'confirmLabel': 'Keep proposal',
                'cancelLabel': 'Edit mapping',
              },
              onAction: (v) {
                if (v == 'approved') {
                  save();
                } else {
                  setState(() => reviewing = false);
                }
              },
            ),
          ],
        ],
        for (final e in errors)
          Semantics(
            liveRegion: true,
            child: Text(e, style: TextStyle(color: context.qlScheme.error)),
          ),
      ],
    ),
  );
}
