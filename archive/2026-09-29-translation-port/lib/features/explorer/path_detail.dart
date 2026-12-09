import '../../layout/compact_layout.dart';
import '../../widgets/reveal_expansion.dart';

import 'package:flutter/material.dart';

import '../../theme.dart';
import 'explorer_bundle.dart';

Future<void> showPathDetail(
  BuildContext context,
  ExplorerBundle bundle,
  int ordinal, {
  ExplorerPath? path,
}) => showDialog<void>(
  context: context,
  builder: (context) => Dialog(
    insetPadding: const EdgeInsets.all(16),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 580),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: PathDetail(bundle: bundle, ordinal: ordinal, path: path),
      ),
    ),
  ),
);

class PathDetail extends StatelessWidget {
  const PathDetail({
    super.key,
    required this.bundle,
    required this.ordinal,
    this.onClose,
    this.path,
    this.embedded = false,
  });
  final ExplorerBundle bundle;
  final int ordinal;
  final ExplorerPath? path;
  final bool embedded;
  final VoidCallback? onClose;
  @override
  Widget build(BuildContext context) {
    final p = path ?? bundle.paths[ordinal];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 18,
      children: [
        if (!embedded)
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'One possible game',
                    style: context.qlText.headlineMedium,
                  ),
                ),
              ),
              IconButton(
                onPressed: onClose ?? () => Navigator.pop(context),
                tooltip: 'Close path summary',
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        Text(
          'Path ${ordinal.toString().padLeft(4, '0')} · ${bundle.title}',
          style: context.qlText.titleSmall,
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _Score(bundle.awayCode, p.awayAt(4)),
            Text('—', style: context.qlText.headlineLarge),
            _Score(bundle.homeCode, p.homeAt(4)),
          ],
        ),
        Text(
          'Quarter summary · cumulative scores',
          style: context.qlText.titleMedium,
        ),
        if (QCompact.of(context)) Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
          for (final (i, label) in checkpointLabels.indexed) Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
            Text(label, style: QCompact.body(context)),
            Text('${bundle.awayCode} ${p.awayAt(i)} · ${bundle.homeCode} ${p.homeAt(i)}', style: context.qlType.data),
          ]),
        ]) else Table(
          columnWidths: const {0: FlexColumnWidth(2)},
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            TableRow(
              children: [
                const SizedBox(height: 32),
                Text(bundle.awayCode, style: context.qlText.labelLarge),
                Text(bundle.homeCode, style: context.qlText.labelLarge),
              ],
            ),
            for (final (i, label) in checkpointLabels.indexed)
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(label, style: context.qlText.bodyMedium),
                  ),
                  Text('${p.awayAt(i)}', style: context.qlText.titleMedium),
                  Text('${p.homeAt(i)}', style: context.qlText.titleMedium),
                ],
              ),
          ],
        ),
        if (p.overtime)
          Text(
            'Overtime is included in the final score.',
            style: context.qlText.bodySmall,
          ),
        Text(
          'A retained simulation path. These checkpoints do not contain individual play descriptions.',
          style: context.qlText.bodySmall?.copyWith(
            color: context.qlScheme.onSurfaceVariant,
          ),
        ),
        const Divider(),
        Text(
          'Saved ${bundle.dateLabel} · ${bundle.timeLabel}',
          style: context.qlText.labelMedium,
        ),
        QExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text('Path source', style: context.qlText.labelMedium),
          children: [
            SelectableText(
              bundle.pathId(ordinal),
              style: context.qlText.labelSmall,
            ),
            const SizedBox(height: 8),
            SelectableText(
              'Source SHA-256\n${bundle.member.sourceSha256}',
              style: context.qlText.labelSmall,
            ),
          ],
        ),
      ],
    );
  }
}

class _Score extends StatelessWidget {
  const _Score(this.team, this.score);
  final String team;
  final int score;
  @override
  Widget build(BuildContext context) => Column(
    spacing: 8,
    children: [
      Text(team, style: context.qlText.labelLarge),
      Text('$score', style: context.qlText.displaySmall),
    ],
  );
}
