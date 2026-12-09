import 'package:flutter/material.dart';

class ToolSurface extends StatelessWidget {
  const ToolSurface({
    super.key,
    required this.kind,
    required this.payload,
    this.onAction,
    this.enabled = true,
  });
  final String kind;
  final Map<String, dynamic> payload;
  final ValueChanged<dynamic>? onAction;
  final bool enabled;
  @override
  Widget build(BuildContext context) => ToolFallback(
    kind: kind,
    payload: payload,
    onAction: onAction,
    enabled: enabled,
  );
}

class ToolFallback extends StatelessWidget {
  const ToolFallback({
    super.key,
    required this.kind,
    required this.payload,
    this.onAction,
    this.enabled = true,
  });
  final String kind;
  final Map<String, dynamic> payload;
  final ValueChanged<dynamic>? onAction;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    if (kind == 'options') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final o in payload['options'] as List)
            if (payload['choice'] == null || payload['choice'] == o['id'])
              ListTile(
                title: Text(o['label'] as String),
                subtitle: o['description'] == null
                    ? null
                    : Text(o['description'] as String),
                leading: Icon(
                  payload['choice'] == o['id']
                      ? Icons.check_circle_outline
                      : Icons.circle_outlined,
                ),
                onTap: enabled && payload['choice'] == null
                    ? () => onAction?.call(o['id'])
                    : null,
              ),
        ],
      );
    }
    if (kind == 'review') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            payload['title'] as String,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (payload['description'] != null)
            Text(payload['description'] as String),
          if (payload['choice'] != null)
            Text('Decision: ${payload['choice']}')
          else
            Wrap(
              spacing: 12,
              children: [
                FilledButton(
                  onPressed: enabled ? () => onAction?.call('approved') : null,
                  child: Text(payload['confirmLabel'] as String? ?? 'Confirm'),
                ),
                TextButton(
                  onPressed: enabled ? () => onAction?.call('denied') : null,
                  child: Text(payload['cancelLabel'] as String? ?? 'Cancel'),
                ),
              ],
            ),
        ],
      );
    }
    final columns = payload['columns'] as List, rows = payload['data'] as List;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columns: [
          for (final col in columns)
            DataColumn(label: Text(col['label'] as String)),
        ],
        rows: [
          for (final row in rows)
            DataRow(
              cells: [
                for (final col in columns)
                  DataCell(Text('${row[col['key']] ?? '—'}')),
              ],
            ),
        ],
      ),
    );
  }
}
