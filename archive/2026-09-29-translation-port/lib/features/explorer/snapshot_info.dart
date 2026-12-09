import 'package:flutter/material.dart';

import '../../theme.dart';
import '../state/state_words.dart';
import 'explorer_bundle.dart';

Future<void> showSnapshotInfo(
  BuildContext context,
  ExplorerBundle b,
) => showDialog<void>(
  context: context,
  builder: (context) => Dialog(
    insetPadding: const EdgeInsets.all(16),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 600),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'About this saved world',
                    style: context.qlText.headlineSmall,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  tooltip: 'Close snapshot details',
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Text(
              '${b.title}\nWeek ${b.week} · ${b.season}\nSaved ${b.dateLabel} · ${b.timeLabel}',
              style: context.qlText.bodyLarge,
            ),
            Text(
              '${grouped(b.populationCount)} retained simulations; ${grouped(b.paths.length)} stable paths shown. Frequencies use the complete uniform population. The model world uses fixed personnel; predictive validation has not been established.',
              style: context.qlText.bodyMedium,
            ),
            // Each quick question's line and where it came from; a question
            // without one is named as not asked.
            Text(
              LineWords.both(
                totalQuestion: b.questionLabel(ExplorerQuestion.over),
                total: b.lines.total,
                marginQuestion: b.questionLabel(ExplorerQuestion.homeBySeven),
                margin: b.lines.margin,
                marginSide: b.marginClaim?.$1,
              ),
              style: context.qlText.bodyMedium,
            ),
            const Divider(),
            Text('Source identity', style: context.qlText.titleMedium),
            SelectableText(
              '${b.member.gameId}\n${b.member.generation}\n${b.member.populationRef}',
              style: context.qlText.labelSmall,
            ),
            SelectableText(
              'Source SHA-256\n${b.member.sourceSha256}\n\nDisplay bundle SHA-256\n${b.member.digest}',
              style: context.qlText.labelSmall,
            ),
          ],
        ),
      ),
    ),
  ),
);
