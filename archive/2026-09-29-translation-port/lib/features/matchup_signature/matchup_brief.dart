import '../../widgets/reveal_expansion.dart';

import 'package:flutter/material.dart';

import '../../theme.dart';
import 'matchup_signature.dart';
import 'matchup_view.dart';

class MatchupBrief extends StatelessWidget {
  const MatchupBrief({super.key, required this.evidence, required this.onAsk});
  final MatchupEvidence evidence;
  final VoidCallback onAsk;
  @override
  Widget build(BuildContext context) {
    final s = evidence.signature, d = evidence.direction;
    return SingleChildScrollView(
      key: const ValueKey('matchup-brief-scroll'),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 24,
        children: [
          if (s.sample) const Text('ILLUSTRATIVE SAMPLE · not a forecast'),
          Text(evidence.headline, style: context.qlText.titleLarge),
          Text(evidence.summary, style: context.qlText.bodyLarge),
          Text('Reference', style: context.qlText.titleMedium),
          Text(s.reference?.meaning ?? 'Reference comparison unavailable'),
          if (!s.sample)
            const Text(
              'The league reference is not this team before the opponent was applied, a prior forecast, or a counterfactual.',
            ),
          Text('Evidence and limits', style: context.qlText.titleMedium),
          Text(
            evidence.attribution?.method ?? 'Combined matchup inputs. No accepted localized causal attribution is served.',
          ),
          Text(s.claimLimit),
          const Text(
            'Per-coordinate uncertainty and support counts are unavailable. κ = 200 is a shrinkage setting, not an observed sample size.',
          ),
          Text(
            'Input cutoff: ${s.inputCutoff ?? 'not separately supplied'}. ${s.cutoffNote}',
          ),
          Text('Saved quantities', style: context.qlText.titleMedium),
          SignatureValues(signature: s, direction: d),
          OutlinedButton.icon(
            onPressed: onAsk,
            icon: const Icon(Icons.chat_bubble_outline),
            label: const Text('Prepare a question'),
          ),
          const Text(
            'Carries this evidence into an unsent draft. Your outcome filters stay as they are.',
          ),
          QExpansionTile(
            title: const Text('Records and projection'),
            tilePadding: EdgeInsets.zero,
            children: [
              SelectableText(
                '${evidence.provenance}\n\nIssued: ${s.issueAt}\nRepresentation: ${s.representation}\n${s.law}\n\nProjection: ${s.frame['projection']}\n${s.frame['transform']}\n\nSelection rule: largest absolute percentage-point differences; source-axis order breaks ties. At most three shown.\nReplay is a display interpolation, not intermediate model states.\n\n${s.sources.map((r) => '${r['path']}\nSHA-256 ${r['sha256']}').join('\n\n')}${evidence.attribution == null ? '' : '\n\nAttribution records: ${evidence.attribution!.records.join(', ')}'}',
                style: context.qlText.bodySmall,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
